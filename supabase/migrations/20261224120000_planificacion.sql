-- MR-040. Capacidad, zonas, habilidades y disponibilidad de las cuadrillas; planificación en bloque con conflictos a la vista.
alter table public.cuadrillas add column horas_dia numeric(4, 2) not null default 8 check (horas_dia > 0 and horas_dia <= 24),
  add column vehiculo text;
create table public.cuadrilla_zonas ( -- sin filas: trabaja en cualquier zona
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  cuadrilla_id uuid not null,
  zona_id uuid not null,
  unique (cuadrilla_id, zona_id),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id) on delete cascade,
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id)
);
create table public.cuadrilla_habilidades (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  cuadrilla_id uuid not null,
  skill_id uuid not null references public.skills(id) on delete cascade,
  unique (cuadrilla_id, skill_id),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id) on delete cascade
);
create table public.orden_habilidades (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  skill_id uuid not null references public.skills(id),
  unique (work_order_id, skill_id)
);
create table public.cuadrilla_disponibilidad (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  cuadrilla_id uuid not null,
  tipo text not null check (tipo in ('guardia', 'no_disponible')),
  desde timestamptz not null,
  hasta timestamptz not null,
  notas text,
  created_at timestamptz not null default now(),
  check (hasta > desde),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id) on delete cascade,
  constraint disponibilidad_sin_solape exclude using gist (cuadrilla_id with =, tipo with =, tstzrange(desde, hasta) with &&)
);
create function public.planificacion_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not exists (select 1 from skills where id = new.skill_id and workspace_id = new.workspace_id) then
    raise exception 'La habilidad no es de esta empresa' using errcode = '23514';
  elsif tg_table_name = 'orden_habilidades' and not exists (select 1 from work_orders where id = (to_jsonb(new)->>'work_order_id')::uuid and workspace_id = new.workspace_id) then
    raise exception 'La orden no es de esta empresa' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger valida before insert or update on public.cuadrilla_habilidades for each row execute function public.planificacion_valida();
create trigger valida before insert or update on public.orden_habilidades for each row execute function public.planificacion_valida();
create trigger auditoria after insert or update or delete on public.cuadrilla_zonas for each row execute function public.auditar_configuracion();
create trigger auditoria after insert or update or delete on public.cuadrilla_disponibilidad for each row execute function public.auditar_configuracion();

create function public.orden_conflictos(p_orden uuid) returns table (clase text, detalle text)
language sql stable set search_path = public, pg_temp as $$
  with recursive o as (select w.*, z.timezone as tz from work_orders w join workspaces z on z.id = w.workspace_id where w.id = p_orden and w.cuadrilla_id is not null and w.scheduled_start is not null and w.scheduled_end is not null),
  sup as (select z.id, z.superior_id from zonas z join o on z.id = o.zona_id union all select z.id, z.superior_id from zonas z join sup s on z.id = s.superior_id),
  ambito as (select id from sup union select g.operativa_id from zona_agrupaciones g join sup s on s.id = g.zona_id)
  select 'solape', x.number || ' · ' || x.title from o join work_orders x on x.cuadrilla_id = o.cuadrilla_id and x.id <> o.id and x.status in ('draft', 'issued', 'in_progress', 'on_hold')
    and tstzrange(x.scheduled_start, x.scheduled_end) && tstzrange(o.scheduled_start, o.scheduled_end)
  union all select 'no_disponible', coalesce(d.notas, 'Sin detalle') from o join cuadrilla_disponibilidad d on d.cuadrilla_id = o.cuadrilla_id and d.tipo = 'no_disponible' and tstzrange(d.desde, d.hasta) && tstzrange(o.scheduled_start, o.scheduled_end)
  union all select 'zona', z.nombre from o join zonas z on z.id = o.zona_id where exists (select 1 from cuadrilla_zonas c where c.cuadrilla_id = o.cuadrilla_id)
    and not exists (select 1 from cuadrilla_zonas c join ambito a on a.id = c.zona_id where c.cuadrilla_id = o.cuadrilla_id)
  union all select 'habilidad', s.name from o join orden_habilidades h on h.work_order_id = o.id join skills s on s.id = h.skill_id where not exists (select 1 from cuadrilla_habilidades c where c.cuadrilla_id = o.cuadrilla_id and c.skill_id = h.skill_id)
  union all select 'capacidad', replace(round(t.horas, 1)::text, '.', ',') || ' h previstas de ' || replace(trim_scale(c.horas_dia)::text, '.', ',') from o join cuadrillas c on c.id = o.cuadrilla_id
    cross join lateral (select sum(coalesce(x.estimated_hours, extract(epoch from x.scheduled_end - x.scheduled_start) / 3600)) as horas from work_orders x
      where x.cuadrilla_id = o.cuadrilla_id and x.status <> 'cancelled' and (x.scheduled_start at time zone o.tz)::date = (o.scheduled_start at time zone o.tz)::date) t
    where t.horas > c.horas_dia
$$;

-- Planifica una o varias órdenes. Sin aceptar conflictos, si hay alguno no cambia nada y los devuelve. Cada elemento lleva la versión
-- que se estaba viendo (visto): si otra persona cambió la orden entretanto, se rechaza. {"orden", "cuadrilla", "inicio", "fin", "visto"}
create function public.ordenes_planificar(p_cambios jsonb, p_aceptar boolean default false) returns table (orden uuid, clase text, detalle text)
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare x record; o work_orders; r record; salida jsonb := '[]'; ids uuid[] := '{}';
begin
  if jsonb_typeof(p_cambios) is distinct from 'array' or jsonb_array_length(p_cambios) not between 1 and 200 then raise exception 'Elige entre 1 y 200 órdenes' using errcode = '23514'; end if;
  -- En orden fijo: dos personas planificando a la vez se esperan y la segunda ve los solapes de la primera.
  perform pg_advisory_xact_lock(hashtextextended('cuadrilla' || c, 0)) from (select distinct k->>'cuadrilla' as c from jsonb_array_elements(p_cambios) k where k->>'cuadrilla' is not null order by 1) s;
  begin
    for x in select * from jsonb_to_recordset(p_cambios) as k(orden uuid, cuadrilla uuid, inicio timestamptz, fin timestamptz, visto timestamptz) order by k.orden loop
      select * into o from work_orders w where w.id = x.orden for update;
      if not found or not gestiona_incidencias(o.workspace_id) then raise exception 'Orden no disponible' using errcode = '42501';
      elsif o.status in ('completed', 'cancelled') then raise exception 'La orden % ya está terminada', o.number using errcode = '23514';
      elsif x.inicio is null or x.fin is null or x.fin <= x.inicio then raise exception 'El fin tiene que ser posterior al inicio' using errcode = '23514';
      elsif x.visto is distinct from o.updated_at then raise exception 'Otra persona ha cambiado la orden %. Actualiza y vuelve a intentarlo', o.number using errcode = '23514'; end if;
      update work_orders w set scheduled_start = x.inicio, scheduled_end = x.fin, cuadrilla_id = x.cuadrilla,
        assigned_to = case when x.cuadrilla is distinct from o.cuadrilla_id then null else o.assigned_to end,
        vendor_id = case when x.cuadrilla is distinct from o.cuadrilla_id then (select c.vendor_id from cuadrillas c where c.id = x.cuadrilla) else o.vendor_id end where w.id = o.id;
      ids := ids || o.id;
    end loop;
    for r in select i as id, c.clase, c.detalle from unnest(ids) i cross join lateral orden_conflictos(i) c loop
      salida := salida || jsonb_build_object('orden', r.id, 'clase', r.clase, 'detalle', r.detalle);
    end loop;
    if not p_aceptar and salida <> '[]' then raise exception using errcode = 'MR002', message = 'conflictos'; end if;
  exception when sqlstate 'MR002' then null; -- se deshacen los cambios de este bloque; la lista de conflictos se conserva
  end;
  return query select k.orden, k.clase, k.detalle from jsonb_to_recordset(salida) as k(orden uuid, clase text, detalle text);
end $$;

do $$
declare t text;
begin
  foreach t in array array['cuadrilla_zonas', 'cuadrilla_habilidades', 'orden_habilidades', 'cuadrilla_disponibilidad'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('create policy lectura on public.%I for select to authenticated using (public.has_workspace_module_permission(workspace_id, ''work_orders'', ''read'') and not public.is_external_portal_user(workspace_id))', t);
    execute format('create policy alta on public.%I for insert to authenticated with check (public.gestiona_incidencias(workspace_id))', t);
    execute format('create policy cambio on public.%I for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id))', t);
    execute format('create policy baja on public.%I for delete to authenticated using (public.gestiona_incidencias(workspace_id))', t);
  end loop;
end $$;
revoke all on function public.planificacion_valida(), public.orden_conflictos(uuid), public.ordenes_planificar(jsonb, boolean) from public, anon, authenticated;
grant execute on function public.orden_conflictos(uuid), public.ordenes_planificar(jsonb, boolean) to authenticated;
