-- MR-019, MR-020 y MR-021. Calendarios, políticas de SLA versionadas, asignación por ámbito y cálculo de vencimientos.
-- Diseño en docs/adr/0002-territorial-sla.md. No se siembra ningún plazo: los fija Fibraport.

create table public.calendarios (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> ''),
  zona_horaria text not null default 'Europe/Madrid',
  continuo boolean not null default false, -- 24 horas, todos los días, festivos incluidos
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id)
);
create unique index calendarios_nombre on public.calendarios (workspace_id, lower(btrim(nombre)));

create table public.calendario_tramos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  calendario_id uuid not null,
  dia smallint not null check (dia between 1 and 7), -- 1 = lunes
  desde time not null,
  hasta time not null, -- 24:00 cierra el día
  check (hasta > desde),
  foreign key (workspace_id, calendario_id) references public.calendarios(workspace_id, id) on delete cascade,
  constraint calendario_tramos_sin_solape exclude using gist (calendario_id with =, dia with =,
    int4range((extract(epoch from desde))::int, (extract(epoch from hasta))::int) with &&)
);
create table public.calendario_festivos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  calendario_id uuid not null,
  fecha date not null,
  nombre text,
  unique (calendario_id, fecha),
  foreign key (workspace_id, calendario_id) references public.calendarios(workspace_id, id) on delete cascade
);

create table public.sla_politicas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> ''),
  descripcion text,
  activa boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id)
);
create unique index sla_politicas_nombre on public.sla_politicas (workspace_id, lower(btrim(nombre)));

create table public.sla_versiones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  politica_id uuid not null,
  numero int not null check (numero > 0),
  calendario_id uuid not null,
  vigente_desde timestamptz,
  publicada_en timestamptz, -- sin fecha es un borrador; publicada no se cambia
  created_at timestamptz not null default now(),
  unique (politica_id, numero),
  unique (workspace_id, id),
  foreign key (workspace_id, politica_id) references public.sla_politicas(workspace_id, id),
  foreign key (workspace_id, calendario_id) references public.calendarios(workspace_id, id),
  check (publicada_en is null or vigente_desde is not null)
);
create table public.sla_objetivos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  version_id uuid not null,
  objetivo text not null check (objetivo in ('respuesta', 'en_sitio', 'restablecimiento', 'definitivo')),
  minutos int not null check (minutos > 0),
  unique (version_id, objetivo),
  foreign key (workspace_id, version_id) references public.sla_versiones(workspace_id, id)
);

-- Un criterio vacío significa «cualquiera». La regla sin criterios es la general, y solo existe si alguien la crea.
create table public.sla_asignaciones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  politica_id uuid not null,
  zona_id uuid,
  tipo_id uuid,
  prioridad text,
  vigente_desde date not null default current_date,
  vigente_hasta date check (vigente_hasta >= vigente_desde),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (workspace_id, politica_id) references public.sla_politicas(workspace_id, id),
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id),
  foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id),
  constraint sla_asignaciones_sin_solape exclude using gist (workspace_id with =,
    (coalesce(zona_id, '00000000-0000-0000-0000-000000000000'::uuid)) with =,
    (coalesce(tipo_id, '00000000-0000-0000-0000-000000000000'::uuid)) with =,
    (coalesce(prioridad, '')) with =, daterange(vigente_desde, vigente_hasta, '[]') with &&)
);

-- Lo publicado no cambia: ni la versión, ni sus objetivos, ni el calendario con el que se calcula. ----------------
create function public.sla_inmutable() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare f jsonb := to_jsonb(coalesce(old, new)); fijo boolean;
begin
  -- Al borrar la empresa entera se borra todo.
  if tg_op = 'DELETE' and not exists (select 1 from workspaces where id = (f->>'workspace_id')::uuid) then return old; end if;
  if tg_table_name = 'sla_versiones' then
    if tg_op = 'INSERT' then
      if new.publicada_en is not null then raise exception 'Una versión nueva empieza como borrador' using errcode = '23514'; end if;
      return new;
    end if;
    if tg_op = 'UPDATE' and old.publicada_en is null and new.publicada_en is not null then
      if not exists (select 1 from sla_objetivos where version_id = new.id) then
        raise exception 'No se puede publicar una versión sin objetivos' using errcode = '23514';
      end if;
      if not exists (select 1 from calendarios c where c.id = new.calendario_id
                     and (c.continuo or exists (select 1 from calendario_tramos t where t.calendario_id = c.id))) then
        raise exception 'El calendario no tiene horario' using errcode = '23514';
      end if;
      new.publicada_en := now();
    end if;
    fijo := old.publicada_en is not null;
  elsif tg_table_name = 'sla_objetivos' then
    fijo := exists (select 1 from sla_versiones where publicada_en is not null
                    and id in ((f->>'version_id')::uuid, case when tg_op = 'UPDATE' then new.version_id end));
  elsif tg_table_name = 'calendarios' then
    fijo := (tg_op = 'DELETE' or new.continuo <> old.continuo or new.zona_horaria <> old.zona_horaria)
            and exists (select 1 from sla_versiones where publicada_en is not null and calendario_id = old.id);
  else
    -- Los festivos de cada año se van añadiendo; el horario semanal no se toca.
    fijo := not (tg_table_name = 'calendario_festivos' and tg_op = 'INSERT')
            and exists (select 1 from sla_versiones where publicada_en is not null
                        and calendario_id in ((f->>'calendario_id')::uuid, case when tg_op = 'UPDATE' then new.calendario_id end));
  end if;
  if fijo then
    raise exception 'Ya se está aplicando y no se puede cambiar. Crea una versión nueva.' using errcode = '23514';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function public.sla_inmutable() from public, anon, authenticated;
create trigger inmutable before insert or update or delete on public.sla_versiones for each row execute function public.sla_inmutable();
create trigger inmutable before insert or update or delete on public.sla_objetivos for each row execute function public.sla_inmutable();
create trigger inmutable before insert or update or delete on public.calendario_tramos for each row execute function public.sla_inmutable();
create trigger inmutable before insert or update or delete on public.calendario_festivos for each row execute function public.sla_inmutable();
create trigger inmutable before update or delete on public.calendarios for each row execute function public.sla_inmutable();

create function public.calendario_valido() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  perform now() at time zone new.zona_horaria;
  return new;
exception when invalid_parameter_value then
  raise exception 'Zona horaria desconocida: %', new.zona_horaria using errcode = '23514';
end $$;
create trigger valido before insert or update on public.calendarios for each row execute function public.calendario_valido();

-- Qué política corresponde ---------------------------------------------------------------------------------------
-- Una regla gana si es igual o más concreta que todas las demás en zona, tipo y prioridad a la vez. Si ninguna lo es,
-- hay conflicto y se dice: el orden entre criterios es una decisión contractual, no técnica.
create function public.sla_resolver(p_workspace uuid, p_zona uuid, p_tipo uuid, p_prioridad text default null, p_momento timestamptz default now())
returns table (estado text, asignacion_id uuid, politica_id uuid, version_id uuid, candidatas uuid[])
language sql stable set search_path = public, pg_temp as $$
  with recursive superiores as (
    select z.id, z.superior_id, 0 as distancia from zonas z where z.id = p_zona and z.workspace_id = p_workspace
    union all select z.id, z.superior_id, s.distancia + 1 from zonas z join superiores s on z.id = s.superior_id
  ), ambito as ( -- por cada zona que contiene el lugar, las zonas a las que gana por ser más concreta
    select s.id, s.distancia, false as operativa from superiores s
    union select g.operativa_id, min(s.distancia), true from zona_agrupaciones g join superiores s on s.id = g.zona_id group by g.operativa_id
  ), validas as (
    select a.id, a.politica_id, m.distancia, m.operativa, a.zona_id is null as cualquier_zona,
           case when a.tipo_id is null then 2 when a.tipo_id = p_tipo then 0 else 1 end as t,
           case when a.prioridad is null then 1 else 0 end as p
    from sla_asignaciones a
    join sla_politicas o on o.id = a.politica_id and o.activa
    left join ambito m on m.id = a.zona_id
    where a.workspace_id = p_workspace
      and daterange(a.vigente_desde, a.vigente_hasta, '[]') @> (p_momento at time zone (select timezone from workspaces where id = p_workspace))::date
      and (a.zona_id is null or m.id is not null)
      and (a.tipo_id is null or a.tipo_id = p_tipo or a.tipo_id = (select superior_id from tipos_infraestructura where id = p_tipo))
      and (a.prioridad is null or a.prioridad = p_prioridad)
  ), ganadoras as (
    select v.* from validas v where not exists (
      select 1 from validas r where r.id <> v.id and not (
        v.t <= r.t and v.p <= r.p
        and (r.cualquier_zona or (not v.cualquier_zona and (
              (v.operativa = r.operativa and v.distancia < r.distancia) -- más cerca en la misma jerarquía
              or (v.distancia = 0 and not v.operativa)                 -- la zona exacta gana a cualquier otra
              or (v.operativa = r.operativa and v.distancia = r.distancia and not v.operativa))))))
  ), elegida as (
    select g.id, g.politica_id, (select x.id from sla_versiones x where x.politica_id = g.politica_id and x.publicada_en is not null
      and x.vigente_desde <= p_momento order by x.vigente_desde desc, x.numero desc limit 1) as version_id
    from ganadoras g where (select count(*) from ganadoras) = 1
  )
  select case when not exists (select 1 from validas) then 'sin_regla'
              when e.id is null then 'conflicto'
              when e.version_id is null then 'sin_version'
              else 'ok' end,
         e.id, e.politica_id, e.version_id, (select coalesce(array_agg(id), '{}') from validas)
  from (select 1) u left join elegida e on true
$$;

-- Cuándo vence ----------------------------------------------------------------------------------------------------
-- Suma minutos hábiles desde el inicio y descuenta las pausas. Con una pausa abierta no hay vencimiento: devuelve nulo.
create function public.sla_vencimiento(p_calendario uuid, p_inicio timestamptz, p_minutos int, p_pausas tstzmultirange default '{}')
returns timestamptz language plpgsql stable set search_path = public, pg_temp as $$
declare
  c calendarios; falta numeric := p_minutos * 60; -- segundos: sumar días de calendario falla en los cambios de hora
  tramo numeric; d date; r tstzrange; abierto tstzmultirange;
begin
  select * into c from calendarios where id = p_calendario;
  if not found or p_inicio is null or p_minutos is null then return null; end if;
  if c.continuo then
    for r in select unnest(tstzmultirange(tstzrange(p_inicio, null)) - p_pausas) loop
      tramo := extract(epoch from upper(r)) - extract(epoch from lower(r));
      if upper_inf(r) or falta <= tramo then return lower(r) + make_interval(secs => falta); end if;
      falta := falta - tramo;
    end loop;
    return null;
  end if;
  for i in 0..3660 loop
    d := (p_inicio at time zone c.zona_horaria)::date + i;
    if not exists (select 1 from calendario_festivos where calendario_id = c.id and fecha = d) then
      -- Se construye en hora local y se mide en tiempo real: los cambios de hora salen bien solos.
      select range_agg(tstzrange((d + desde) at time zone c.zona_horaria,
               case when hasta = '24:00' then (d + 1)::timestamp else d + hasta end at time zone c.zona_horaria))
        into abierto from calendario_tramos where calendario_id = c.id and dia = extract(isodow from d);
      for r in select unnest(abierto * tstzmultirange(tstzrange(p_inicio, null)) - p_pausas) loop
        tramo := extract(epoch from upper(r)) - extract(epoch from lower(r));
        if falta <= tramo then return lower(r) + make_interval(secs => falta); end if;
        falta := falta - tramo;
      end loop;
    end if;
  end loop;
  return null;
end $$;

-- Permisos: los mismos que las zonas. -------------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['calendarios', 'calendario_tramos', 'calendario_festivos', 'sla_politicas', 'sla_versiones', 'sla_objetivos', 'sla_asignaciones'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated, service_role', t);
    execute format('create policy lectura on public.%I for select to authenticated using (public.has_workspace_module_permission(workspace_id, ''projects'', ''read'') and not public.is_external_portal_user(workspace_id))', t);
    execute format('create policy alta on public.%I for insert to authenticated with check (public.has_workspace_module_permission(workspace_id, ''settings'', ''write''))', t);
    execute format('create policy cambio on public.%I for update to authenticated using (public.has_workspace_module_permission(workspace_id, ''settings'', ''write'')) with check (public.has_workspace_module_permission(workspace_id, ''settings'', ''write''))', t);
    execute format('create policy baja on public.%I for delete to authenticated using (public.has_workspace_module_permission(workspace_id, ''settings'', ''write''))', t);
    execute format('create trigger auditoria after insert or update or delete on public.%I for each row execute function public.auditar_configuracion()', t);
    if t in ('calendarios', 'sla_politicas', 'sla_asignaciones') then
      execute format('create trigger actualizado before update on public.%I for each row execute function public.update_updated_at_column()', t);
    end if;
  end loop;
end $$;
revoke all on function public.sla_resolver(uuid, uuid, uuid, text, timestamptz), public.sla_vencimiento(uuid, timestamptz, int, tstzmultirange) from public, anon;
grant execute on function public.sla_resolver(uuid, uuid, uuid, text, timestamptz), public.sla_vencimiento(uuid, timestamptz, int, tstzmultirange) to authenticated, service_role;

-- Guardar de una vez lo que ocupa varias filas. Se ejecutan con los permisos de quien llama. ------------------------
create function public.calendario_guardar(p_workspace uuid, p_id uuid, p_datos jsonb, p_tramos jsonb default null) returns uuid
language plpgsql set search_path = public, pg_temp as $$
declare v uuid := p_id;
begin
  if v is null then
    insert into calendarios(workspace_id, nombre, zona_horaria, continuo, activo)
    values (p_workspace, p_datos->>'nombre', p_datos->>'zona_horaria', (p_datos->>'continuo')::boolean, (p_datos->>'activo')::boolean)
    returning id into v;
  else
    update calendarios set nombre = p_datos->>'nombre', zona_horaria = p_datos->>'zona_horaria',
      continuo = (p_datos->>'continuo')::boolean, activo = (p_datos->>'activo')::boolean where id = v and workspace_id = p_workspace;
    if not found then raise exception 'Calendario no disponible' using errcode = '42501'; end if;
  end if;
  if p_tramos is not null then -- nulo: el horario se queda como está
    delete from calendario_tramos where calendario_id = v;
    insert into calendario_tramos(workspace_id, calendario_id, dia, desde, hasta)
    select p_workspace, v, t.dia, t.desde, t.hasta from jsonb_to_recordset(p_tramos) t(dia smallint, desde time, hasta time);
  end if;
  return v;
end $$;

create function public.sla_guardar_borrador(p_workspace uuid, p_politica uuid, p_version uuid, p_calendario uuid, p_desde timestamptz, p_objetivos jsonb)
returns uuid language plpgsql set search_path = public, pg_temp as $$
declare v uuid := p_version;
begin
  if v is null then
    insert into sla_versiones(workspace_id, politica_id, numero, calendario_id, vigente_desde)
    values (p_workspace, p_politica, (select coalesce(max(numero), 0) + 1 from sla_versiones where politica_id = p_politica), p_calendario, p_desde)
    returning id into v;
  else
    update sla_versiones set calendario_id = p_calendario, vigente_desde = p_desde where id = v and workspace_id = p_workspace;
    if not found then raise exception 'Versión no disponible' using errcode = '42501'; end if;
    delete from sla_objetivos where version_id = v;
  end if;
  insert into sla_objetivos(workspace_id, version_id, objetivo, minutos)
  select p_workspace, v, o.key, o.value::int from jsonb_each_text(p_objetivos) o;
  return v;
end $$;
revoke all on function public.calendario_guardar(uuid, uuid, jsonb, jsonb), public.sla_guardar_borrador(uuid, uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.calendario_guardar(uuid, uuid, jsonb, jsonb), public.sla_guardar_borrador(uuid, uuid, uuid, uuid, timestamptz, jsonb) to authenticated, service_role;
