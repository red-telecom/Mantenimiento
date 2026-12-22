-- MR-027. Cuadrillas, asignación de órdenes con histórico, aceptación o rechazo y avisos.
-- El acceso externo de las contratas no se amplía: la oficina anota su respuesta.
create table public.cuadrillas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> ''),
  vendor_id uuid references public.vendors(id), -- vacío: personal propio
  activa boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id)
);
create unique index cuadrillas_nombre on public.cuadrillas (workspace_id, lower(btrim(nombre)));
create table public.cuadrilla_miembros (
  id uuid primary key default gen_random_uuid(), -- lo pide el registro de cambios
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  cuadrilla_id uuid not null,
  user_id uuid not null references public.users(id) on delete cascade,
  unique (cuadrilla_id, user_id),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id) on delete cascade
);
create index cuadrilla_miembros_persona on public.cuadrilla_miembros (user_id);

alter table public.work_orders add column cuadrilla_id uuid,
  add foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id);
create index work_orders_cuadrilla on public.work_orders (cuadrilla_id) where cuadrilla_id is not null;

create table public.orden_asignaciones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  assigned_to uuid references public.users(id),
  vendor_id uuid references public.vendors(id),
  cuadrilla_id uuid,
  estado text not null default 'pendiente' check (estado in ('pendiente', 'aceptada', 'rechazada', 'retirada')),
  motivo text,
  asignada_en timestamptz not null default clock_timestamp(),
  asignada_por uuid default auth.uid() references public.users(id),
  respondida_en timestamptz,
  respondida_por uuid references public.users(id),
  retirada_en timestamptz,
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id),
  check (num_nonnulls(assigned_to, vendor_id, cuadrilla_id) > 0),
  check (estado <> 'rechazada' or btrim(motivo) <> '')
);
create index orden_asignaciones_orden on public.orden_asignaciones (work_order_id, asignada_en);
create unique index orden_asignacion_vigente on public.orden_asignaciones (work_order_id) where estado in ('pendiente', 'aceptada');

create function public.cuadrilla_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_table_name = 'cuadrilla_miembros' then
    if not exists (select 1 from workspace_members where workspace_id = new.workspace_id and user_id = new.user_id) then
      raise exception 'La persona no es de esta empresa' using errcode = '23514';
    end if;
  elsif new.vendor_id is not null and not exists (select 1 from vendors where id = new.vendor_id and workspace_id = new.workspace_id) then
    raise exception 'La contrata no es de esta empresa' using errcode = '23514';
  elsif tg_op = 'UPDATE' and new.vendor_id is distinct from old.vendor_id and exists (select 1 from orden_asignaciones where cuadrilla_id = new.id) then
    raise exception 'La cuadrilla ya ha tenido órdenes: no puede cambiar de contrata' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger valida before insert or update on public.cuadrillas for each row execute function public.cuadrilla_valida();
create trigger valida before insert or update on public.cuadrilla_miembros for each row execute function public.cuadrilla_valida();
create trigger actualizado before update on public.cuadrillas for each row execute function public.update_updated_at_column();
create trigger auditoria after insert or update or delete on public.cuadrillas for each row execute function public.auditar_configuracion();
create trigger auditoria after insert or update or delete on public.cuadrilla_miembros for each row execute function public.auditar_configuracion();

-- Quien va en la cuadrilla ve sus órdenes igual que si las tuviera a su nombre.
create function public.orden_a_mi_cargo(p_persona uuid, p_cuadrilla uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(p_persona = auth.uid(), false)
      or exists (select 1 from cuadrilla_miembros where cuadrilla_id = p_cuadrilla and user_id = auth.uid()) $$;
alter policy mr_asignado on public.work_orders using (not public.solo_trabajo_asignado(workspace_id) or public.orden_a_mi_cargo(assigned_to, cuadrilla_id));
create or replace function public.ve_incidencia(p_workspace uuid, p_incidencia uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select has_workspace_module_permission(p_workspace, 'work_orders', 'read') and not is_external_portal_user(p_workspace)
     and (not solo_trabajo_asignado(p_workspace)
          or exists (select 1 from work_orders where incidencia_id = p_incidencia and orden_a_mi_cargo(assigned_to, cuadrilla_id))) $$;

-- Asignar es cambiar persona, contrata o cuadrilla en la orden; el histórico lo lleva la base de datos.
create function public.orden_asignacion_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare c cuadrillas;
begin
  if tg_op = 'UPDATE' then
    if (new.assigned_to, new.vendor_id, new.cuadrilla_id) is not distinct from (old.assigned_to, old.vendor_id, old.cuadrilla_id) then return new; end if;
    if old.status in ('completed', 'cancelled') then
      raise exception 'La orden ya está terminada' using errcode = '23514';
    end if;
  elsif num_nonnulls(new.assigned_to, new.vendor_id, new.cuadrilla_id) = 0 then return new;
  end if;
  if auth.uid() is not null and not gestiona_incidencias(new.workspace_id)
     and not (tg_op = 'INSERT' and new.assigned_to = auth.uid() and new.vendor_id is null and new.cuadrilla_id is null)
     -- Tras un rechazo la orden queda libre; el rechazo ya se ha comprobado y anotado.
     and not (num_nonnulls(new.assigned_to, new.vendor_id, new.cuadrilla_id) = 0
              and not exists (select 1 from orden_asignaciones where work_order_id = new.id and estado in ('pendiente', 'aceptada'))) then
    raise exception 'Solo quien gestiona órdenes puede asignarlas' using errcode = '42501';
  end if;
  if new.cuadrilla_id is not null then
    select * into c from cuadrillas where id = new.cuadrilla_id and workspace_id = new.workspace_id;
    if not found or not c.activa then raise exception 'La cuadrilla no está disponible' using errcode = '23514'; end if;
    if new.vendor_id is null then new.vendor_id := c.vendor_id;
    elsif new.vendor_id is distinct from c.vendor_id then raise exception 'La cuadrilla no es de esa contrata' using errcode = '23514'; end if;
  end if;
  if new.vendor_id is not null and not exists (select 1 from vendors where id = new.vendor_id and workspace_id = new.workspace_id) then
    raise exception 'La contrata no es de esta empresa' using errcode = '23514';
  elsif new.assigned_to is not null and not exists (select 1 from workspace_members where user_id = new.assigned_to and workspace_id = new.workspace_id) then
    raise exception 'La persona no es de esta empresa' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger asignacion_valida before insert or update on public.work_orders for each row execute function public.orden_asignacion_valida();

insert into public.notification_types(code, description, email_pref_key, push_pref_key) values
  ('orden_asignada', 'Orden de trabajo asignada', 'taskAssignmentsEmail', 'taskAssignmentsPush'),
  ('orden_rechazada', 'Asignación de una orden rechazada', 'taskAssignmentsEmail', 'taskAssignmentsPush');

create function public.orden_registrar_asignacion() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare cambia boolean := tg_op = 'INSERT' or (new.assigned_to, new.vendor_id, new.cuadrilla_id) is distinct from (old.assigned_to, old.vendor_id, old.cuadrilla_id);
begin
  if cambia then
    update orden_asignaciones set estado = 'retirada', retirada_en = now() where work_order_id = new.id and estado in ('pendiente', 'aceptada');
    if num_nonnulls(new.assigned_to, new.vendor_id, new.cuadrilla_id) > 0 then
      insert into orden_asignaciones(workspace_id, work_order_id, assigned_to, vendor_id, cuadrilla_id)
      values (new.workspace_id, new.id, new.assigned_to, new.vendor_id, new.cuadrilla_id);
    end if;
  end if;
  -- Empezar el trabajo es aceptarlo.
  if tg_op = 'UPDATE' and new.status = 'in_progress' and old.status <> 'in_progress' then
    update orden_asignaciones set estado = 'aceptada', respondida_en = now(), respondida_por = auth.uid() where work_order_id = new.id and estado = 'pendiente';
  end if;
  -- Mientras es borrador no se avisa a nadie: se avisa al emitirla o al reasignarla.
  if new.status not in ('draft', 'completed', 'cancelled') and (cambia or old.status = 'draft') then
    insert into notifications(user_id, workspace_id, type, title, body, metadata)
    select distinct p, new.workspace_id, 'orden_asignada', 'Orden ' || new.number || ' asignada', new.title, jsonb_build_object('route', '/work-orders/' || new.id)
    from (select new.assigned_to union select user_id from cuadrilla_miembros where cuadrilla_id = new.cuadrilla_id) x(p)
    where p is not null and p is distinct from auth.uid();
  end if;
  return null;
end $$;
create trigger asignacion_registro after insert or update on public.work_orders for each row execute function public.orden_registrar_asignacion();

-- Responde quien la tiene asignada, o la oficina en nombre de una contrata.
create function public.orden_responder(p_orden uuid, p_acepta boolean, p_motivo text default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare o work_orders; a orden_asignaciones; motivo_ text := nullif(btrim(p_motivo), '');
begin
  select * into o from work_orders where id = p_orden for update;
  if not found or is_external_portal_user(o.workspace_id) or not has_workspace_module_permission(o.workspace_id, 'work_orders', 'write')
     or not (gestiona_incidencias(o.workspace_id) or orden_a_mi_cargo(o.assigned_to, o.cuadrilla_id)) then
    raise exception 'Orden no disponible' using errcode = '42501';
  end if;
  select * into a from orden_asignaciones where work_order_id = o.id and estado = 'pendiente' for update;
  if not found or o.status <> 'issued' then raise exception 'No hay ninguna asignación por responder' using errcode = '23514'; end if;
  if p_acepta is null or not p_acepta and motivo_ is null then raise exception 'Indica el motivo del rechazo' using errcode = '23514'; end if;
  update orden_asignaciones set estado = case when p_acepta then 'aceptada' else 'rechazada' end, motivo = motivo_, respondida_en = now(), respondida_por = auth.uid() where id = a.id;
  if not p_acepta then
    update work_orders set assigned_to = null, vendor_id = null, cuadrilla_id = null where id = o.id;
    if a.asignada_por is distinct from auth.uid() and a.asignada_por is not null then
      insert into notifications(user_id, workspace_id, type, title, body, metadata)
      values (a.asignada_por, o.workspace_id, 'orden_rechazada', 'Orden ' || o.number || ' rechazada', motivo_, jsonb_build_object('route', '/work-orders/' || o.id));
    end if;
  end if;
end $$;

-- Las consultas heredadas del portal fallaban siempre: su columna vendor_id era ambigua.
do $$
declare f regprocedure;
begin
  foreach f in array array['portal_vendor_get_work_orders()', 'portal_vendor_get_purchase_orders()', 'portal_vendor_get_bills()', 'portal_vendor_get_bid_packages()']::regprocedure[] loop
    execute replace(pg_get_functiondef(f), 'SELECT vendor_id FROM public.vendor_contacts vc', 'SELECT vc.vendor_id FROM public.vendor_contacts vc');
  end loop;
end $$;

-- Permisos ---------------------------------------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['cuadrillas', 'cuadrilla_miembros', 'orden_asignaciones'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  foreach t in array array['cuadrillas', 'cuadrilla_miembros'] loop
    execute format('grant insert, update, delete on public.%I to authenticated', t);
    execute format('create policy lectura on public.%I for select to authenticated using (public.has_workspace_module_permission(workspace_id, ''work_orders'', ''read'') and not public.is_external_portal_user(workspace_id))', t);
    execute format('create policy alta on public.%I for insert to authenticated with check (public.gestiona_incidencias(workspace_id))', t);
    execute format('create policy cambio on public.%I for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id))', t);
    execute format('create policy baja on public.%I for delete to authenticated using (public.gestiona_incidencias(workspace_id))', t);
  end loop;
end $$;
create policy lectura on public.orden_asignaciones for select to authenticated using (exists (select 1 from public.work_orders w where w.id = work_order_id));
revoke all on function public.cuadrilla_valida(), public.orden_asignacion_valida(), public.orden_registrar_asignacion(), public.orden_a_mi_cargo(uuid, uuid), public.orden_responder(uuid, boolean, text) from public, anon, authenticated;
grant execute on function public.orden_a_mi_cargo(uuid, uuid), public.orden_responder(uuid, boolean, text) to authenticated;
