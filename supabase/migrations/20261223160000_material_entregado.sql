-- MR-028. Material entregado a contratas y cuadrillas, sobre el mismo registro de movimientos del almacén.
-- entrega: sale del almacén y queda en poder de quien la recibe. devolucion: lo contrario.
alter table public.inventory_stock_movements
  add column vendor_id uuid references public.vendors(id),
  add column cuadrilla_id uuid,
  add column work_order_id uuid references public.work_orders(id),
  add column referencia text, -- albarán u otro documento
  add column clave uuid,      -- la pone quien envía: repetir el envío no repite el movimiento
  add foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id),
  add constraint movimiento_de_entrega check (movement_type not in ('entrega', 'devolucion')
    or (quantity > 0 and clave is not null and num_nonnulls(vendor_id, cuadrilla_id) > 0));
create unique index movimientos_clave on public.inventory_stock_movements (workspace_id, clave);
create index movimientos_poseedor on public.inventory_stock_movements (workspace_id, vendor_id, cuadrilla_id) where movement_type in ('entrega', 'devolucion');
create index movimientos_orden on public.inventory_stock_movements (work_order_id) where work_order_id is not null;

create or replace function public.inventory_apply_stock_movement() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    update inventory_items set on_hand_qty = on_hand_qty - signo_almacen(old.movement_type) * old.quantity, updated_at = now() where id = old.inventory_item_id;
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    update inventory_items set on_hand_qty = on_hand_qty + signo_almacen(new.movement_type) * new.quantity, updated_at = now() where id = new.inventory_item_id;
  end if;
  return coalesce(new, old);
end $$;
create function public.signo_almacen(p_tipo text) returns int language sql immutable as $$
  select case when p_tipo in ('receive', 'return', 'adjust', 'devolucion') then 1 when p_tipo in ('issue', 'entrega') then -1 else 0 end $$;

-- Una entrega no se edita ni se borra: se corrige con otro movimiento. Solo puede cambiar la orden a la que se vincula.
-- Sin security definer a propósito: current_user distingue al cliente de las funciones de abajo.
create function public.movimiento_entrega_protegido() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if tg_op <> 'INSERT' and old.movement_type in ('entrega', 'devolucion') then
    if tg_op = 'DELETE' then
      if exists (select 1 from workspaces where id = old.workspace_id) then
        raise exception 'Los movimientos de entrega no se borran' using errcode = '23503';
      end if;
      return old;
    elsif to_jsonb(new) - 'work_order_id' <> to_jsonb(old) - 'work_order_id' then
      raise exception 'Los movimientos de entrega no se modifican' using errcode = '23514';
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  if current_user in ('authenticated', 'anon') and (new.movement_type in ('entrega', 'devolucion') or num_nonnulls(new.vendor_id, new.cuadrilla_id, new.work_order_id) > 0) then
    raise exception 'Este movimiento se registra desde Material entregado' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger entrega_protegida before insert or update or delete on public.inventory_stock_movements for each row execute function public.movimiento_entrega_protegido();
create trigger auditoria_vinculo after update of work_order_id on public.inventory_stock_movements for each row
  when (new.work_order_id is distinct from old.work_order_id) execute function public.auditar_configuracion();

create view public.material_saldos with (security_invoker = true) as
  select workspace_id, inventory_item_id, vendor_id, cuadrilla_id, sum(-signo_almacen(movement_type) * quantity) as cantidad
  from public.inventory_stock_movements where movement_type in ('entrega', 'devolucion')
  group by workspace_id, inventory_item_id, vendor_id, cuadrilla_id;

create function public.material_orden_valida(p_movimiento public.inventory_stock_movements, p_orden uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare o work_orders;
begin
  if p_orden is null then return; end if;
  select * into o from work_orders where id = p_orden and workspace_id = p_movimiento.workspace_id;
  if not found or o.status = 'cancelled' then raise exception 'La orden no está disponible' using errcode = '23514'; end if;
  if o.vendor_id is not null and o.vendor_id is distinct from p_movimiento.vendor_id then
    raise exception 'La orden es de otra contrata' using errcode = '23514';
  end if;
end $$;

create function public.material_mover(p_workspace uuid, p_clave uuid, p_tipo text, p_articulo uuid, p_cantidad numeric, p_vendor uuid default null, p_cuadrilla uuid default null,
  p_orden uuid default null, p_referencia text default null, p_notas text default null, p_fecha timestamptz default now()) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare m inventory_stock_movements; ya inventory_stock_movements; articulo inventory_items; disponible numeric; c cuadrillas;
begin
  if not coalesce(has_workspace_module_permission(p_workspace, 'inventory', 'write'), false) or is_external_portal_user(p_workspace) then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  if p_tipo is null or p_tipo not in ('entrega', 'devolucion') or p_clave is null then raise exception 'Movimiento no válido' using errcode = '23514'; end if;
  if p_cantidad is null or p_cantidad <= 0 or p_cantidad <> round(p_cantidad, 3) then raise exception 'La cantidad tiene que ser mayor que cero, con tres decimales como mucho' using errcode = '23514'; end if;
  if p_fecha is null or p_fecha > now() + interval '5 minutes' then raise exception 'La fecha no puede estar en el futuro' using errcode = '23514'; end if;
  -- El bloqueo del artículo ordena los movimientos simultáneos.
  select * into articulo from inventory_items where id = p_articulo and workspace_id = p_workspace for update;
  if not found then raise exception 'El artículo no está disponible' using errcode = '23514'; end if;
  if p_cuadrilla is not null then
    select * into c from cuadrillas where id = p_cuadrilla and workspace_id = p_workspace;
    if not found or p_vendor is not null and p_vendor is distinct from c.vendor_id then raise exception 'La cuadrilla no es de esa contrata' using errcode = '23514'; end if;
    p_vendor := c.vendor_id;
  elsif p_vendor is null or not exists (select 1 from vendors where id = p_vendor and workspace_id = p_workspace) then
    raise exception 'Indica la contrata o la cuadrilla' using errcode = '23514';
  end if;
  m.workspace_id := p_workspace; m.vendor_id := p_vendor;
  select * into ya from inventory_stock_movements where workspace_id = p_workspace and clave = p_clave;
  if found then
    if (ya.movement_type, ya.inventory_item_id, ya.quantity, ya.vendor_id, ya.cuadrilla_id) is distinct from (p_tipo, p_articulo, p_cantidad, p_vendor, p_cuadrilla) then
      raise exception 'Ya se registró otro movimiento con esa clave' using errcode = '23514';
    end if;
    return ya.id;
  end if;
  perform material_orden_valida(m, p_orden);
  if p_tipo = 'entrega' then disponible := articulo.on_hand_qty;
  else
    select coalesce(sum(cantidad), 0) into disponible from material_saldos
    where workspace_id = p_workspace and inventory_item_id = p_articulo and vendor_id is not distinct from p_vendor and cuadrilla_id is not distinct from p_cuadrilla;
  end if;
  if p_cantidad > disponible then
    raise exception '%', case when p_tipo = 'entrega' then 'No hay tanto en el almacén' else 'No tiene tanto en su poder' end using errcode = '23514';
  end if;
  insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, unit_cost, vendor_id, cuadrilla_id, work_order_id, referencia, clave, notes, occurred_at, created_by)
  values (p_workspace, p_articulo, p_tipo, p_cantidad, articulo.unit_cost, p_vendor, p_cuadrilla, p_orden, nullif(btrim(p_referencia), ''), p_clave, nullif(btrim(p_notas), ''), p_fecha, auth.uid())
  returning * into m;
  return m.id;
end $$;

-- Vincular después una entrega a su orden no mueve material: solo queda anotado, con autor.
create function public.material_vincular(p_movimiento uuid, p_orden uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare m inventory_stock_movements;
begin
  select * into m from inventory_stock_movements where id = p_movimiento and movement_type in ('entrega', 'devolucion') for update;
  if not found or not has_workspace_module_permission(m.workspace_id, 'inventory', 'write') or is_external_portal_user(m.workspace_id) then
    raise exception 'Movimiento no disponible' using errcode = '42501';
  end if;
  perform material_orden_valida(m, p_orden);
  update inventory_stock_movements set work_order_id = p_orden where id = m.id;
end $$;

revoke all on public.material_saldos from public, anon, authenticated;
grant select on public.material_saldos to authenticated, service_role;
revoke all on function public.signo_almacen(text), public.movimiento_entrega_protegido(), public.material_orden_valida(public.inventory_stock_movements, uuid),
  public.material_mover(uuid, uuid, text, uuid, numeric, uuid, uuid, uuid, text, text, timestamptz), public.material_vincular(uuid, uuid), public.inventory_apply_stock_movement() from public, anon, authenticated;
grant execute on function public.signo_almacen(text), public.material_mover(uuid, uuid, text, uuid, numeric, uuid, uuid, uuid, text, text, timestamptz), public.material_vincular(uuid, uuid) to authenticated, service_role;
