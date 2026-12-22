-- MR-053, MR-055 y MR-056. Cada consulta guarda qué se citó y qué instrucciones y reglas estaban en vigor; las pruebas quedan registradas; los PDF escaneados se leen.

-- 1. La búsqueda comprueba el permiso por sí misma: así la consulta puede registrarse en el servidor sin fiarse de lo que envíe el navegador.
create or replace function public.conocimiento_buscar(p_workspace uuid, p_pregunta text, p_zona uuid default null, p_tipo uuid default null, p_limite int default 8)
returns table (fragmento_id uuid, conocimiento_id uuid, serie uuid, numero int, clase text, titulo text, ubicacion text, texto text, global boolean, zona_id uuid, tipo_id uuid, vigente_hasta date, cubre numeric)
language sql stable set search_path = public, pg_temp as $$
  with p as (select array_agg(lexeme) palabras, string_agg(quote_literal(lexeme), ' | ')::tsquery consulta, count(*) n from unnest(vector_texto(left(p_pregunta, 2000))))
  , a as (select permiso_interno(p_workspace, 'knowledge', 'read') lee, permiso_interno(p_workspace, 'knowledge', 'write') or permiso_interno(p_workspace, 'knowledge_review', 'write') todo)
  , f as (
    select f.*, c.serie, c.numero, c.clase, c.titulo, c.global, c.zona_id, c.tipo_id, c.vigente_hasta, ts_rank_cd(f.busca, p.consulta, 1) peso,
      (select count(*) from unnest(p.palabras) l where f.busca @@ quote_literal(l)::tsquery)::numeric / p.n cubre
    from a cross join p join conocimiento_fragmentos f on f.busca @@ p.consulta join conocimientos c on c.id = f.conocimiento_id
    where a.lee and (a.todo or not c.restringido) and p.n > 0 and f.workspace_id = p_workspace and c.estado = 'publicada' and hoy() between coalesce(c.vigente_desde, '-infinity') and coalesce(c.vigente_hasta, 'infinity')
      and (p_zona is null or c.zona_id is null or p_zona in (select zonas_incluidas(c.zona_id)))
      and (p_tipo is null or c.tipo_id is null or p_tipo = c.tipo_id or exists (select 1 from tipos_infraestructura t where t.id = p_tipo and t.superior_id = c.tipo_id)))
  select id, conocimiento_id, serie, numero, clase, titulo, ubicacion, texto, global, zona_id, tipo_id, vigente_hasta, round(cubre, 2) from f
  where cubre >= 0.5 order by cubre desc, (clase = 'pregunta') desc, peso desc, titulo, orden limit least(greatest(p_limite, 1), 20) $$;

-- 2. Consultas ------------------------------------------------------------------------------------------------------------------------------
alter table public.agente_consultas add column reglas text; -- huella de las reglas protegidas en vigor
comment on column public.agente_consultas.fuentes is 'Fragmentos citados: fragmento, id, serie, numero, clase, titulo, ubicacion y cubre.';

-- Lo que se cita de una lista de fuentes, sin copiar su texto: la versión publicada no cambia y se puede volver a leer.
create function public.agente_citas(p_fuentes jsonb) returns jsonb language sql immutable set search_path = pg_catalog, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('fragmento', f->'fragmento_id', 'id', f->'conocimiento_id', 'serie', f->'serie', 'numero', f->'numero', 'clase', f->'clase', 'titulo', f->'titulo',
    'ubicacion', f->'ubicacion', 'cubre', f->'cubre') order by n), '[]') from jsonb_array_elements(p_fuentes) with ordinality x(f, n) $$;

drop function public.agente_registrar(uuid, text, uuid, uuid, jsonb);
create or replace function public.agente_consultar(p_workspace uuid, p_pregunta text, p_zona uuid default null, p_tipo uuid default null) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare fuentes jsonb; r uuid;
begin
  if not permiso_interno(p_workspace, 'knowledge', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if (select count(*) from agente_consultas where autor_id = auth.uid() and created_at > now() - interval '1 minute') >= 20 then raise exception 'Demasiadas consultas seguidas. Espera un minuto' using errcode = '23514'; end if;
  select coalesce(jsonb_agg(to_jsonb(b) order by b.o), '[]') into fuentes from conocimiento_buscar(p_workspace, p_pregunta, p_zona, p_tipo) with ordinality
    b(fragmento_id, conocimiento_id, serie, numero, clase, titulo, ubicacion, texto, global, zona_id, tipo_id, vigente_hasta, cubre, o);
  insert into agente_consultas(workspace_id, autor_id, pregunta, zona_id, tipo_id, fuentes, reglas, instrucciones)
  values (p_workspace, auth.uid(), btrim(p_pregunta), (select id from zonas where id = p_zona and workspace_id = p_workspace), (select id from tipos_infraestructura where id = p_tipo and workspace_id = p_workspace),
    agente_citas(fuentes), md5(agente_reglas_protegidas()), array(select i.id from agente_instrucciones i where i.workspace_id = p_workspace and i.estado = 'publicada'
      and (i.tipo_id is null or i.tipo_id = p_tipo or i.tipo_id = (select superior_id from tipos_infraestructura where id = p_tipo)) order by i.tipo_id nulls first)) returning id into r;
  return jsonb_build_object('id', r, 'fuentes', fuentes, 'generacion', false);
end $$;

-- 3. Laboratorio: cada ejecución guarda el texto probado y lo que encontró cada caso ----------------------------------------------------------
create table public.agente_pruebas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  autor_id uuid not null references public.users(id),
  instruccion_id uuid references public.agente_instrucciones(id) on delete cascade, -- vacío: las que estaban en uso
  texto text, -- el del borrador en ese momento
  reglas text not null,
  resultados jsonb not null, -- caso, pregunta, zona_id, tipo_id, serie, bien, instrucciones y fuentes
  aciertos int not null, total int not null,
  created_at timestamptz not null default now()
);
create index agente_pruebas_empresa on public.agente_pruebas (workspace_id, created_at desc);
alter table public.agente_pruebas enable row level security;
revoke all on public.agente_pruebas from anon, authenticated;
grant all on public.agente_pruebas to service_role;
grant select on public.agente_pruebas to authenticated;
create policy lectura on public.agente_pruebas for select to authenticated using (public.permiso_interno(workspace_id, 'agent_prompt', 'read'));

create function public.agente_probar(p_workspace uuid, p_prueba uuid default null) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare i agente_instrucciones; c agente_casos; p jsonb; todos jsonb := '[]'; bien boolean; aciertos int := 0; r uuid;
begin
  if not (permiso_interno(p_workspace, 'agent_prompt', 'write') or permiso_interno(p_workspace, 'agent_prompt_review', 'write')) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_prueba is not null then
    select * into i from agente_instrucciones where id = p_prueba and workspace_id = p_workspace;
    if not found then raise exception 'Sin permiso' using errcode = '42501'; end if;
  end if;
  for c in select * from agente_casos where workspace_id = p_workspace order by created_at, id limit 200 loop
    -- El perfil que se prueba se aplica también a los casos sin infraestructura.
    p := agente_preparar(p_workspace, c.pregunta, c.zona_id, coalesce(c.tipo_id, i.tipo_id), p_prueba);
    bien := case when c.serie is null then p->'fuentes' = '[]' else exists (select 1 from jsonb_array_elements(p->'fuentes') f where f->>'serie' = c.serie::text) end;
    aciertos := aciertos + bien::int;
    todos := todos || jsonb_build_object('caso', c.id, 'pregunta', c.pregunta, 'zona_id', c.zona_id, 'tipo_id', c.tipo_id, 'serie', c.serie, 'bien', bien, 'fuentes', agente_citas(p->'fuentes'),
      'instrucciones', (select coalesce(jsonb_agg(x - 'texto'), '[]') from jsonb_array_elements(p->'instrucciones') x));
  end loop;
  if todos = '[]' then raise exception 'No hay casos de prueba' using errcode = '23514'; end if;
  insert into agente_pruebas(workspace_id, autor_id, instruccion_id, texto, reglas, resultados, aciertos, total)
  values (p_workspace, auth.uid(), p_prueba, i.texto, md5(agente_reglas_protegidas()), todos, aciertos, jsonb_array_length(todos)) returning id into r;
  return r;
end $$;

-- 4. PDF escaneados: los lee una tarea del servidor (reconocer.sh). «sin_texto» sin explicación significa que está pendiente ------------------
create index conocimientos_por_reconocer on public.conocimientos (updated_at) where extraccion = 'sin_texto' and estado = 'borrador' and extraccion_error is null;
create function public.conocimiento_reconocido(p_id uuid, p_ruta text, p_paginas jsonb, p_error text default null) returns int language plpgsql set search_path = public, pg_temp as $$
declare c conocimientos; n int;
begin
  select * into c from conocimientos where id = p_id for update;
  if not found or c.estado <> 'borrador' or c.extraccion <> 'sin_texto' or c.ruta is distinct from p_ruta then return 0; end if;
  delete from conocimiento_fragmentos where conocimiento_id = c.id;
  -- shortcut: una cadena de más de 240 caracteres sin espacios se pierde; en texto reconocido solo es ruido.
  insert into conocimiento_fragmentos(workspace_id, conocimiento_id, orden, ubicacion, texto, busca)
  select c.workspace_id, c.id, row_number() over (order by p.n, t.n), format('página %s (texto reconocido)', p.n), btrim(t.m[1], E' \n\t'), vector_texto(concat_ws(' ', c.titulo, t.m[1]))
  from jsonb_array_elements_text(coalesce(p_paginas, '[]')) with ordinality p(v, n) cross join lateral regexp_matches(p.v, '((?:.{1,240}(?:\s|$)){1,5})', 'g') with ordinality t(m, n)
  where t.m[1] ~ '[[:alnum:]]{2}';
  get diagnostics n = row_count;
  update conocimientos set extraccion = case when n > 0 then 'lista' else 'sin_texto' end,
    extraccion_error = case when n = 0 then coalesce(left(p_error, 500), 'No se reconoce texto en las páginas.') end where id = c.id;
  return n;
end $$;

-- 5. Valores iniciales que no eran los de aquí -----------------------------------------------------------------------------------------------
alter table public.workspaces alter column unit_system set default 'metric';
alter table public.customers alter column status set default 'active';
alter table public.project_warranties alter column currency set default 'EUR';
alter table public.catalog_items alter column currency set default 'EUR';

-- 6. Restos comerciales: periodo de prueba al crear el espacio y caducidad de licitaciones --------------------------------------------------
create or replace function public.bootstrap_owner_workspace(p_name text, p_company_type text, p_project_terminology text, p_enabled_project_tabs text[], p_timezone text, p_trial_days integer default 0)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v_id uuid; v_rol uuid;
begin
  if auth.uid() is null then raise exception 'Hay que iniciar sesión para crear un espacio de trabajo' using errcode = '42501'; end if;
  if coalesce(btrim(p_name), '') = '' then raise exception 'Falta el nombre del espacio de trabajo' using errcode = '23514'; end if;
  insert into workspaces(name, owner_id, company_type, project_terminology, enabled_project_tabs, timezone)
  values (p_name, auth.uid(), coalesce(p_company_type, 'other')::company_type, p_project_terminology, coalesce(p_enabled_project_tabs, '{}'), coalesce(p_timezone, 'Europe/Madrid')) returning id into v_id;
  select id into v_rol from workspace_role_templates where workspace_id = v_id and role = 'admin' and is_system limit 1;
  insert into workspace_members(workspace_id, user_id, role, role_template_id, interface_mode) values (v_id, auth.uid(), 'admin', v_rol, 'manager');
  update users set active_workspace_id = v_id, default_workspace_id = v_id, updated_at = now() where id = auth.uid();
  return jsonb_build_object('workspaceId', v_id, 'roleTemplateId', v_rol);
end $$;

-- 7. Los avisos de plazo salen también por correo -------------------------------------------------------------------------------------------
-- Los envía correos.sh cada minuto desde el servidor: así la clave de servicio no se guarda en la base.
select cron.unschedule(jobname) from cron.job where jobname in ('expire_stale_bid_packages_daily', 'email_digest_hourly', 'email_digest_daily');
alter table public.email_notification_queue drop constraint email_notification_queue_digest_mode_check,
  add constraint email_notification_queue_digest_mode_check check (digest_mode in ('immediate', 'hourly', 'daily'));
create function public.aviso_por_correo() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into email_notification_queue(user_id, workspace_id, notification_id, type, subject, body_html, cta_label, cta_url, preview_text, digest_mode)
  select new.user_id, new.workspace_id, new.id, new.type, new.title, '', 'Ver la incidencia', new.metadata->>'route', new.body, 'immediate'
  from users u join notification_types t on t.code = new.type
  where u.id = new.user_id and coalesce(u.notification_preferences->>t.email_pref_key, 'true') <> 'false';
  return null;
end $$;
revoke all on function public.aviso_por_correo() from public, anon, authenticated;
create trigger aviso_por_correo after insert on public.notifications for each row when (new.type = 'sla_aviso') execute function public.aviso_por_correo();
-- Un aviso de ayer ya no sirve, y diez intentos bastan para dar por averiado el buzón.
create function public.correos_pendientes() returns setof public.email_notification_queue language sql stable set search_path = public, pg_temp as $$
  select * from email_notification_queue where delivered_at is null and digest_mode = 'immediate' and delivery_attempts < 10 and enqueued_at > now() - interval '1 day'
  order by user_id, enqueued_at limit 500 $$;
revoke all on function public.correos_pendientes() from public, anon, authenticated;
grant execute on function public.correos_pendientes() to service_role;

do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('agente_citas', 'agente_probar', 'agente_consultar', 'conocimiento_reconocido') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
    if f::text !~ 'conocimiento_reconocido|agente_citas' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;
