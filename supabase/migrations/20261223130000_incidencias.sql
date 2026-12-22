-- MR-018, MR-023 y MR-025. Activos de red, tickets del operador e incidencias con copia del SLA aplicado.

-- Infraestructura de red. La tabla assets heredada es el material y los equipos de la empresa: son cosas distintas.
create table public.activos_red (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  codigo text not null check (btrim(codigo) <> ''),
  nombre text not null check (btrim(nombre) <> ''),
  clase text not null check (clase in ('nodo', 'tramo', 'elemento')),
  tipo_id uuid not null,
  zona_id uuid,
  superior_id uuid,  -- nodo o tramo donde está un elemento
  origen_id uuid,    -- extremos de un tramo
  destino_id uuid,
  estado text not null default 'en_servicio' check (estado in ('previsto', 'en_servicio', 'fuera_de_servicio', 'retirado')),
  ubicacion text,
  latitud numeric(9, 6) check (latitud between -90 and 90),
  longitud numeric(9, 6) check (longitud between -180 and 180),
  notas text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  check ((latitud is null) = (longitud is null)),
  check (clase = 'elemento' or superior_id is null),
  check (clase = 'tramo' or (origen_id is null and destino_id is null)),
  check (origen_id <> destino_id),
  foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id),
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id),
  foreign key (workspace_id, superior_id) references public.activos_red(workspace_id, id),
  foreign key (workspace_id, origen_id) references public.activos_red(workspace_id, id),
  foreign key (workspace_id, destino_id) references public.activos_red(workspace_id, id)
);
create unique index activos_red_codigo on public.activos_red (workspace_id, upper(btrim(codigo)));
create index activos_red_zona on public.activos_red (zona_id);

create function public.activo_red_valido() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if exists (select 1 from activos_red where id = new.superior_id and clase = 'elemento') then
    raise exception 'Un elemento se sitúa en un nodo o en un tramo' using errcode = '23514';
  elsif exists (select 1 from activos_red where id in (new.origen_id, new.destino_id) and clase <> 'nodo') then
    raise exception 'Los extremos de un tramo son nodos' using errcode = '23514';
  elsif tg_op = 'UPDATE' and new.clase <> old.clase then
    raise exception 'La clase de un activo no se cambia' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger valido before insert or update on public.activos_red for each row execute function public.activo_red_valido();

-- Tickets del operador: el original no se toca; cada reenvío distinto se guarda como otra versión. ------------------
create table public.tickets (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  origen text not null check (btrim(origen) <> ''),
  id_externo text check (btrim(id_externo) <> ''),
  asunto text not null,
  estado text not null default 'por_revisar' check (estado in ('por_revisar', 'revisado', 'descartado')),
  motivo text, -- por qué hay que revisarlo o por qué se descartó
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id)
);
create unique index tickets_id_externo on public.tickets (workspace_id, lower(btrim(origen)), upper(btrim(id_externo)));
create table public.ticket_versiones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  ticket_id uuid not null,
  numero int not null,
  asunto text not null,
  contenido text not null,
  huella text not null generated always as (md5(asunto || chr(10) || contenido)) stored,
  recibida_en timestamptz not null default now(),
  registrada_por uuid default auth.uid() references public.users(id),
  unique (ticket_id, numero),
  unique (ticket_id, huella),
  foreign key (workspace_id, ticket_id) references public.tickets(workspace_id, id)
);

-- Incidencias ------------------------------------------------------------------------------------------------------
create table public.incidencias (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  numero int not null,
  ticket_id uuid,
  project_id uuid references public.projects(id) on delete set null,
  titulo text not null check (btrim(titulo) <> ''),
  descripcion text,
  zona_id uuid,
  tipo_id uuid,
  prioridad text not null default 'normal' check (prioridad in ('low', 'normal', 'high', 'urgent')),
  afectacion text,
  realidad_observada text, -- lo que se encuentra, si no coincide con lo avisado
  responsable_id uuid references public.users(id),
  estado text not null default 'abierta' check (estado in ('abierta', 'en_curso', 'en_pausa', 'restablecida', 'cerrada', 'anulada')),
  inicio_en timestamptz not null default now(), -- desde aquí corre el SLA
  sla_estado text check (sla_estado in ('ok', 'sin_regla', 'sin_version', 'conflicto')),
  sla_asignacion_id uuid,
  sla_version_id uuid,
  creada_por uuid default auth.uid() references public.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  unique (workspace_id, numero),
  foreign key (workspace_id, ticket_id) references public.tickets(workspace_id, id),
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id),
  foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id),
  foreign key (workspace_id, sla_version_id) references public.sla_versiones(workspace_id, id)
);
create unique index incidencias_ticket on public.incidencias (ticket_id) where estado <> 'anulada';
create index incidencias_estado on public.incidencias (workspace_id, estado);

create table public.incidencia_activos (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  incidencia_id uuid not null,
  activo_id uuid not null,
  primary key (incidencia_id, activo_id),
  foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id),
  foreign key (workspace_id, activo_id) references public.activos_red(workspace_id, id)
);
create table public.incidencia_plazos (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  incidencia_id uuid not null,
  objetivo text not null check (objetivo in ('respuesta', 'en_sitio', 'restablecimiento', 'definitivo')),
  minutos int,          -- vacío: se anota cuándo se hizo, pero no había plazo
  vence_en timestamptz, -- vacío: sin plazo o en pausa
  cumplido_en timestamptz,
  primary key (incidencia_id, objetivo),
  foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id)
);
create index incidencia_plazos_vence on public.incidencia_plazos (workspace_id, vence_en) where cumplido_en is null;
create table public.incidencia_pausas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  incidencia_id uuid not null,
  desde timestamptz not null default now(),
  hasta timestamptz check (hasta >= desde),
  motivo text not null check (btrim(motivo) <> ''),
  foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id)
);
create unique index incidencia_pausa_abierta on public.incidencia_pausas (incidencia_id) where hasta is null;
create table public.incidencia_eventos (
  id bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  incidencia_id uuid not null,
  momento timestamptz not null default clock_timestamp(),
  autor_id uuid default auth.uid() references public.users(id),
  suceso text not null,
  detalle jsonb not null default '{}',
  foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id)
);
create index incidencia_eventos_incidencia on public.incidencia_eventos (incidencia_id, momento);

-- Una incidencia puede tener varias órdenes de trabajo, y una orden puede no tener incidencia.
alter table public.work_orders add column incidencia_id uuid,
  add foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id);
create index work_orders_incidencia on public.work_orders (incidencia_id) where incidencia_id is not null;

-- Quién puede qué. El técnico ve las incidencias donde tiene una orden asignada; la oficina y coordinación, todas. ------
create function public.gestiona_incidencias(p_workspace uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select has_workspace_module_permission(p_workspace, 'work_orders', 'write')
     and not solo_trabajo_asignado(p_workspace) and not is_external_portal_user(p_workspace) $$;
create function public.ve_incidencia(p_workspace uuid, p_incidencia uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select has_workspace_module_permission(p_workspace, 'work_orders', 'read') and not is_external_portal_user(p_workspace)
     and (not solo_trabajo_asignado(p_workspace)
          or exists (select 1 from work_orders where incidencia_id = p_incidencia and assigned_to = auth.uid())) $$;

-- Vincular una orden da acceso a la incidencia: solo lo hace quien gestiona incidencias.
create function public.orden_incidencia_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'UPDATE' and new.incidencia_id is not distinct from old.incidencia_id then return new; end if;
  if tg_op = 'INSERT' and new.incidencia_id is null then return new; end if;
  if auth.uid() is not null and not gestiona_incidencias(new.workspace_id) then
    raise exception 'Solo quien gestiona incidencias puede vincular órdenes' using errcode = '42501';
  elsif exists (select 1 from incidencias where id = new.incidencia_id and estado in ('cerrada', 'anulada')) then
    raise exception 'La incidencia ya está terminada' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger incidencia_valida before insert or update of incidencia_id on public.work_orders for each row execute function public.orden_incidencia_valida();

create function public.incidencia_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.inicio_en > now() + interval '5 minutes' then
    raise exception 'El inicio no puede estar en el futuro' using errcode = '23514';
  elsif new.project_id is not null and not exists (select 1 from projects where id = new.project_id and workspace_id = new.workspace_id) then
    raise exception 'El proyecto no es de esta empresa' using errcode = '23514';
  elsif new.responsable_id is not null and not exists (select 1 from workspace_members where user_id = new.responsable_id and workspace_id = new.workspace_id) then
    raise exception 'La persona responsable no es de esta empresa' using errcode = '23514';
  end if;
  if tg_op = 'INSERT' then
    perform pg_advisory_xact_lock(hashtextextended('incidencias' || new.workspace_id, 0));
    select coalesce(max(numero), 0) + 1 into new.numero from incidencias where workspace_id = new.workspace_id;
    new.estado := 'abierta'; new.sla_estado := null; new.sla_asignacion_id := null; new.sla_version_id := null; new.creada_por := auth.uid();
  end if;
  return new;
end $$;
create trigger valida before insert or update on public.incidencias for each row execute function public.incidencia_valida();
create trigger actualizado before update on public.incidencias for each row execute function public.update_updated_at_column();
create trigger actualizado before update on public.tickets for each row execute function public.update_updated_at_column();
create trigger actualizado before update on public.activos_red for each row execute function public.update_updated_at_column();
create trigger auditoria after insert or update or delete on public.activos_red for each row execute function public.auditar_configuracion();
create trigger auditoria after insert or update or delete on public.tickets for each row execute function public.auditar_configuracion();

-- El SLA se resuelve una vez con la hora de inicio y se guarda. Cambiar después una política o la incidencia no lo toca.
create function public.incidencia_fijar_sla(p_incidencia uuid) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare i incidencias; r record;
begin
  select * into strict i from incidencias where id = p_incidencia for update;
  if i.sla_estado = 'ok' then raise exception 'La incidencia ya tiene su plazo aplicado' using errcode = '23514'; end if;
  select * into r from sla_resolver(i.workspace_id, i.zona_id, i.tipo_id, i.prioridad, i.inicio_en);
  update incidencias set sla_estado = r.estado, sla_asignacion_id = case when r.estado = 'ok' then r.asignacion_id end, sla_version_id = r.version_id where id = i.id;
  if r.estado = 'ok' then
    insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, minutos)
    select i.workspace_id, i.id, o.objetivo, o.minutos from sla_objetivos o where o.version_id = r.version_id
    on conflict (incidencia_id, objetivo) do update set minutos = excluded.minutos;
    perform incidencia_recalcular(i.id);
  end if;
  return r.estado;
end $$;
create function public.incidencia_recalcular(p_incidencia uuid) returns void
language sql security definer set search_path = public, pg_temp as $$
  update incidencia_plazos p set vence_en = sla_vencimiento(v.calendario_id, i.inicio_en, p.minutos,
    coalesce((select range_agg(tstzrange(x.desde, x.hasta)) from incidencia_pausas x where x.incidencia_id = i.id), '{}'))
  from incidencias i join sla_versiones v on v.id = i.sla_version_id
  where i.id = p_incidencia and p.incidencia_id = i.id and p.minutos is not null $$;

create function public.incidencia_registrar_cambio() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare cambios jsonb;
begin
  if tg_op = 'INSERT' then
    insert into incidencia_eventos(workspace_id, incidencia_id, suceso) values (new.workspace_id, new.id, 'creada');
    update tickets set estado = 'revisado', motivo = null where id = new.ticket_id;
    perform incidencia_fijar_sla(new.id);
  else
    select jsonb_object_agg(n.key, jsonb_build_object('antes', a.value, 'despues', n.value)) into cambios
    from jsonb_each(to_jsonb(new)) n join jsonb_each(to_jsonb(old)) a using (key)
    where n.value is distinct from a.value and n.key not in ('updated_at', 'estado');
    if cambios is not null then
      insert into incidencia_eventos(workspace_id, incidencia_id, suceso, detalle) values (new.workspace_id, new.id, 'modificada', cambios);
    end if;
  end if;
  return null;
end $$;
create trigger registro after insert or update on public.incidencias for each row execute function public.incidencia_registrar_cambio();

-- Operaciones -------------------------------------------------------------------------------------------------------
create function public.incidencia_para_gestionar(p_incidencia uuid) returns public.incidencias
language plpgsql security definer set search_path = public, pg_temp as $$
declare i incidencias;
begin
  select * into i from incidencias where id = p_incidencia for update;
  if not found or not gestiona_incidencias(i.workspace_id) then raise exception 'Incidencia no disponible' using errcode = '42501'; end if;
  return i;
end $$;

create function public.incidencia_aplicar_sla(p_incidencia uuid) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform incidencia_para_gestionar(p_incidencia);
  return incidencia_fijar_sla(p_incidencia);
end $$;

create function public.incidencia_cumplir(p_incidencia uuid, p_objetivo text, p_momento timestamptz default now()) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare i incidencias := incidencia_para_gestionar(p_incidencia);
begin
  if i.estado in ('cerrada', 'anulada') then raise exception 'La incidencia ya está terminada' using errcode = '23514'; end if;
  if p_momento is null or p_momento < i.inicio_en or p_momento > now() then
    raise exception 'La hora tiene que estar entre el inicio de la incidencia y ahora' using errcode = '23514';
  end if;
  insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, cumplido_en) values (i.workspace_id, i.id, p_objetivo, p_momento)
  on conflict (incidencia_id, objetivo) do update set cumplido_en = excluded.cumplido_en where incidencia_plazos.cumplido_en is null;
  if not found then raise exception 'Ese objetivo ya está anotado' using errcode = '23514'; end if;
  insert into incidencia_eventos(workspace_id, incidencia_id, suceso, detalle)
  values (i.workspace_id, i.id, 'objetivo', jsonb_build_object('objetivo', p_objetivo, 'momento', p_momento));
end $$;

create function public.incidencia_cambiar_estado(p_incidencia uuid, p_estado text, p_motivo text default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare i incidencias := incidencia_para_gestionar(p_incidencia); motivo text := nullif(btrim(p_motivo), '');
begin
  if not (p_estado = any (case i.estado
      when 'abierta' then array['en_curso', 'en_pausa', 'restablecida', 'anulada']
      when 'en_curso' then array['en_pausa', 'restablecida', 'anulada']
      when 'en_pausa' then array['en_curso', 'restablecida', 'anulada']
      when 'restablecida' then array['en_curso', 'cerrada']
      when 'cerrada' then array['en_curso']
      else '{}'::text[] end)) then
    raise exception 'Una incidencia en este estado no admite ese cambio' using errcode = '23514';
  end if;
  if motivo is null and (p_estado in ('en_pausa', 'anulada') or i.estado in ('restablecida', 'cerrada') and p_estado = 'en_curso') then
    raise exception 'Indica el motivo' using errcode = '23514';
  end if;
  if p_estado in ('cerrada', 'anulada') and exists (select 1 from work_orders where incidencia_id = i.id and status not in ('completed', 'cancelled')) then
    raise exception 'Quedan órdenes de trabajo sin terminar' using errcode = '23514';
  end if;
  update incidencia_pausas set hasta = now() where incidencia_id = i.id and hasta is null;
  if p_estado = 'en_pausa' then
    insert into incidencia_pausas(workspace_id, incidencia_id, motivo) values (i.workspace_id, i.id, motivo);
  end if;
  if p_estado = 'restablecida' then
    insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, cumplido_en) values (i.workspace_id, i.id, 'restablecimiento', now())
    on conflict (incidencia_id, objetivo) do update set cumplido_en = coalesce(incidencia_plazos.cumplido_en, now());
  elsif i.estado in ('restablecida', 'cerrada') and p_estado = 'en_curso' then
    -- Reabrir no reinicia el reloj: vuelve a contar el plazo original.
    update incidencia_plazos set cumplido_en = null where incidencia_id = i.id and objetivo in ('restablecimiento', 'definitivo');
  end if;
  perform incidencia_recalcular(i.id);
  update incidencias set estado = p_estado where id = i.id;
  insert into incidencia_eventos(workspace_id, incidencia_id, suceso, detalle)
  values (i.workspace_id, i.id, 'estado', jsonb_strip_nulls(jsonb_build_object('antes', i.estado, 'despues', p_estado, 'motivo', motivo)));
end $$;

-- Registra un ticket recibido. Devuelve nuevo, repetido (mismo contenido) o reenvio (contenido distinto).
create function public.ticket_registrar(p_workspace uuid, p_origen text, p_id_externo text, p_asunto text, p_contenido text)
returns table (ticket_id uuid, resultado text) language plpgsql security definer set search_path = public, pg_temp as $$
declare t uuid; ext text := nullif(btrim(p_id_externo), ''); h text := md5(p_asunto || chr(10) || p_contenido);
begin
  if not coalesce(gestiona_incidencias(p_workspace), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended('tickets' || p_workspace || lower(btrim(p_origen)), 0));
  if ext is null then -- sin identificador solo se reconoce una copia exacta
    select x.id into t from tickets x join ticket_versiones v on v.ticket_id = x.id
    where x.workspace_id = p_workspace and x.id_externo is null and lower(btrim(x.origen)) = lower(btrim(p_origen)) and v.huella = h limit 1;
  else
    select x.id into t from tickets x where x.workspace_id = p_workspace and lower(btrim(x.origen)) = lower(btrim(p_origen)) and upper(btrim(x.id_externo)) = upper(ext);
  end if;
  if t is null then
    insert into tickets(workspace_id, origen, id_externo, asunto, motivo)
    values (p_workspace, btrim(p_origen), ext, p_asunto, case when ext is null then 'Falta el identificador del operador' end) returning id into t;
    insert into ticket_versiones(workspace_id, ticket_id, numero, asunto, contenido) values (p_workspace, t, 1, p_asunto, p_contenido);
    return query select t, 'nuevo'; return;
  end if;
  insert into ticket_versiones(workspace_id, ticket_id, numero, asunto, contenido)
  select p_workspace, t, max(v.numero) + 1, p_asunto, p_contenido from ticket_versiones v where v.ticket_id = t
  on conflict on constraint ticket_versiones_ticket_id_huella_key do nothing;
  if not found then return query select t, 'repetido'; return; end if;
  update tickets set estado = 'por_revisar', motivo = 'El operador ha enviado una versión distinta' where id = t;
  return query select t, 'reenvio';
end $$;

-- Permisos ----------------------------------------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['activos_red', 'tickets', 'ticket_versiones', 'incidencias', 'incidencia_activos', 'incidencia_plazos', 'incidencia_pausas', 'incidencia_eventos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  foreach t in array array['incidencia_activos', 'incidencia_plazos', 'incidencia_pausas', 'incidencia_eventos'] loop
    execute format('create policy lectura on public.%I for select to authenticated using (public.ve_incidencia(workspace_id, incidencia_id))', t);
  end loop;
end $$;
create policy lectura on public.incidencias for select to authenticated using (public.ve_incidencia(workspace_id, id));
grant insert (workspace_id, ticket_id, project_id, titulo, descripcion, zona_id, tipo_id, prioridad, afectacion, realidad_observada, responsable_id, inicio_en) on public.incidencias to authenticated;
grant update (project_id, titulo, descripcion, zona_id, tipo_id, prioridad, afectacion, realidad_observada, responsable_id) on public.incidencias to authenticated;
create policy alta on public.incidencias for insert to authenticated with check (public.gestiona_incidencias(workspace_id));
create policy cambio on public.incidencias for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id));
grant insert, delete on public.incidencia_activos to authenticated;
create policy alta on public.incidencia_activos for insert to authenticated with check (public.gestiona_incidencias(workspace_id));
create policy baja on public.incidencia_activos for delete to authenticated using (public.gestiona_incidencias(workspace_id));
-- Los tickets se registran con ticket_registrar; aquí solo se completan o se descartan.
create policy lectura on public.tickets for select to authenticated using (public.has_workspace_module_permission(workspace_id, 'work_orders', 'read') and not public.solo_trabajo_asignado(workspace_id) and not public.is_external_portal_user(workspace_id));
create policy lectura on public.ticket_versiones for select to authenticated using (exists (select 1 from public.tickets t where t.id = ticket_id));
grant update (id_externo, estado, motivo) on public.tickets to authenticated;
create policy cambio on public.tickets for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id));
grant insert, update, delete on public.activos_red to authenticated;
create policy lectura on public.activos_red for select to authenticated using (public.has_workspace_module_permission(workspace_id, 'projects', 'read') and not public.is_external_portal_user(workspace_id));
create policy alta on public.activos_red for insert to authenticated with check (public.gestiona_incidencias(workspace_id));
create policy cambio on public.activos_red for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id));
create policy baja on public.activos_red for delete to authenticated using (public.gestiona_incidencias(workspace_id));

do $$
declare f regprocedure;
begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace
    and proname in ('gestiona_incidencias', 've_incidencia', 'incidencia_valida', 'orden_incidencia_valida', 'activo_red_valido', 'incidencia_fijar_sla', 'incidencia_recalcular', 'incidencia_registrar_cambio',
                    'incidencia_para_gestionar', 'incidencia_aplicar_sla', 'incidencia_cumplir', 'incidencia_cambiar_estado', 'ticket_registrar') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.gestiona_incidencias(uuid), public.ve_incidencia(uuid, uuid), public.incidencia_aplicar_sla(uuid), public.incidencia_cumplir(uuid, text, timestamptz),
  public.incidencia_cambiar_estado(uuid, text, text), public.ticket_registrar(uuid, text, text, text, text) to authenticated;
