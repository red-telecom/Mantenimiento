-- MR-039. Mantenimiento preventivo: planes con periodicidad y lista de comprobación. Cada periodo genera una sola visita con su
-- orden de trabajo, así que asignación, aceptación, material y permisos son los de cualquier orden.
create table public.planes_preventivos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> ''),
  instrucciones text,
  project_id uuid not null references public.projects(id),
  zona_id uuid,
  tipo_id uuid,
  activo_id uuid,
  cuadrilla_id uuid,
  cada int not null check (cada between 1 and 120),
  unidad text not null check (unidad in ('dia', 'semana', 'mes', 'anio')),
  primera date not null,
  fin date check (fin >= primera),
  antelacion_dias int not null default 7 check (antelacion_dias between 0 and 180), -- cuándo se genera la orden
  hora time not null default '08:00',
  horas numeric(5, 2) not null default 2 check (horas > 0 and horas <= 240), -- duración prevista
  puntos jsonb not null default '[]' check (jsonb_typeof(puntos) = 'array'), -- [{"texto", "obligatorio"}]
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  check (activo_id is not null or zona_id is not null),
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id),
  foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id),
  foreign key (workspace_id, activo_id) references public.activos_red(workspace_id, id),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id)
);
create unique index planes_preventivos_nombre on public.planes_preventivos (workspace_id, lower(btrim(nombre)));
create table public.visitas_preventivas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  plan_id uuid not null,
  periodo date not null, -- la fecha que tocaba según el plan; no cambia aunque se aplace
  fecha date not null,   -- la fecha prevista ahora
  work_order_id uuid not null references public.work_orders(id),
  created_at timestamptz not null default now(),
  unique (workspace_id, id),
  unique (plan_id, periodo),
  unique (work_order_id),
  foreign key (workspace_id, plan_id) references public.planes_preventivos(workspace_id, id)
);
create table public.visita_puntos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  visita_id uuid not null,
  orden int not null,
  texto text not null,
  obligatorio boolean not null,
  resultado text check (resultado in ('bien', 'anomalia', 'no_procede')),
  observacion text,
  incidencia_id uuid,
  respondido_en timestamptz,
  respondido_por uuid references public.users(id),
  unique (visita_id, orden),
  check (resultado is distinct from 'anomalia' or btrim(observacion) <> ''),
  foreign key (workspace_id, visita_id) references public.visitas_preventivas(workspace_id, id) on delete cascade,
  foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id)
);
create table public.visita_aplazamientos (
  id bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  visita_id uuid not null,
  antes date not null,
  despues date not null,
  motivo text not null check (btrim(motivo) <> ''),
  autor_id uuid default auth.uid() references public.users(id),
  momento timestamptz not null default now(),
  foreign key (workspace_id, visita_id) references public.visitas_preventivas(workspace_id, id) on delete cascade
);
create index visita_aplazamientos_visita on public.visita_aplazamientos (visita_id);

-- Dónde es el trabajo de una orden, para planificar por zona. Sale de la incidencia o del plan.
alter table public.work_orders add column zona_id uuid, add column tipo_id uuid,
  add foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id),
  add foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id);
create index work_orders_zona on public.work_orders (zona_id) where zona_id is not null;
create function public.orden_situar() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.zona_id is null and new.tipo_id is null and new.incidencia_id is not null then
    select zona_id, tipo_id into new.zona_id, new.tipo_id from incidencias where id = new.incidencia_id and workspace_id = new.workspace_id;
  end if;
  return new;
end $$;
create trigger situar before insert or update of incidencia_id on public.work_orders for each row execute function public.orden_situar();
update public.work_orders w set zona_id = i.zona_id, tipo_id = i.tipo_id from public.incidencias i where i.id = w.incidencia_id;

create function public.plan_preventivo_valido() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare a activos_red;
begin
  if not exists (select 1 from projects where id = new.project_id and workspace_id = new.workspace_id) then
    raise exception 'El proyecto no es de esta empresa' using errcode = '23514';
  elsif exists (select 1 from jsonb_array_elements(new.puntos) p where jsonb_typeof(p->'obligatorio') is distinct from 'boolean' or btrim(coalesce(p->>'texto', '')) = '') then
    raise exception 'Hay un punto de la lista sin texto' using errcode = '23514';
  end if;
  if new.activo_id is not null then -- el activo manda: la zona y el tipo son los suyos
    select * into a from activos_red where id = new.activo_id and workspace_id = new.workspace_id;
    if a.estado = 'retirado' and new.activo then raise exception 'Esa infraestructura está retirada' using errcode = '23514'; end if;
    new.zona_id := a.zona_id; new.tipo_id := a.tipo_id;
  end if;
  if tg_op = 'UPDATE' and (new.primera, new.cada, new.unidad) is distinct from (old.primera, old.cada, old.unidad)
     and exists (select 1 from visitas_preventivas where plan_id = new.id) then
    raise exception 'El plan ya tiene visitas: para cambiar la periodicidad, finalízalo y crea otro' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger valido before insert or update on public.planes_preventivos for each row execute function public.plan_preventivo_valido();
create trigger actualizado before update on public.planes_preventivos for each row execute function public.update_updated_at_column();
create trigger auditoria after insert or update or delete on public.planes_preventivos for each row execute function public.auditar_configuracion();

-- La fecha n-ésima se cuenta desde la primera: sumar mes a mes convertiría el día 31 en 28 para siempre.
create function public.preventivo_fecha(p public.planes_preventivos, n int) returns date
language sql immutable set search_path = public, pg_temp as $$
  select (p.primera + case p.unidad when 'dia' then make_interval(days => p.cada * n) when 'semana' then make_interval(weeks => p.cada * n)
    when 'mes' then make_interval(months => p.cada * n) else make_interval(years => p.cada * n) end)::date $$;
create function public.preventivo_proxima(p public.planes_preventivos) returns date
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare n int; f date;
begin
  if not p.activo then return null; end if;
  select count(*) into n from visitas_preventivas where plan_id = p.id; -- los periodos se generan en orden y sin saltos
  f := preventivo_fecha(p, n);
  return case when f <= coalesce(p.fin, 'infinity') then f end;
end $$;

create function public.preventivo_generar(p_ahora timestamptz default now(), p_plan uuid default null) returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare p planes_preventivos; z text; f date; hoy date; o uuid; v uuid; total int := 0; lugar text; dentro int;
begin
  for p in select * from planes_preventivos where activo and (p_plan is null or id = p_plan) order by id for update loop
    select timezone into z from workspaces where id = p.workspace_id;
    hoy := (p_ahora at time zone z)::date; dentro := 0;
    begin
      loop
        f := preventivo_proxima(p);
        exit when f is null or f > hoy + p.antelacion_dias or dentro >= 400;
        select coalesce(a.codigo || ' · ' || a.nombre || coalesce(' · ' || a.ubicacion, ''), (select nombre from zonas where id = p.zona_id)) into lugar
          from (select 1) u left join activos_red a on a.id = p.activo_id;
        insert into work_orders(workspace_id, project_id, number, title, scope_of_work, location, status, scheduled_start, scheduled_end, estimated_hours, cuadrilla_id, zona_id, tipo_id)
        values (p.workspace_id, p.project_id, '', 'Preventivo: ' || p.nombre, p.instrucciones, lugar,
          case when exists (select 1 from cuadrillas where id = p.cuadrilla_id and activa) then 'issued' else 'draft' end,
          (f + p.hora) at time zone z, (f + p.hora) at time zone z + make_interval(secs => p.horas * 3600), p.horas,
          (select id from cuadrillas where id = p.cuadrilla_id and activa), p.zona_id, p.tipo_id) returning id into o;
        insert into visitas_preventivas(workspace_id, plan_id, periodo, fecha, work_order_id) values (p.workspace_id, p.id, f, f, o) returning id into v;
        insert into visita_puntos(workspace_id, visita_id, orden, texto, obligatorio)
          select p.workspace_id, v, x.n, btrim(x.p->>'texto'), (x.p->>'obligatorio')::boolean from jsonb_array_elements(p.puntos) with ordinality x(p, n);
        total := total + 1; dentro := dentro + 1;
      end loop;
    exception when others then
      raise warning 'Plan preventivo % sin generar: %', p.id, sqlerrm;
    end;
  end loop;
  return total;
end $$;

-- Al guardar un plan se generan ya las visitas que tocan, sin esperar a la noche.
create function public.plan_preventivo_generar() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin perform preventivo_generar(now(), new.id); return null; end $$;
create trigger genera after insert or update on public.planes_preventivos for each row execute function public.plan_preventivo_generar();

create function public.visita_de_punto(p_punto uuid) returns public.visita_puntos
language plpgsql security definer set search_path = public, pg_temp as $$
declare x visita_puntos; o work_orders;
begin
  select * into x from visita_puntos where id = p_punto for update;
  select w.* into o from work_orders w join visitas_preventivas v on v.work_order_id = w.id where v.id = x.visita_id;
  if o.id is null or is_external_portal_user(o.workspace_id) or not has_workspace_module_permission(o.workspace_id, 'work_orders', 'write')
     or not (gestiona_incidencias(o.workspace_id) or orden_a_mi_cargo(o.assigned_to, o.cuadrilla_id)) then
    raise exception 'Visita no disponible' using errcode = '42501';
  elsif o.status not in ('issued', 'in_progress', 'on_hold') then
    raise exception 'La orden no admite cambios en la lista' using errcode = '23514';
  end if;
  return x;
end $$;

-- Una anomalía abre una incidencia correctiva sin esperar a un ticket del operador. Responder otra vez no la duplica.
create function public.preventivo_responder(p_punto uuid, p_resultado text, p_observacion text default null) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare x visita_puntos := visita_de_punto(p_punto); p planes_preventivos; i uuid := x.incidencia_id; obs text := nullif(btrim(p_observacion), '');
begin
  if p_resultado is null or p_resultado not in ('bien', 'anomalia', 'no_procede') then raise exception 'Elige un resultado' using errcode = '23514';
  elsif p_resultado = 'anomalia' and obs is null then raise exception 'Describe la anomalía' using errcode = '23514'; end if;
  if p_resultado = 'anomalia' and i is null then
    select q.* into p from planes_preventivos q join visitas_preventivas v on v.plan_id = q.id where v.id = x.visita_id;
    insert into incidencias(workspace_id, project_id, titulo, descripcion, zona_id, tipo_id)
    values (p.workspace_id, p.project_id, left('Anomalía en preventivo: ' || x.texto, 200), obs || chr(10) || 'Detectada en el plan «' || p.nombre || '».', p.zona_id, p.tipo_id) returning id into i;
    if p.activo_id is not null then insert into incidencia_activos(workspace_id, incidencia_id, activo_id) values (p.workspace_id, i, p.activo_id); end if;
  end if;
  update visita_puntos set resultado = p_resultado, observacion = obs, incidencia_id = i, respondido_en = now(), respondido_por = auth.uid() where id = x.id;
  return i;
end $$;

create function public.preventivo_aplazar(p_visita uuid, p_fecha date, p_motivo text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare v visitas_preventivas; o work_orders;
begin
  select * into v from visitas_preventivas where id = p_visita for update;
  if not found or not gestiona_incidencias(v.workspace_id) then raise exception 'Visita no disponible' using errcode = '42501'; end if;
  select * into o from work_orders where id = v.work_order_id for update;
  if o.status in ('completed', 'cancelled') then raise exception 'La visita ya está terminada' using errcode = '23514';
  elsif p_fecha is null or p_fecha = v.fecha then raise exception 'Elige otra fecha' using errcode = '23514';
  elsif nullif(btrim(p_motivo), '') is null then raise exception 'Indica el motivo' using errcode = '23514'; end if;
  insert into visita_aplazamientos(workspace_id, visita_id, antes, despues, motivo) values (v.workspace_id, v.id, v.fecha, p_fecha, btrim(p_motivo));
  update visitas_preventivas set fecha = p_fecha where id = v.id;
  update work_orders set scheduled_start = scheduled_start + make_interval(days => p_fecha - v.fecha), scheduled_end = scheduled_end + make_interval(days => p_fecha - v.fecha) where id = o.id;
end $$;

create function public.orden_lista_completa() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if exists (select 1 from visitas_preventivas v join visita_puntos p on p.visita_id = v.id where v.work_order_id = new.id and p.obligatorio and p.resultado is null) then
    raise exception 'Quedan puntos obligatorios de la lista sin responder' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger lista_completa before update of status on public.work_orders for each row
  when (new.status = 'completed' and old.status <> 'completed') execute function public.orden_lista_completa();

-- Permisos
do $$
declare t text; f regprocedure;
begin
  foreach t in array array['planes_preventivos', 'visitas_preventivas', 'visita_puntos', 'visita_aplazamientos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('orden_situar', 'plan_preventivo_valido', 'preventivo_fecha', 'preventivo_proxima',
    'preventivo_generar', 'plan_preventivo_generar', 'visita_de_punto', 'preventivo_responder', 'preventivo_aplazar', 'orden_lista_completa') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.preventivo_responder(uuid, text, text), public.preventivo_aplazar(uuid, date, text), public.preventivo_fecha(public.planes_preventivos, int) to authenticated;
grant insert, update, delete on public.planes_preventivos to authenticated;
create policy lectura on public.planes_preventivos for select to authenticated using (public.has_workspace_module_permission(workspace_id, 'work_orders', 'read') and not public.is_external_portal_user(workspace_id));
create policy alta on public.planes_preventivos for insert to authenticated with check (public.gestiona_incidencias(workspace_id));
create policy cambio on public.planes_preventivos for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id));
create policy baja on public.planes_preventivos for delete to authenticated using (public.gestiona_incidencias(workspace_id));
create policy lectura on public.visitas_preventivas for select to authenticated using (not public.is_external_portal_user(workspace_id) and exists (select 1 from public.work_orders w where w.id = work_order_id));
create policy lectura on public.visita_puntos for select to authenticated using (exists (select 1 from public.visitas_preventivas v where v.id = visita_id));
create policy lectura on public.visita_aplazamientos for select to authenticated using (exists (select 1 from public.visitas_preventivas v where v.id = visita_id));

select cron.schedule('preventivo_generar', '10 1 * * *', 'select public.preventivo_generar()');
