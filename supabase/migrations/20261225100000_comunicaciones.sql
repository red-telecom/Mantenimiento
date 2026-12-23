-- MR-063. Comunicaciones: WhatsApp y Telegram en una sola bandeja, con el agente de ingeniería y las personas en la misma conversación.
-- Una conversación por contacto; cada mensaje lleva su canal. Quien escribe solo se identifica con un código de un solo uso, nunca por su nombre o teléfono.
-- Las tablas no se leen desde la aplicación: todo pasa por funciones que comprueban quién pregunta. Hablar con los canales es cosa de la función «comunicaciones».

-- 1. Permisos: la bandeja y la configuración de los canales ----------------------------------------------------------------------------------
alter function public.seed_default_workspace_role_templates(uuid, uuid) rename to plantillas_ia;
create function public.seed_default_workspace_role_templates(p_workspace_id uuid, p_created_by uuid default null) returns void language plpgsql set search_path = public, pg_temp as $$
begin
  perform plantillas_ia(p_workspace_id, p_created_by);
  update workspace_role_templates set module_permissions = module_permissions || jsonb_build_object(
    'communications', case when name in ('Administrador principal', 'Administrador', 'Coordinación', 'Oficina') then 'write' when name in ('Ingeniería', 'Auditor') then 'read' else 'none' end,
    'channels_admin', case when name in ('Administrador principal', 'Administrador') then 'write' when name = 'Auditor' then 'read' else 'none' end)
  where workspace_id = p_workspace_id and is_system;
end $$;
select public.seed_default_workspace_role_templates(id, owner_id) from public.workspaces;

-- 2. Tablas ----------------------------------------------------------------------------------------------------------------------------------
-- shortcut: una cuenta de cada canal en toda la instalación; si hiciera falta una por empresa, quitar el «unique» y llevar la empresa en la dirección del webhook.
create table public.com_canales (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  tipo text not null unique check (tipo in ('whatsapp', 'telegram')),
  activo boolean not null default false, -- recibe y envía; el historial se conserva al apagarlo
  agente boolean not null default false,
  funciones text[] not null default '{consulta}' check (funciones <@ '{consulta,diagnostico,vision,transcripcion}'), -- lo que el agente puede hacer en este canal
  clave_cifrada text, cuenta text,
  estado text not null default 'sin_configurar' check (estado in ('sin_configurar', 'parado', 'arrancando', 'esperando_qr', 'conectado', 'error')),
  estado_en timestamptz not null default now(), error text, fallos int not null default 0, reintento_en timestamptz,
  ultimo bigint not null default 0, ultimo_en timestamptz not null default now(), -- numeración de Telegram
  por_minuto int not null default 10 check (por_minuto between 1 and 60), por_hora int not null default 100 check (por_hora between 1 and 1000), por_dia int not null default 400 check (por_dia between 1 and 5000),
  respuesta_desconocidos text not null default 'Este número es de uso interno. Si trabajas con nosotros, vincula tu cuenta desde MantenimientoRed. Una persona revisará tu mensaje.' check (length(respuesta_desconocidos) <= 500)
);
create trigger auditoria after insert or update or delete on public.com_canales for each row execute function public.ia_auditar();

create table public.com_contactos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  user_id uuid references public.users(id) on delete set null, -- solo lo pone la verificación
  nombre text check (length(nombre) <= 200), -- el que le da quien atiende
  vendor_id uuid references public.vendors(id) on delete set null, -- informativo: no da acceso a nada
  creado_en timestamptz not null default now(),
  unique (workspace_id, user_id)
);
create table public.com_identidades (
  id uuid primary key default gen_random_uuid(),
  contacto_id uuid not null references public.com_contactos(id) on delete cascade,
  canal text not null check (canal in ('whatsapp', 'telegram')),
  externo text not null, telefono text, alias text, -- dirección en el canal y lo que dice de sí misma
  verificada_en timestamptz, activa boolean not null default true
);
create unique index com_identidades_externo on public.com_identidades (canal, externo) where activa;
create index com_identidades_contacto on public.com_identidades (contacto_id);
create table public.com_codigos (
  user_id uuid not null references public.users(id) on delete cascade, canal text not null, workspace_id uuid not null references public.workspaces(id) on delete cascade,
  codigo bytea not null, caduca timestamptz not null, primary key (user_id, canal)
);

create table public.com_conversaciones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  contacto_id uuid not null unique references public.com_contactos(id) on delete cascade,
  atencion text not null default 'revision' check (atencion in ('agente', 'revision', 'asignada', 'persona', 'resuelta')),
  sin_agente boolean not null default false, -- «solo persona»: se conserva aunque se resuelva y vuelva a escribir
  responsable_id uuid references public.users(id) on delete set null,
  pendiente boolean not null default false, -- espera a una persona
  ultimo_en timestamptz not null default now(), creado_en timestamptz not null default now()
);
create index com_conversaciones_empresa on public.com_conversaciones (workspace_id, ultimo_en desc);
create table public.com_mensajes (
  id uuid primary key default gen_random_uuid(),
  conversacion_id uuid not null references public.com_conversaciones(id) on delete cascade,
  direccion text not null check (direccion in ('entrante', 'saliente', 'nota')),
  canal text check (canal in ('whatsapp', 'telegram')), identidad_id uuid references public.com_identidades(id) on delete set null,
  autor text not null check (autor in ('contacto', 'agente', 'persona', 'sistema')), autor_id uuid references public.users(id) on delete set null,
  texto text not null default '' check (length(texto) <= 8000),
  externo_id text, respuesta_a uuid references public.com_mensajes(id) on delete set null,
  estado text check (estado in ('pendiente', 'enviando', 'enviado', 'entregado', 'leido', 'desconocido', 'fallido', 'cancelado')), error text,
  intentos int not null default 0, siguiente_en timestamptz not null default now(), reservado_en timestamptz,
  enviado_en timestamptz, entregado_en timestamptz, leido_en timestamptz,
  agente text check (agente in ('pendiente', 'en_curso', 'hecho', 'fallido', 'no')), agente_en timestamptz, consulta_id uuid references public.agente_consultas(id) on delete set null,
  creado_en timestamptz not null default clock_timestamp(),
  check ((direccion = 'nota') = (canal is null)), -- una nota no tiene canal: no hay forma de enviarla
  check ((direccion = 'saliente') = (estado is not null)),
  check (direccion = 'entrante' or agente is null)
);
create unique index com_mensajes_externo on public.com_mensajes (canal, externo_id) where externo_id is not null;
create index com_mensajes_hilo on public.com_mensajes (conversacion_id, creado_en desc);
create index com_mensajes_salida on public.com_mensajes (canal, creado_en) where estado in ('pendiente', 'enviando');
create index com_mensajes_reservados on public.com_mensajes (canal, reservado_en) where reservado_en is not null;
create index com_mensajes_agente on public.com_mensajes (creado_en) where agente in ('pendiente', 'en_curso');
create table public.com_adjuntos (
  id uuid primary key default gen_random_uuid(),
  mensaje_id uuid not null references public.com_mensajes(id) on delete cascade,
  nombre text not null, mime text not null, tamano int, ruta text, referencia jsonb, -- cómo volver a pedirlo al canal
  estado text not null default 'pendiente' check (estado in ('pendiente', 'listo', 'fallido', 'no_admitido')), intentos int not null default 0, reservado_en timestamptz,
  transcripcion text
);
create index com_adjuntos_mensaje on public.com_adjuntos (mensaje_id);
create index com_adjuntos_pendientes on public.com_adjuntos (id) where estado = 'pendiente';
create table public.com_eventos (
  id bigint generated always as identity primary key,
  conversacion_id uuid not null references public.com_conversaciones(id) on delete cascade,
  momento timestamptz not null default clock_timestamp(), autor_id uuid default auth.uid() references public.users(id) on delete set null, suceso text not null, detalle text
);
create index com_eventos_conversacion on public.com_eventos (conversacion_id, momento);
create table public.com_leidos (
  conversacion_id uuid not null references public.com_conversaciones(id) on delete cascade, user_id uuid not null references public.users(id) on delete cascade, hasta timestamptz not null,
  primary key (conversacion_id, user_id)
);
create table public.com_vinculos (
  id uuid primary key default gen_random_uuid(),
  conversacion_id uuid not null references public.com_conversaciones(id) on delete cascade,
  incidencia_id uuid references public.incidencias(id) on delete cascade, orden_id uuid references public.work_orders(id) on delete cascade,
  creado_en timestamptz not null default now(), creado_por uuid default auth.uid() references public.users(id) on delete set null,
  check (num_nonnulls(incidencia_id, orden_id) = 1), unique (conversacion_id, incidencia_id), unique (conversacion_id, orden_id)
);
create index com_vinculos_incidencia on public.com_vinculos (incidencia_id);
create index com_vinculos_orden on public.com_vinculos (orden_id);
create table public.com_plantillas (
  id uuid primary key default gen_random_uuid(), workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> '' and length(nombre) <= 80), texto text not null check (btrim(texto) <> '' and length(texto) <= 2000), unique (workspace_id, nombre)
);

-- El consumo de IA dice de qué canal y conversación sale. «peticion» es la consulta, el mensaje o el adjunto que la ha provocado.
alter table public.agente_consultas drop constraint agente_consultas_canal_check, add constraint agente_consultas_canal_check check (canal in ('aplicacion', 'telegram', 'whatsapp')),
  add column conversacion_id uuid references public.com_conversaciones(id) on delete set null;
alter table public.ia_operaciones add column canal text not null default 'aplicacion', add column conversacion_id uuid references public.com_conversaciones(id) on delete set null;
create function public.ia_operacion_canal() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  select x.canal, x.conversacion_id into new.canal, new.conversacion_id from (
    select canal, conversacion_id from agente_consultas where id = new.peticion
    union all select canal, conversacion_id from com_mensajes where id = new.peticion
    union all select m.canal, m.conversacion_id from com_adjuntos a join com_mensajes m on m.id = a.mensaje_id where a.id = new.peticion) x limit 1;
  new.canal := coalesce(new.canal, 'aplicacion');
  return new;
end $$;
create trigger canal before insert on public.ia_operaciones for each row execute function public.ia_operacion_canal();

-- Notas de voz: una función más de la administración de IA, apagada hasta que se le asigne un modelo que admita audio.
alter table public.ia_funciones drop constraint ia_funciones_funcion_check, add constraint ia_funciones_funcion_check check (funcion in ('consulta', 'diagnostico', 'vision', 'clasificacion', 'busqueda', 'documental', 'informes', 'transcripcion')),
  drop constraint ia_funciones_capacidades_check, add constraint ia_funciones_capacidades_check check (capacidades <@ '{texto,imagen,json,vectores,audio}');
alter table public.ia_modelos drop constraint ia_modelos_capacidades_check, add constraint ia_modelos_capacidades_check check (capacidades <@ '{texto,imagen,json,vectores,audio}');
create or replace function public.ia_funciones_base() returns table (funcion text, capacidades text[], max_entrada int, max_salida int, max_segundos int) language sql immutable set search_path = pg_catalog, pg_temp as $$
  values ('consulta', '{texto}'::text[], 30000, 1500, 60), ('diagnostico', '{texto}', 60000, 4000, 110), ('vision', '{texto,imagen}', 60000, 1500, 60), ('clasificacion', '{texto}', 10000, 1000, 30),
    ('busqueda', '{vectores}', 30000, 0, 20), ('documental', '{texto}', 60000, 2500, 90), ('informes', '{texto}', 30000, 2500, 60), ('transcripcion', '{texto,audio}', 30000, 2000, 60) $$;

-- Ficheros recibidos y enviados: empresa/conversación/fichero. Se añaden y se leen; ni se cambian ni se borran.
insert into storage.buckets(id, name, public, file_size_limit) values ('comunicaciones', 'comunicaciones', false, 20971520);

do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' and tablename like 'com\_%' loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- 3. Quién ve qué ----------------------------------------------------------------------------------------------------------------------------
-- Quien solo trabaja sobre lo asignado ve, si su rol tiene la bandeja, lo que se le ha asignado y su propia conversación.
create function public.com_ve(p_conversacion uuid, p_nivel text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from com_conversaciones v join com_contactos c on c.id = v.contacto_id where v.id = p_conversacion and permiso_interno(v.workspace_id, 'communications', p_nivel)
    and (not solo_trabajo_asignado(v.workspace_id) or v.responsable_id = auth.uid() or c.user_id = auth.uid())) $$;
create function public.com_exigir(p_conversacion uuid, p_nivel text) returns uuid language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not com_ve(p_conversacion, p_nivel) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return (select workspace_id from com_conversaciones where id = p_conversacion);
end $$;
create function public.com_exigir_canales(p_workspace uuid) returns void language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not permiso_interno(p_workspace, 'channels_admin', 'write') then raise exception 'Sin permiso' using errcode = '42501'; end if;
end $$;
create function public.com_ve_fichero(p_ruta text, p_nivel text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from com_conversaciones v where v.id::text = split_part(p_ruta, '/', 2) and v.workspace_id::text = split_part(p_ruta, '/', 1) and com_ve(v.id, p_nivel)) $$;
create policy mr_comunicaciones_lectura on storage.objects for select to authenticated using (bucket_id = 'comunicaciones' and public.com_ve_fichero(name, 'read'));
create policy mr_comunicaciones_alta on storage.objects for insert to authenticated with check (bucket_id = 'comunicaciones' and public.com_ve_fichero(name, 'write'));
create function public.com_nombre(p_usuario uuid) returns text language sql stable set search_path = public, pg_temp as $$ select coalesce(nullif(btrim(display_name), ''), email) from users where id = p_usuario $$;
create function public.com_nombre_contacto(c public.com_contactos) returns text language sql stable set search_path = public, pg_temp as $$
  select coalesce(com_nombre(c.user_id), nullif(btrim(c.nombre), ''), (select coalesce(nullif(btrim(i.alias), ''), i.telefono) from com_identidades i where i.contacto_id = c.id order by i.activa desc limit 1), 'Desconocido') $$;
-- Persona que hay detrás de una dirección, si sigue vinculada y sigue en la empresa.
create function public.com_persona(p_identidad uuid) returns uuid language sql stable set search_path = public, pg_temp as $$
  select c.user_id from com_identidades i join com_contactos c on c.id = i.contacto_id where i.id = p_identidad and i.activa and i.verificada_en is not null
    and (exists (select 1 from workspace_members m where m.workspace_id = c.workspace_id and m.user_id = c.user_id) or exists (select 1 from workspaces w where w.id = c.workspace_id and w.owner_id = c.user_id)) $$;

-- 4. Bandeja ---------------------------------------------------------------------------------------------------------------------------------
create function public.com_fila(v public.com_conversaciones) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object('id', v.id, 'nombre', com_nombre_contacto(c), 'user_id', c.user_id, 'atencion', v.atencion, 'pendiente', v.pendiente, 'responsable_id', v.responsable_id, 'responsable', com_nombre(v.responsable_id), 'ultimo_en', v.ultimo_en,
    'verificado', exists (select 1 from com_identidades i where i.contacto_id = c.id and com_persona(i.id) is not null),
    'canales', (select coalesce(jsonb_agg(distinct i.canal), '[]') from com_identidades i where i.contacto_id = c.id),
    'sin_leer', (select count(*) from com_mensajes m where m.conversacion_id = v.id and m.direccion = 'entrante' and m.creado_en > coalesce((select hasta from com_leidos l where l.conversacion_id = v.id and l.user_id = auth.uid()), '-infinity')),
    'ultimo', (select jsonb_build_object('texto', left(m.texto, 160), 'canal', m.canal, 'direccion', m.direccion, 'autor', m.autor, 'adjunto', (select a.mime from com_adjuntos a where a.mensaje_id = m.id limit 1)) from com_mensajes m
      where m.conversacion_id = v.id and m.direccion <> 'nota' order by m.creado_en desc limit 1))
  from com_contactos c where c.id = v.contacto_id $$;
create function public.com_bandeja(p_workspace uuid, p_filtro jsonb default '{}', p_limite int default 50) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare q text := nullif(btrim(p_filtro->>'q'), ''); r jsonb; n jsonb;
begin
  if not permiso_interno(p_workspace, 'communications', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  with visibles as materialized (select v.*, com_fila(v) fila from com_conversaciones v where v.workspace_id = p_workspace and com_ve(v.id, 'read'))
  , vistas as (select v.id, v.ultimo_en, v.fila, v.contacto_id, v.atencion, v.fila->'canales' canales, array_remove(array['todas', case when (v.fila->>'sin_leer')::int > 0 then 'sin_leer' end, case when v.pendiente then 'pendientes' end,
      case when v.responsable_id = auth.uid() and v.atencion <> 'resuelta' then 'mias' end, case when v.responsable_id is null and v.atencion in ('revision', 'persona') then 'sin_asignar' end,
      case when v.atencion = 'resuelta' then 'resueltas' end], null) vistas from visibles v)
  , elegidas as (select x.* from vistas x join com_contactos c on c.id = x.contacto_id where coalesce(p_filtro->>'vista', 'todas') = any (x.vistas)
      and (p_filtro->>'canal' is null or x.canales ? (p_filtro->>'canal')) and (p_filtro->>'estado' is null or x.atencion = p_filtro->>'estado')
      and (p_filtro->>'persona' is null or c.user_id = (p_filtro->>'persona')::uuid)
      and (p_filtro->>'cuadrilla' is null or exists (select 1 from cuadrilla_miembros m where m.cuadrilla_id = (p_filtro->>'cuadrilla')::uuid and m.user_id = c.user_id))
      and (p_filtro->>'contrata' is null or c.vendor_id = (p_filtro->>'contrata')::uuid or exists (select 1 from cuadrilla_miembros m join cuadrillas k on k.id = m.cuadrilla_id where m.user_id = c.user_id and k.vendor_id = (p_filtro->>'contrata')::uuid))
      and (p_filtro->>'zona' is null or exists (select 1 from cuadrilla_miembros m join cuadrilla_zonas z on z.cuadrilla_id = m.cuadrilla_id where m.user_id = c.user_id and z.zona_id in (select zonas_incluidas((p_filtro->>'zona')::uuid))))
      and (q is null or position(lower(q) in lower(x.fila->>'nombre')) > 0 or exists (select 1 from com_identidades i where i.contacto_id = c.id and (position(q in coalesce(i.telefono, '')) > 0 or position(lower(q) in lower(coalesce(i.alias, ''))) > 0))
        or exists (select 1 from com_mensajes m where m.conversacion_id = x.id and position(lower(q) in lower(m.texto)) > 0)))
  select (select coalesce(jsonb_agg(e.fila order by e.ultimo_en desc), '[]') from (select * from elegidas order by ultimo_en desc limit least(greatest(p_limite, 1), 500)) e),
    (select coalesce(jsonb_object_agg(k, c), '{}') from (select k, count(*) c from vistas, unnest(vistas) k group by k) s) || jsonb_build_object('total', (select count(*) from elegidas)) into r, n;
  return jsonb_build_object('conversaciones', r, 'contadores', n, 'escribe', permiso_interno(p_workspace, 'communications', 'write'));
end $$;
create function public.com_pendientes(p_workspace uuid) returns int language sql stable security definer set search_path = public, pg_temp as $$
  select count(*)::int from com_conversaciones v where v.workspace_id = p_workspace and v.pendiente and com_ve(v.id, 'read') $$;

create function public.com_hilo(p_conversacion uuid, p_antes timestamptz default null) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform com_exigir(p_conversacion, 'read');
  return (select coalesce(jsonb_agg(x.fila order by x.creado_en), '[]') from (select m.creado_en, jsonb_build_object('id', m.id, 'direccion', m.direccion, 'canal', m.canal, 'autor', m.autor, 'persona', com_nombre(m.autor_id), 'texto', m.texto,
      'estado', m.estado, 'error', m.error, 'creado_en', m.creado_en, 'enviado_en', m.enviado_en, 'entregado_en', m.entregado_en, 'leido_en', m.leido_en, 'agente', m.agente,
      'adjuntos', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'nombre', a.nombre, 'mime', a.mime, 'tamano', a.tamano, 'ruta', a.ruta, 'estado', a.estado, 'transcripcion', a.transcripcion)), '[]') from com_adjuntos a where a.mensaje_id = m.id)) fila
    from com_mensajes m where m.conversacion_id = p_conversacion and (p_antes is null or m.creado_en < p_antes) order by m.creado_en desc limit 60) x);
end $$;
-- Columna de contexto. Cada incidencia y cada orden se enseñan solo si quien mira puede verlas por sí mismo.
create function public.com_ve_orden(o public.work_orders) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select permiso_interno(o.workspace_id, 'work_orders', 'read') and (not solo_trabajo_asignado(o.workspace_id) or orden_a_mi_cargo(o.assigned_to, o.cuadrilla_id)) $$;
create function public.com_conversacion(p_conversacion uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v com_conversaciones; c com_contactos;
begin
  perform com_exigir(p_conversacion, 'read');
  select * into v from com_conversaciones where id = p_conversacion; select * into c from com_contactos where id = v.contacto_id;
  return com_fila(v) || jsonb_build_object('escribe', com_ve(v.id, 'write'), 'alias', c.nombre, 'vendor_id', c.vendor_id, 'sin_agente', v.sin_agente,
    'correo', (select email from users where id = c.user_id), 'telefono', (select phone_number from users where id = c.user_id),
    'rol', (select coalesce(t.name, m.role::text) from workspace_members m left join workspace_role_templates t on t.id = m.role_template_id where m.workspace_id = v.workspace_id and m.user_id = c.user_id),
    'identidades', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'canal', i.canal, 'telefono', i.telefono, 'alias', i.alias, 'verificada', com_persona(i.id) is not null, 'activa', i.activa,
      'disponible', i.activa and exists (select 1 from com_canales k where k.tipo = i.canal and k.workspace_id = v.workspace_id and k.activo)) order by i.activa desc, i.canal), '[]') from com_identidades i where i.contacto_id = c.id),
    'agente_disponible', exists (select 1 from com_identidades i join com_canales k on k.tipo = i.canal and k.workspace_id = v.workspace_id and k.activo and k.agente where i.contacto_id = c.id and com_persona(i.id) is not null),
    'cuadrillas', (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'nombre', k.nombre, 'contrata', (select company_name from vendors where id = k.vendor_id),
      'zonas', (select coalesce(jsonb_agg(z.nombre order by z.nombre), '[]') from cuadrilla_zonas cz join zonas z on z.id = cz.zona_id where cz.cuadrilla_id = k.id)) order by k.nombre), '[]')
      from cuadrilla_miembros m join cuadrillas k on k.id = m.cuadrilla_id where m.user_id = c.user_id and k.workspace_id = v.workspace_id and k.activa),
    'contrata', (select company_name from vendors where id = c.vendor_id),
    'vinculos', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'tipo', case when i.id is null then 'orden' else 'incidencia' end, 'entidad', coalesce(i.id, o.id), 'numero', coalesce('INC-' || i.numero, o.number), 'titulo', coalesce(i.titulo, o.title), 'estado', coalesce(i.estado, o.status::text)) order by x.creado_en desc), '[]')
      from com_vinculos x left join incidencias i on i.id = x.incidencia_id and ve_incidencia(i.workspace_id, i.id) left join work_orders o on o.id = x.orden_id and com_ve_orden(o) where x.conversacion_id = v.id and (i.id is not null or o.id is not null)),
    'trabajos', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'numero', o.number, 'titulo', o.title, 'estado', o.status, 'incidencia_id', o.incidencia_id) order by o.created_at desc), '[]') from (select * from work_orders o where c.user_id is not null and o.workspace_id = v.workspace_id
      and o.status not in ('completed', 'cancelled') and (o.assigned_to = c.user_id or o.cuadrilla_id in (select cuadrilla_id from cuadrilla_miembros where user_id = c.user_id)) and com_ve_orden(o) order by o.created_at desc limit 10) o),
    'eventos', (select coalesce(jsonb_agg(jsonb_build_object('momento', e.momento, 'persona', com_nombre(e.autor_id), 'suceso', e.suceso, 'detalle', e.detalle) order by e.momento desc), '[]') from (select * from com_eventos where conversacion_id = v.id order by momento desc limit 30) e),
    'personas', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'nombre', com_nombre(p.id)) order by com_nombre(p.id)), '[]') from users p where com_puede_atender(v.workspace_id, p.id)));
end $$;
-- Quién puede llevar conversaciones, para asignarlas. La misma regla que workspace_member_module_level, para otra persona.
create function public.com_puede_atender(p_workspace uuid, p_usuario uuid, p_modulo text default 'communications') returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from workspaces where id = p_workspace and owner_id = p_usuario)
    or exists (select 1 from workspace_members m left join workspace_role_templates t on t.id = m.role_template_id where m.workspace_id = p_workspace and m.user_id = p_usuario
      and (m.role::text in ('admin', 'master_admin') or t.is_admin or coalesce(t.module_permissions->>p_modulo, m.module_permissions->>p_modulo) = 'write')) $$;

create function public.com_leer(p_conversacion uuid, p_leida boolean default true) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform com_exigir(p_conversacion, 'read');
  if p_leida then insert into com_leidos values (p_conversacion, auth.uid(), clock_timestamp()) on conflict (conversacion_id, user_id) do update set hasta = excluded.hasta;
  else delete from com_leidos where conversacion_id = p_conversacion and user_id = auth.uid(); end if;
end $$;

-- El agente deja de actuar en cuanto entra una persona: lo que tuviera en cola no sale.
create function public.com_parar_agente(p_conversacion uuid) returns void language plpgsql set search_path = public, pg_temp as $$
begin
  update com_mensajes set agente = 'no' where conversacion_id = p_conversacion and agente = 'pendiente';
  update com_mensajes set estado = 'cancelado', error = 'Una persona ha tomado la conversación' where conversacion_id = p_conversacion and estado = 'pendiente' and autor = 'agente';
end $$;
create function public.com_atender(p_conversacion uuid, p_accion text, p_persona uuid default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare ws uuid := com_exigir(p_conversacion, 'write'); v com_conversaciones; quien uuid := auth.uid();
begin
  select * into v from com_conversaciones where id = p_conversacion for update;
  if p_accion = 'devolver' then
    if not (com_conversacion(p_conversacion)->>'agente_disponible')::boolean then raise exception 'El agente no puede atender esta conversación: falta activarlo en el canal o verificar a la persona' using errcode = '23514'; end if;
    update com_conversaciones set atencion = 'agente', sin_agente = false, responsable_id = null, pendiente = false where id = p_conversacion;
  elsif p_accion = 'resolver' then
    perform com_parar_agente(p_conversacion);
    update com_conversaciones set atencion = 'resuelta', pendiente = false where id = p_conversacion;
  elsif p_accion in ('asumir', 'asignar', 'solo_persona', 'reabrir') then
    if p_accion = 'asignar' then quien := p_persona; end if;
    if quien is null or not com_puede_atender(ws, quien) then raise exception 'Esa persona no puede atender conversaciones' using errcode = '23514'; end if;
    perform com_parar_agente(p_conversacion);
    update com_conversaciones set sin_agente = sin_agente or p_accion = 'solo_persona', atencion = case when sin_agente or p_accion = 'solo_persona' then 'persona' else 'asignada' end,
      responsable_id = case when p_accion = 'solo_persona' then coalesce(responsable_id, quien) else quien end where id = p_conversacion;
    if quien <> auth.uid() and quien is distinct from v.responsable_id then
      insert into notifications(user_id, workspace_id, type, title, body, metadata) select quien, ws, 'com_asignada', 'Te han asignado una conversación', com_nombre_contacto(c), jsonb_build_object('route', '/communications?c=' || p_conversacion) from com_contactos c where c.id = v.contacto_id;
    end if;
  else raise exception 'Acción desconocida' using errcode = '23514'; end if;
  insert into com_eventos(conversacion_id, suceso, detalle) values (p_conversacion, p_accion, case when p_accion = 'asignar' then com_nombre(quien) end);
end $$;
insert into public.notification_types(code, description, email_pref_key, push_pref_key)
  select x.code, x.description, t.email_pref_key, t.push_pref_key from public.notification_types t, (values ('com_asignada', 'Te asignan una conversación'), ('com_canal', 'Un canal de comunicación deja de funcionar')) x(code, description) where t.code = 'sla_aviso';

-- Sin canal es una nota interna. «p_id» lo pone la aplicación: repetir el envío no lo duplica.
create function public.com_escribir(p_conversacion uuid, p_id uuid, p_texto text, p_canal text default null, p_adjunto jsonb default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare ws uuid := com_exigir(p_conversacion, 'write'); i uuid; f record;
begin
  perform 1 from com_conversaciones where id = p_conversacion for update;
  if exists (select 1 from com_mensajes where id = p_id and conversacion_id = p_conversacion and autor_id = auth.uid()) then return; end if;
  if btrim(coalesce(p_texto, '')) = '' and p_adjunto is null then raise exception 'Escribe un mensaje' using errcode = '23514'; end if;
  if length(p_texto) > 4000 then raise exception 'El mensaje es demasiado largo: 4.000 caracteres como máximo' using errcode = '23514'; end if;
  if p_canal is not null then
    if not exists (select 1 from com_canales where tipo = p_canal and workspace_id = ws and activo) then raise exception 'Este canal está desactivado' using errcode = '23514'; end if;
    select x.id into i from com_identidades x join com_conversaciones v on v.contacto_id = x.contacto_id where v.id = p_conversacion and x.canal = p_canal and x.activa;
    if not found then raise exception 'Este contacto no tiene ese canal' using errcode = '23514'; end if;
  end if;
  if p_canal = 'telegram' and p_adjunto is not null and length(p_texto) > 1024 then raise exception 'Telegram admite 1.024 caracteres junto a un fichero: envía el texto aparte' using errcode = '23514'; end if;
  if p_adjunto is not null then
    select (metadata->>'size')::int tamano, metadata->>'mimetype' mime into f from storage.objects where bucket_id = 'comunicaciones' and name = p_adjunto->>'ruta' and owner_id = auth.uid()::text and name like ws || '/' || p_conversacion || '/%';
    if not found then raise exception 'El fichero no se ha subido' using errcode = '23514'; end if;
  end if;
  insert into com_mensajes(id, conversacion_id, direccion, canal, identidad_id, autor, autor_id, texto, estado)
  values (p_id, p_conversacion, case when p_canal is null then 'nota' else 'saliente' end, p_canal, i, 'persona', auth.uid(), btrim(coalesce(p_texto, '')), case when p_canal is not null then 'pendiente' end);
  if p_adjunto is not null then
    insert into com_adjuntos(mensaje_id, nombre, mime, tamano, ruta, estado) values (p_id, left(p_adjunto->>'nombre', 200), coalesce(f.mime, 'application/octet-stream'), f.tamano, p_adjunto->>'ruta', 'listo');
  end if;
  if p_canal is null then return; end if;
  -- Responder es asumir: el agente y una persona no contestan a la vez.
  perform com_parar_agente(p_conversacion);
  update com_conversaciones set pendiente = false, ultimo_en = clock_timestamp(), responsable_id = coalesce(responsable_id, auth.uid()), atencion = case when sin_agente then 'persona' else 'asignada' end where id = p_conversacion;
  insert into com_leidos values (p_conversacion, auth.uid(), clock_timestamp()) on conflict (conversacion_id, user_id) do update set hasta = excluded.hasta;
end $$;
-- Volver a intentar lo que no salió. Si no se sabe si llegó, lo decide una persona.
create function public.com_reenviar(p_mensaje uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform com_exigir((select conversacion_id from com_mensajes where id = p_mensaje), 'write');
  update com_mensajes set estado = 'pendiente', error = null, intentos = 0, siguiente_en = now(), creado_en = clock_timestamp() where id = p_mensaje and estado in ('fallido', 'desconocido', 'cancelado') and autor <> 'agente';
end $$;

create function public.com_vincular(p_conversacion uuid, p_tipo text, p_entidad uuid, p_quitar boolean default false) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare ws uuid := com_exigir(p_conversacion, 'write'); nombre text;
begin
  if p_tipo = 'incidencia' then select 'INC-' || numero into nombre from incidencias where id = p_entidad and workspace_id = ws and ve_incidencia(ws, id);
  else select number into nombre from work_orders o where id = p_entidad and workspace_id = ws and com_ve_orden(o); end if;
  if nombre is null then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_quitar then delete from com_vinculos where conversacion_id = p_conversacion and p_entidad in (incidencia_id, orden_id);
  else insert into com_vinculos(conversacion_id, incidencia_id, orden_id) values (p_conversacion, case when p_tipo = 'incidencia' then p_entidad end, case when p_tipo <> 'incidencia' then p_entidad end) on conflict do nothing; end if;
  if found then insert into com_eventos(conversacion_id, suceso, detalle) values (p_conversacion, case when p_quitar then 'desvincular' else 'vincular' end, nombre); end if;
end $$;
create function public.com_guardar_contacto(p_conversacion uuid, p_nombre text, p_contrata uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare ws uuid := com_exigir(p_conversacion, 'write');
begin
  if p_contrata is not null and not exists (select 1 from vendors where id = p_contrata and workspace_id = ws) then raise exception 'La contrata no es de esta empresa' using errcode = '23514'; end if;
  update com_contactos set nombre = nullif(btrim(p_nombre), ''), vendor_id = p_contrata where id = (select contacto_id from com_conversaciones where id = p_conversacion);
  insert into com_eventos(conversacion_id, suceso) values (p_conversacion, 'contacto');
end $$;
-- Las mismas conversaciones, vistas desde la ficha de una persona, una incidencia o una orden.
create function public.com_historial(p_workspace uuid, p_tipo text, p_entidad uuid) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(com_fila(v) order by v.ultimo_en desc), '[]') from com_conversaciones v where v.workspace_id = p_workspace and com_ve(v.id, 'read') and case p_tipo
    when 'persona' then exists (select 1 from com_contactos c where c.id = v.contacto_id and c.user_id = p_entidad)
    when 'incidencia' then ve_incidencia(p_workspace, p_entidad) and exists (select 1 from com_vinculos x where x.conversacion_id = v.id and (x.incidencia_id = p_entidad or x.orden_id in (select id from work_orders where incidencia_id = p_entidad)))
    else exists (select 1 from com_vinculos x join work_orders o on o.id = x.orden_id where x.conversacion_id = v.id and o.id = p_entidad and com_ve_orden(o)) end $$;

create function public.com_plantillas(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not permiso_interno(p_workspace, 'communications', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(p) order by p.nombre), '[]') from com_plantillas p where p.workspace_id = p_workspace);
end $$;
create function public.com_guardar_plantilla(p_workspace uuid, p_id uuid, p_nombre text, p_texto text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not permiso_interno(p_workspace, 'communications', 'write') or solo_trabajo_asignado(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_texto is null then delete from com_plantillas where id = p_id and workspace_id = p_workspace;
  elsif p_id is null then insert into com_plantillas(workspace_id, nombre, texto) values (p_workspace, btrim(p_nombre), btrim(p_texto));
  else update com_plantillas set nombre = btrim(p_nombre), texto = btrim(p_texto) where id = p_id and workspace_id = p_workspace; end if;
end $$;

-- 5. Canales y vinculación de cada persona ---------------------------------------------------------------------------------------------------
create function public.com_canales_panel(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not permiso_interno(p_workspace, 'channels_admin', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return jsonb_build_object('administra', permiso_interno(p_workspace, 'channels_admin', 'write'), 'ia', to_jsonb(array(select funcion from ia_funciones where workspace_id = p_workspace and ia_lista(p_workspace, funcion))),
    'canales', (select jsonb_agg(coalesce(to_jsonb(c) - 'clave_cifrada' - 'ultimo' - 'ultimo_en' || jsonb_build_object('vinculadas', (select count(*) from com_identidades i join com_contactos k on k.id = i.contacto_id where i.canal = c.tipo and k.workspace_id = p_workspace and com_persona(i.id) is not null),
        'hoy', (select count(*) from com_mensajes m where m.canal = c.tipo and m.creado_en > now() - interval '1 day'), 'en_cola', (select count(*) from com_mensajes m where m.canal = c.tipo and m.estado = 'pendiente'),
        'fallidos', (select count(*) from com_mensajes m where m.canal = c.tipo and m.estado in ('fallido', 'desconocido') and m.creado_en > now() - interval '7 days')), jsonb_build_object('tipo', t, 'estado', 'sin_configurar', 'activo', false)) order by t desc)
      from unnest(array['whatsapp', 'telegram']) t left join com_canales c on c.tipo = t and c.workspace_id = p_workspace));
end $$;
create function public.com_guardar_canal(p_workspace uuid, p_tipo text, p jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c com_canales;
begin
  perform com_exigir_canales(p_workspace);
  select * into c from com_canales where tipo = p_tipo and workspace_id = p_workspace for update;
  if not found or (c.estado = 'sin_configurar' and (p->>'activo')::boolean) then raise exception 'Conecta primero el canal' using errcode = '23514'; end if;
  update com_canales set activo = coalesce((p->>'activo')::boolean, activo), agente = coalesce((p->>'agente')::boolean, agente),
    funciones = case when p ? 'funciones' then array(select jsonb_array_elements_text(p->'funciones')) else funciones end, respuesta_desconocidos = coalesce(p->>'respuesta_desconocidos', respuesta_desconocidos),
    por_minuto = coalesce((p->>'por_minuto')::int, por_minuto), por_hora = coalesce((p->>'por_hora')::int, por_hora), por_dia = coalesce((p->>'por_dia')::int, por_dia), fallos = 0, reintento_en = null where id = c.id;
  if not coalesce((p->>'activo')::boolean, true) then update com_mensajes set estado = 'cancelado', error = 'Canal desactivado' where canal = p_tipo and estado = 'pendiente'; end if;
end $$;
create function public.com_mis_canales(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not is_workspace_member(p_workspace) or is_external_portal_user(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('tipo', c.tipo, 'cuenta', c.cuenta, 'agente', c.agente, 'vinculado', i.alias_, 'desde', i.verificada_en) order by c.tipo desc), '[]') from com_canales c
    left join lateral (select coalesce(i.telefono, i.alias, 'vinculado') alias_, i.verificada_en from com_identidades i join com_contactos k on k.id = i.contacto_id where i.canal = c.tipo and i.activa and i.verificada_en is not null and k.user_id = auth.uid() and k.workspace_id = p_workspace limit 1) i on true
    where c.workspace_id = p_workspace and c.activo and c.cuenta is not null);
end $$;
-- Código de un solo uso; solo se guarda su huella.
create function public.com_codigo(p_workspace uuid, p_canal text) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare r text := replace(gen_random_uuid()::text, '-', '');
begin
  if not is_workspace_member(p_workspace) or is_external_portal_user(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from com_canales where workspace_id = p_workspace and tipo = p_canal and activo) then raise exception 'Este canal está desactivado' using errcode = '23514'; end if;
  insert into com_codigos values (auth.uid(), p_canal, p_workspace, sha256(r::bytea), now() + interval '10 minutes')
  on conflict (user_id, canal) do update set workspace_id = excluded.workspace_id, codigo = excluded.codigo, caduca = excluded.caduca;
  return r;
end $$;
create function public.com_desvincular_mio(p_canal text) returns void language sql security definer set search_path = public, pg_temp as $$
  update com_identidades i set activa = false, verificada_en = null from com_contactos c where c.id = i.contacto_id and c.user_id = auth.uid() and i.canal = p_canal and i.activa $$;
-- Quien atiende puede cortar en el acto una vinculación (teléfono perdido, baja).
create function public.com_revocar(p_identidad uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare v uuid := (select v.id from com_identidades i join com_conversaciones v on v.contacto_id = i.contacto_id where i.id = p_identidad);
begin
  perform com_exigir(v, 'write');
  update com_identidades set activa = false, verificada_en = null where id = p_identidad;
  update com_mensajes set estado = 'cancelado', error = 'Vinculación retirada' where identidad_id = p_identidad and estado = 'pendiente';
  insert into com_eventos(conversacion_id, suceso) values (v, 'revocar');
end $$;

-- 6. Lo que usa el servidor ------------------------------------------------------------------------------------------------------------------
create function public.com_desde() returns bigint language sql stable set search_path = public, pg_temp as $$
  -- Tras una semana sin mensajes Telegram vuelve a numerar desde un valor cualquiera: a los seis días se deja de comparar con el último.
  select case when ultimo_en < now() - interval '6 days' then 0 else ultimo + 1 end from com_canales where tipo = 'telegram' and activo $$;
create function public.com_avanzar(p_numero bigint) returns void language sql set search_path = public, pg_temp as $$ update com_canales set ultimo = p_numero, ultimo_en = now() where tipo = 'telegram' and p_numero >= com_desde() $$;

-- Devuelve a nombre de quién queda, para que se vea en el chat: un enlace ajeno no pasa desapercibido.
create function public.com_verificar(p_canal text, p_codigo text, p jsonb) returns text language plpgsql set search_path = public, pg_temp as $$
declare k com_codigos; i com_identidades; suyo uuid; nuevo uuid; v uuid;
begin
  delete from com_codigos where canal = p_canal and codigo = sha256(p_codigo::bytea) and caduca > now() returning * into k;
  if not found or not exists (select 1 from com_canales where tipo = p_canal and workspace_id = k.workspace_id and activo) then return null; end if;
  update com_identidades x set activa = false, verificada_en = null from com_contactos c where c.id = x.contacto_id and c.user_id = k.user_id and x.canal = p_canal and x.activa and x.externo <> p->>'externo'; -- vincular otro teléfono sustituye al anterior
  select id into suyo from com_contactos where workspace_id = k.workspace_id and user_id = k.user_id;
  select * into i from com_identidades where canal = p_canal and externo = p->>'externo' and activa for update;
  if i.id is not null and suyo is null and exists (select 1 from com_contactos where id = i.contacto_id and user_id is null) then
    update com_contactos set user_id = k.user_id where id = i.contacto_id; suyo := i.contacto_id; -- lo que escribió antes de vincularse queda en su conversación
  elsif i.id is not null and i.contacto_id is distinct from suyo then
    update com_identidades set activa = false, verificada_en = null where id = i.id; i := null;
  end if;
  if suyo is null then insert into com_contactos(workspace_id, user_id) values (k.workspace_id, k.user_id) returning id into suyo; end if;
  if i.id is null then insert into com_identidades(contacto_id, canal, externo, telefono, alias, verificada_en) values (suyo, p_canal, p->>'externo', p->>'telefono', left(p->>'alias', 200), now());
  else update com_identidades set verificada_en = now() where id = i.id; end if;
  insert into com_conversaciones(workspace_id, contacto_id, atencion) values (k.workspace_id, suyo, 'resuelta') on conflict (contacto_id) do nothing;
  select id into v from com_conversaciones where contacto_id = suyo;
  insert into com_eventos(conversacion_id, autor_id, suceso, detalle) values (v, k.user_id, 'verificar', p_canal);
  return (select com_nombre(k.user_id) || ' (' || name || ')' from workspaces where id = k.workspace_id);
end $$;
-- Solo quien está vinculado puede desvincularse: a un desconocido le serviría para estrenar contacto y saltarse los límites.
create function public.com_olvidar(p_canal text, p_externo text) returns boolean language sql set search_path = public, pg_temp as $$
  with x as (update com_identidades set activa = false, verificada_en = null where canal = p_canal and externo = p_externo and activa and verificada_en is not null returning 1) select exists (select 1 from x) $$;

-- Guarda un mensaje que llega, una sola vez, y decide quién lo atiende.
create function public.com_recibir(p_canal text, p jsonb) returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare c com_canales; i com_identidades; v com_conversaciones; m uuid; conocida boolean; estado_ text; a jsonb;
begin
  select * into c from com_canales where tipo = p_canal and activo;
  if not found then return null; end if;
  perform pg_advisory_xact_lock(hashtextextended('com' || p_canal || (p->>'externo'), 0));
  if exists (select 1 from com_mensajes where canal = p_canal and externo_id = p->>'id') then return null; end if;
  select * into i from com_identidades where canal = p_canal and externo = p->>'externo' and activa;
  if not found then
    with k as (insert into com_contactos(workspace_id) values (c.workspace_id) returning id) insert into com_identidades(contacto_id, canal, externo, telefono, alias) select id, p_canal, p->>'externo', p->>'telefono', left(p->>'alias', 200) from k returning * into i;
  else update com_identidades set alias = coalesce(left(p->>'alias', 200), alias), telefono = coalesce(p->>'telefono', telefono) where id = i.id; end if;
  conocida := com_persona(i.id) is not null;
  -- Un desconocido no puede llenar la bandeja.
  if not conocida and (select count(*) from com_mensajes x where x.identidad_id = i.id and x.direccion = 'entrante' and x.creado_en > now() - interval '1 hour') >= 30 then return null; end if;
  insert into com_conversaciones(workspace_id, contacto_id) values (c.workspace_id, i.contacto_id) on conflict (contacto_id) do nothing;
  select * into v from com_conversaciones where contacto_id = i.contacto_id for update;
  estado_ := case when v.atencion in ('asignada', 'persona') then v.atencion when v.sin_agente then 'persona' when v.atencion <> 'revision' and c.agente and conocida then 'agente' else 'revision' end;
  insert into com_mensajes(conversacion_id, direccion, canal, identidad_id, autor, autor_id, texto, externo_id, agente)
  values (v.id, 'entrante', p_canal, i.id, 'contacto', com_persona(i.id), left(coalesce(p->>'texto', ''), 8000), p->>'id', case when estado_ = 'agente' and p->>'orden' is null then 'pendiente' else 'no' end) returning id into m;
  for a in select * from jsonb_array_elements(coalesce(p->'adjuntos', '[]')) loop
    insert into com_adjuntos(mensaje_id, nombre, mime, tamano, referencia, estado) values (m, left(coalesce(a->>'nombre', 'fichero'), 200), coalesce(a->>'mime', 'application/octet-stream'), (a->>'tamano')::int, a->'referencia', coalesce(a->>'estado', 'pendiente'));
  end loop;
  update com_conversaciones set atencion = estado_, pendiente = estado_ <> 'agente', ultimo_en = clock_timestamp(), responsable_id = case when v.atencion = 'resuelta' then null else responsable_id end where id = v.id;
  if not conocida and estado_ = 'revision' and p->>'orden' is null and btrim(c.respuesta_desconocidos) <> '' and not exists (select 1 from com_mensajes where conversacion_id = v.id and autor = 'sistema' and creado_en > now() - interval '1 day') then
    insert into com_mensajes(conversacion_id, direccion, canal, identidad_id, autor, texto, estado) values (v.id, 'saliente', p_canal, i.id, 'sistema', c.respuesta_desconocidos, 'pendiente');
  end if;
  return jsonb_build_object('mensaje', m, 'conversacion', v.id);
end $$;

-- Adjuntos: se descargan al recibirlos y, si falla, se vuelven a pedir a los dos minutos. La reserva evita que una ráfaga de avisos gaste los intentos de una misma descarga.
create function public.com_adjuntos_pendientes() returns setof jsonb language sql set search_path = public, pg_temp as $$
  update com_adjuntos set estado = 'fallido' where estado = 'pendiente' and intentos >= 5 and reservado_en < now() - interval '2 minutes';
  with x as (update com_adjuntos set intentos = intentos + 1, reservado_en = now() where id in (select a.id from com_adjuntos a where a.estado = 'pendiente' and a.intentos < 5 and coalesce(a.reservado_en, '-infinity') < now() - interval '2 minutes' order by a.id limit 10 for update skip locked) returning *)
  select jsonb_build_object('id', x.id, 'canal', m.canal, 'mime', x.mime, 'nombre', x.nombre, 'referencia', x.referencia, 'ultimo', x.intentos >= 5, 'carpeta', v.workspace_id || '/' || v.id) from x join com_mensajes m on m.id = x.mensaje_id join com_conversaciones v on v.id = m.conversacion_id $$;
create function public.com_adjunto_guardar(p_id uuid, p_estado text, p_ruta text default null, p_mime text default null, p_tamano int default null) returns void language sql set search_path = public, pg_temp as $$
  update com_adjuntos set estado = p_estado, ruta = p_ruta, mime = coalesce(p_mime, mime), tamano = coalesce(p_tamano, tamano) where id = p_id and estado = 'pendiente' $$;
create function public.com_transcrito(p_adjunto uuid, p_texto text) returns void language sql set search_path = public, pg_temp as $$ update com_adjuntos set transcripcion = left(p_texto, 8000) where id = p_adjunto $$;

-- Cola de salida. Un envío del que no se sabe si llegó no se repite solo.
create function public.com_salida_reservar(p_canal text) returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare c com_canales; m com_mensajes; i com_identidades;
begin
  perform pg_advisory_xact_lock(hashtextextended('com_salida' || p_canal, 0));
  update com_mensajes set estado = 'desconocido', error = 'No se sabe si ha llegado' where canal = p_canal and estado = 'enviando' and reservado_en < now() - interval '5 minutes';
  update com_mensajes set estado = 'cancelado', error = 'No ha salido en 24 horas' where canal = p_canal and estado = 'pendiente' and creado_en < now() - interval '1 day';
  select * into c from com_canales where tipo = p_canal and activo and estado = 'conectado';
  if not found or (select count(*) filter (where reservado_en > now() - interval '1 minute') >= c.por_minuto or count(*) filter (where reservado_en > now() - interval '1 hour') >= c.por_hora or count(*) >= c.por_dia
    from com_mensajes where canal = p_canal and reservado_en > now() - interval '1 day') then return null; end if;
  loop
    select x.* into m from com_mensajes x where x.canal = p_canal and x.estado = 'pendiente' and x.siguiente_en <= now()
      and not exists (select 1 from com_mensajes y where y.conversacion_id = x.conversacion_id and y.canal = p_canal and y.estado in ('pendiente', 'enviando') and y.creado_en < x.creado_en) order by x.creado_en limit 1 for update skip locked;
    if not found then return null; end if;
    select * into i from com_identidades where id = m.identidad_id and activa;
    exit when found;
    update com_mensajes set estado = 'cancelado', error = 'El contacto ya no tiene este canal' where id = m.id;
  end loop;
  update com_mensajes set estado = 'enviando', reservado_en = now(), intentos = intentos + 1 where id = m.id;
  return jsonb_build_object('id', m.id, 'externo', i.externo, 'texto', m.texto, 'intentos', m.intentos + 1, 'adjunto', (select jsonb_build_object('ruta', a.ruta, 'nombre', a.nombre, 'mime', a.mime) from com_adjuntos a where a.mensaje_id = m.id limit 1));
end $$;
create function public.com_salida_resultado(p_id uuid, p_estado text, p_externo text default null, p_error text default null, p_espera int default 0) returns void language sql set search_path = public, pg_temp as $$
  -- Si mientras salía ha entrado una persona, lo del agente no se reintenta.
  update com_mensajes m set estado = case when p_estado <> 'pendiente' then p_estado when m.autor = 'agente' and exists (select 1 from com_conversaciones v where v.id = m.conversacion_id and v.atencion in ('asignada', 'persona', 'resuelta')) then 'cancelado'
    when intentos >= 6 then 'fallido' else p_estado end, externo_id = coalesce(p_externo, externo_id), error = left(p_error, 300),
    enviado_en = case when p_estado = 'enviado' then clock_timestamp() end, siguiente_en = now() + make_interval(secs => p_espera) where id = p_id and estado = 'enviando' $$;
-- Los acuses llegan repetidos y desordenados: nunca hacen retroceder el estado.
create function public.com_acuse(p_canal text, p_externo text, p_estado text) returns void language sql set search_path = public, pg_temp as $$
  update com_mensajes set estado = p_estado, enviado_en = coalesce(enviado_en, now()), entregado_en = case when p_estado in ('entregado', 'leido') then coalesce(entregado_en, now()) else entregado_en end,
    leido_en = case when p_estado = 'leido' then coalesce(leido_en, now()) else leido_en end, error = case when p_estado = 'fallido' then 'El canal lo ha rechazado' end
  where canal = p_canal and externo_id = p_externo and direccion = 'saliente' and case p_estado when 'fallido' then estado in ('enviado', 'desconocido') when 'enviado' then estado in ('desconocido', 'fallido') when 'entregado' then estado in ('enviado', 'desconocido', 'fallido')
    when 'leido' then estado in ('enviado', 'entregado', 'desconocido', 'fallido') else false end $$;

-- Estado de la conexión. Devuelve si toca reconectar: seis intentos cada vez más espaciados; después, una persona.
create function public.com_estado_canal(p_canal text, p_estado text, p_cuenta text default null, p_error text default null) returns boolean language plpgsql set search_path = public, pg_temp as $$
declare c com_canales; toca boolean := false;
begin
  select * into c from com_canales where tipo = p_canal for update;
  if not found or c.estado = 'sin_configurar' then return false; end if; -- un aviso atrasado no deshace «Desconectar»
  if p_estado = 'conectado' then update com_canales set fallos = 0, reintento_en = null where id = c.id;
  elsif p_estado in ('parado', 'error') and c.activo and c.fallos < 6 and coalesce(c.reintento_en, now()) <= now() then
    toca := true; update com_canales set fallos = fallos + 1, reintento_en = now() + make_interval(mins => (2 ^ fallos)::int) where id = c.id;
  end if;
  update com_canales set estado = p_estado, cuenta = coalesce(p_cuenta, cuenta), error = left(p_error, 300), estado_en = case when estado = p_estado then estado_en else now() end where id = c.id;
  -- Se avisa una vez por caída, aunque pase antes por «arrancando».
  if c.activo and (c.estado = 'conectado' or (c.estado = 'arrancando' and c.fallos = 0)) and p_estado in ('esperando_qr', 'error', 'parado') then
    insert into notifications(user_id, workspace_id, type, title, body, metadata) select d.persona, c.workspace_id, 'com_canal', initcap(p_canal) || ' se ha desconectado', 'Revisa su estado en Ajustes › Canales de comunicación', '{"route": "/settings/channels"}'
    from (select user_id persona from workspace_members where workspace_id = c.workspace_id union select owner_id from workspaces where id = c.workspace_id) d where com_puede_atender(c.workspace_id, d.persona, 'channels_admin');
  end if;
  return toca;
end $$;

-- 7. El agente en la conversación ------------------------------------------------------------------------------------------------------------
-- Siguiente pregunta que atender, con la persona y lo que puede usar ahora. Cada una se atiende una vez como mucho: es preferible pasarla a una persona que pagarla dos veces.
create function public.com_agente_reservar() returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare m com_mensajes; c com_canales; v com_conversaciones; quien uuid; antes text := current_setting('request.jwt.claims', true); ia text[];
begin
  with x as (update com_mensajes set agente = 'fallido' where agente = 'en_curso' and agente_en < now() - interval '10 minutes' returning conversacion_id)
    update com_conversaciones set atencion = 'revision', pendiente = true where id in (select conversacion_id from x) and atencion = 'agente';
  loop
    select x.* into m from com_mensajes x where x.agente = 'pendiente' and not exists (select 1 from com_adjuntos a where a.mensaje_id = x.id and a.estado = 'pendiente')
      and not exists (select 1 from com_mensajes y where y.conversacion_id = x.conversacion_id and (y.agente = 'en_curso' or (y.agente = 'pendiente' and y.creado_en < x.creado_en))) order by x.creado_en limit 1 for update skip locked;
    if not found then return null; end if;
    select * into v from com_conversaciones where id = m.conversacion_id; select * into c from com_canales where tipo = m.canal and workspace_id = v.workspace_id and activo and agente;
    quien := com_persona(m.identidad_id);
    exit when c.id is not null and quien is not null and v.atencion = 'agente';
    update com_mensajes set agente = 'no' where id = m.id;
    update com_conversaciones set atencion = 'revision', pendiente = true where id = v.id and atencion = 'agente';
  end loop;
  update com_mensajes set agente = 'en_curso', agente_en = now() where id = m.id;
  perform set_config('request.jwt.claims', json_build_object('sub', quien, 'role', 'authenticated')::text, true);
  ia := case when permiso_interno(v.workspace_id, 'knowledge', 'read') then array(select f from unnest(ia_disponibles(v.workspace_id)) f where f = 'busqueda' or f = any (c.funciones)) else '{}' end;
  perform set_config('request.jwt.claims', coalesce(antes, ''), true);
  return jsonb_build_object('mensaje', m.id, 'canal', m.canal, 'texto', m.texto, 'usuario', quien, 'empresa', v.workspace_id, 'ia', to_jsonb(ia), 'funciones', to_jsonb(c.funciones),
    -- Una foto suelta vale para la pregunta que llega justo después.
    'adjuntos', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'mime', a.mime, 'ruta', a.ruta, 'estado', a.estado, 'tamano', a.tamano, 'propio', a.mensaje_id = m.id) order by a.mensaje_id = m.id desc), '[]') from com_adjuntos a where a.mensaje_id = m.id
      or a.mensaje_id = (select z.id from (select y.id, y.texto, y.creado_en from com_mensajes y where y.conversacion_id = v.id and y.direccion = 'entrante' and y.creado_en < m.creado_en order by y.creado_en desc limit 1) z where z.texto = '' and z.creado_en > m.creado_en - interval '10 minutes')));
end $$;
-- Pregunta con la identidad y los permisos actuales de la persona vinculada. Lo restringido no sale por un canal externo aunque esa persona pueda verlo.
create function public.com_consultar(p_mensaje uuid, p_pregunta text, p_modelo uuid default null, p_vector text default null) returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare m com_mensajes; ws uuid; quien uuid; antes text := current_setting('request.jwt.claims', true); c uuid; r jsonb;
begin
  select * into m from com_mensajes where id = p_mensaje; quien := com_persona(m.identidad_id); select workspace_id into ws from com_conversaciones where id = m.conversacion_id;
  if quien is null then raise exception 'Sin vincular' using errcode = '42501'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', quien, 'role', 'authenticated')::text, true);
  c := (agente_consultar(ws, p_pregunta, p_modelo => p_modelo, p_vector => p_vector)->>'id')::uuid;
  update agente_consultas set canal = m.canal, conversacion_id = m.conversacion_id where id = c;
  update com_mensajes set consulta_id = c where id = p_mensaje;
  r := agente_contexto(c, quien) - 'reglas' - 'instrucciones' || jsonb_build_object('id', c);
  perform set_config('request.jwt.claims', coalesce(antes, ''), true);
  return r;
end $$;
-- Trabajos abiertos de quien pregunta. Sale de los datos, sin inteligencia artificial.
create function public.com_trabajos(p_mensaje uuid) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('orden', o.number, 'titulo', o.title, 'incidencia', i.numero, 'zona', (select nombre from zonas where id = i.zona_id),
      'vence', (select min(vence_en) from incidencia_plazos p where p.incidencia_id = i.id and p.cumplido_en is null)) order by o.created_at), '[]')
  from (select com_persona(m.identidad_id) quien, v.workspace_id from com_mensajes m join com_conversaciones v on v.id = m.conversacion_id where m.id = p_mensaje) x
  join work_orders o on o.workspace_id = x.workspace_id and o.status not in ('completed', 'cancelled') and (o.assigned_to = x.quien or o.cuadrilla_id in (select cuadrilla_id from cuadrilla_miembros where user_id = x.quien))
  left join incidencias i on i.id = o.incidencia_id $$;
-- Pone en cola la respuesta. Si entretanto ha entrado una persona, queda como nota y no se envía.
create function public.com_agente_responder(p_mensaje uuid, p_textos text[], p_a_persona boolean default false) returns void language plpgsql set search_path = public, pg_temp as $$
declare m com_mensajes; v com_conversaciones; t text;
begin
  select * into v from com_conversaciones where id = (select conversacion_id from com_mensajes where id = p_mensaje) for update;
  update com_mensajes set agente = 'hecho' where id = p_mensaje and agente = 'en_curso' returning * into m;
  if not found then return; end if;
  if v.atencion <> 'agente' then
    insert into com_mensajes(conversacion_id, direccion, autor, texto, respuesta_a) values (v.id, 'nota', 'agente', left(E'Respuesta del agente sin enviar:\n' || array_to_string(p_textos, E'\n'), 8000), m.id);
    return;
  end if;
  foreach t in array p_textos loop
    insert into com_mensajes(conversacion_id, direccion, canal, identidad_id, autor, texto, estado, respuesta_a) values (v.id, 'saliente', m.canal, m.identidad_id, 'agente', t, 'pendiente', m.id);
  end loop;
  update com_conversaciones set ultimo_en = clock_timestamp(), atencion = case when p_a_persona then 'revision' else atencion end, pendiente = p_a_persona where id = v.id;
end $$;

-- 8. Consumo por canal -----------------------------------------------------------------------------------------------------------------------
create or replace function public.ia_detalle(p_workspace uuid, p_desde date, p_hasta date, p_economia boolean default false) returns setof jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, case when p_economia then 'operar' else 'ver' end);
  return query select jsonb_build_object('id', o.id, 'fecha', o.created_at, 'dia', (o.created_at at time zone 'Europe/Madrid')::date, 'usuario_id', o.usuario_id, 'persona', coalesce(nullif(btrim(u.display_name), ''), u.email), 'funcion', o.funcion, 'gestion', o.gestion, 'tipo', o.tipo,
      'proveedor', o.proveedor, 'modelo', o.modelo, 'entrada', o.tokens_entrada, 'salida', o.tokens_salida, 'gratuito', o.gratuito, 'estado', o.estado, 'coste_estado', o.coste_estado, 'importe', o.importe,
      'estimado', case when o.gestion = 'propia' then o.computo end, 'incluido', case when o.gestion = 'propia' or p_economia then o.consumo_incluido end, 'duracion_ms', o.duracion_ms, 'intento', o.intento, 'peticion', o.peticion, 'canal', o.canal, 'conversacion_id', o.conversacion_id)
    || case when p_economia then jsonb_build_object('coste', o.coste, 'moneda', o.moneda, 'cambio', o.cambio, 'cambio_fecha', o.cambio_fecha, 'coste_euros', o.coste_euros, 'multiplicador', o.multiplicador, 'coste_fuente', o.coste_fuente, 'id_externo', o.id_externo) else '{}' end
  from ia_operaciones o left join users u on u.id = o.usuario_id
  where o.workspace_id = p_workspace and o.created_at >= p_desde::timestamp at time zone 'Europe/Madrid' and o.created_at < (p_hasta + 1)::timestamp at time zone 'Europe/Madrid' order by o.created_at desc, o.id;
end $$;
create or replace function public.ia_consumo(p_workspace uuid, p_desde date, p_hasta date) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare d text; r jsonb := '{}'; x jsonb; expr text;
begin
  perform ia_exigir(p_workspace, 'ver');
  for d, expr in values ('total', 'null::text'), ('dia', '(created_at at time zone ''Europe/Madrid'')::date::text'), ('mes', 'ia_mes(created_at)::text'), ('modelo', 'tipo || '' · '' || modelo'),
    ('persona', '(select coalesce(nullif(btrim(u.display_name), ''''), u.email) from users u where u.id = usuario_id)'), ('funcion', 'funcion'), ('canal', 'canal') loop
    execute format('select coalesce(jsonb_agg(to_jsonb(s) order by %s), ''[]'') from (select %s clave, count(*) operaciones, count(*) filter (where gratuito) gratuitas, count(*) filter (where estado = ''fallida'') fallidas,
        coalesce(sum(tokens_entrada), 0) entrada, coalesce(sum(tokens_salida), 0) salida, coalesce(sum(importe), 0) importe, coalesce(sum(computo) filter (where gestion = ''propia''), 0) estimado,
        count(*) filter (where coste_estado = ''pendiente'') pendientes
      from ia_operaciones where workspace_id = $1 and created_at >= $2::timestamp at time zone ''Europe/Madrid'' and created_at < ($3 + 1)::timestamp at time zone ''Europe/Madrid'' group by 1) s',
      case when d in ('dia', 'mes') then 's.clave' else 's.importe desc, s.operaciones desc, s.clave' end, expr) into x using p_workspace, p_desde, p_hasta;
    r := r || jsonb_build_object(d, x);
  end loop;
  return r;
end $$;

-- 9. Telegram pasa al núcleo común. No había ningún bot conectado ni chat vinculado: la clave ya no va en el .env y se escribe en Ajustes.
do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname like 'telegram\_%' loop execute format('drop function %s', f); end loop;
end $$;
drop table public.telegram_vinculos, public.telegram_ajustes, public.telegram_bot;

do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and (proname like 'com\_%' or proname in ('ia_operacion_canal', 'ia_funciones_base', 'plantillas_ia', 'seed_default_workspace_role_templates')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
    if f::text ~ '^(com_(bandeja|pendientes|hilo|conversacion|leer|atender|escribir|reenviar|vincular|guardar_contacto|historial|plantillas|guardar_plantilla|canales_panel|guardar_canal|mis_canales|codigo|desvincular_mio|revocar|exigir_canales|ve_fichero)|plantillas_ia|seed_default_workspace_role_templates)\(' then
      execute format('grant execute on function %s to authenticated', f);
    end if;
  end loop;
end $$;
