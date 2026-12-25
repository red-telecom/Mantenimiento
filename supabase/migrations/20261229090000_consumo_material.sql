-- MR-031. Consumo de material por orden de trabajo, sobre los mismos movimientos del almacén. «origen» dice de quién es:
-- fibraport (se descuenta de lo que la cuadrilla o contrata tiene en su poder) o contrata (material propio: solo queda anotado).
-- No mueve existencias de almacén. No se edita ni se borra: se rectifica con anula_consumo, que lo compensa entero.
alter table public.inventory_stock_movements
  add column origen text check (origen in ('fibraport', 'contrata')),
  add column anula_id uuid references public.inventory_stock_movements(id) on delete cascade,
  add constraint movimiento_de_consumo check (case when movement_type in ('consumo', 'anula_consumo')
    then quantity > 0 and clave is not null and work_order_id is not null and origen is not null and num_nonnulls(vendor_id, cuadrilla_id) > 0
      and (movement_type = 'anula_consumo') = (anula_id is not null)
    else origen is null and anula_id is null end);
create unique index movimientos_anulados on public.inventory_stock_movements (anula_id);

-- Una unidad consumida sigue constando a nombre de quien la gastó, pero ya no está en su poder.
alter table public.material_series add column consumo_id uuid references public.inventory_stock_movements(id) on delete set null;

create or replace view public.material_saldos with (security_invoker = true) as
  select workspace_id, inventory_item_id, vendor_id, cuadrilla_id,
    sum(case when movement_type in ('entrega', 'anula_consumo') then quantity else -quantity end) as cantidad,
    coalesce(sum(quantity) filter (where movement_type = 'entrega'), 0) as entregado,
    coalesce(sum(quantity) filter (where movement_type = 'devolucion'), 0) as devuelto,
    coalesce(sum(case movement_type when 'consumo' then quantity when 'anula_consumo' then -quantity end), 0) as consumido
  from public.inventory_stock_movements
  where movement_type in ('entrega', 'devolucion') or movement_type in ('consumo', 'anula_consumo') and origen = 'fibraport'
  group by workspace_id, inventory_item_id, vendor_id, cuadrilla_id;

create or replace function public.series_mover(m public.inventory_stock_movements, p_series text[]) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare movidas uuid[]; sobra text; vuelve boolean := m.movement_type = 'devolucion';
begin
  if m.movement_type = 'receive' then
    select string_agg(numero, ', ') into sobra from material_series where workspace_id = m.workspace_id and inventory_item_id = m.inventory_item_id and numero = any (p_series);
    if sobra is not null then raise exception 'Ya constan estos números de serie: %', sobra using errcode = '23514'; end if;
    with n as (insert into material_series(workspace_id, inventory_item_id, numero, almacen_id)
      select m.workspace_id, m.inventory_item_id, s, m.almacen_id from unnest(p_series) s returning id) select array_agg(id) into movidas from n;
  elsif m.movement_type = 'consumo' then
    with n as (update material_series set consumo_id = m.id
      where workspace_id = m.workspace_id and inventory_item_id = m.inventory_item_id and numero = any (p_series) and consumo_id is null and almacen_id is null
        and vendor_id is not distinct from m.vendor_id and cuadrilla_id is not distinct from m.cuadrilla_id returning id, numero)
    select array_agg(id), (select string_agg(s, ', ') from unnest(p_series) s where s not in (select numero from n)) into movidas, sobra from n;
    if sobra is not null then raise exception 'Estos números de serie no están en su poder: %', sobra using errcode = '23514'; end if;
  elsif m.movement_type = 'anula_consumo' then
    with n as (update material_series set consumo_id = null where consumo_id = m.anula_id returning id) select array_agg(id) into movidas from n;
  else
    with n as (update material_series set almacen_id = case m.movement_type when 'traslado' then m.almacen_destino_id when 'devolucion' then m.almacen_id end,
        vendor_id = case when m.movement_type = 'entrega' then m.vendor_id end, cuadrilla_id = case when m.movement_type = 'entrega' then m.cuadrilla_id end
      where workspace_id = m.workspace_id and inventory_item_id = m.inventory_item_id and numero = any (p_series) and consumo_id is null
        and case when vuelve then almacen_id is null and num_nonnulls(vendor_id, cuadrilla_id) > 0 and vendor_id is not distinct from m.vendor_id and cuadrilla_id is not distinct from m.cuadrilla_id
          else almacen_id = m.almacen_id end returning id, numero)
    select array_agg(id), (select string_agg(s, ', ') from unnest(p_series) s where s not in (select numero from n)) into movidas, sobra from n;
    if sobra is not null then raise exception 'Estos números de serie no están ahí: %', sobra using errcode = '23514'; end if;
  end if;
  insert into movimiento_series(movimiento_id, serie_id, workspace_id) select m.id, s, m.workspace_id from unnest(movidas) s;
end $$;

-- Lo anota el almacén, o quien trabaja en la orden (persona o cuadrilla asignada, o quien coordina) con material suyo.
create function public.material_consumir(p_workspace uuid, p_clave uuid, p_orden uuid, p_origen text, p_articulo uuid, p_cantidad numeric default null,
  p_vendor uuid default null, p_cuadrilla uuid default null, p_series text[] default null, p_notas text default null, p_fecha timestamptz default now()) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare o work_orders; a inventory_items; c cuadrillas; m inventory_stock_movements; ya inventory_stock_movements; s text[];
  almacen boolean := coalesce(permiso_interno(p_workspace, 'inventory', 'write'), false);
begin
  select * into o from work_orders where id = p_orden and workspace_id = p_workspace;
  if not found or not (almacen or coalesce(trabaja_en_orden(p_orden), false)) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_clave is null or p_origen is null or p_origen not in ('fibraport', 'contrata') then raise exception 'Consumo no válido' using errcode = '23514'; end if;
  if p_fecha is null or p_fecha > now() + interval '5 minutes' then raise exception 'La fecha no puede estar en el futuro' using errcode = '23514'; end if;
  -- El bloqueo del artículo ordena los movimientos simultáneos.
  select * into a from inventory_items where id = p_articulo and workspace_id = p_workspace for update;
  if not found then raise exception 'El artículo no está disponible' using errcode = '23514'; end if;
  s := series_limpias(a, p_series);
  if p_origen = 'contrata' then
    -- De las unidades propias de la contrata no se lleva registro: solo la cantidad.
    if cardinality(s) > 0 then raise exception 'Del material propio de la contrata no se anotan números de serie' using errcode = '23514'; end if;
    if o.vendor_id is null then raise exception 'La orden no es de ninguna contrata' using errcode = '23514'; end if;
    p_vendor := o.vendor_id; p_cuadrilla := o.cuadrilla_id;
  else
    if a.con_serie then
      if cardinality(s) = 0 then raise exception 'Indica los números de serie' using errcode = '23514'; end if;
      p_cantidad := cardinality(s);
    end if;
    if p_cuadrilla is not null then
      select * into c from cuadrillas where id = p_cuadrilla and workspace_id = p_workspace;
      if not found or p_vendor is not null and p_vendor is distinct from c.vendor_id then raise exception 'La cuadrilla no es de esa contrata' using errcode = '23514'; end if;
      p_vendor := c.vendor_id;
    elsif p_vendor is null then raise exception 'Indica de quién sale el material' using errcode = '23514';
    end if;
  end if;
  if p_cantidad is null or p_cantidad <= 0 or p_cantidad <> round(p_cantidad, 3) then raise exception 'La cantidad tiene que ser mayor que cero, con tres decimales como mucho' using errcode = '23514'; end if;
  select * into ya from inventory_stock_movements where workspace_id = p_workspace and clave = p_clave;
  if found then
    if (ya.movement_type, ya.inventory_item_id, ya.quantity, ya.vendor_id, ya.cuadrilla_id, ya.work_order_id, ya.origen)
        is distinct from ('consumo', p_articulo, p_cantidad, p_vendor, p_cuadrilla, p_orden, p_origen) then
      raise exception 'Ya se registró otro movimiento con esa clave' using errcode = '23514';
    end if;
    -- Misma cantidad no basta: tienen que ser las mismas unidades.
    if a.con_serie and p_origen = 'fibraport' and (select array_agg(n.numero order by n.numero) from movimiento_series x join material_series n on n.id = x.serie_id where x.movimiento_id = ya.id)
        is distinct from (select array_agg(n order by n) from unnest(s) n) then
      raise exception 'Ya se registró otro movimiento con esa clave' using errcode = '23514';
    end if;
    return ya.id;
  end if;
  m.workspace_id := p_workspace; m.vendor_id := p_vendor;
  perform material_orden_valida(m, p_orden);
  if p_origen = 'fibraport' then
    if not almacen and not coalesce(case when p_cuadrilla is null then p_vendor = o.vendor_id
        else p_cuadrilla = o.cuadrilla_id or exists (select 1 from cuadrilla_miembros where cuadrilla_id = p_cuadrilla and user_id = auth.uid()) end, false) then
      raise exception 'Solo puedes gastar material de la cuadrilla o la contrata de la orden' using errcode = '23514';
    end if;
    if p_cantidad > coalesce((select cantidad from material_saldos where workspace_id = p_workspace and inventory_item_id = p_articulo
        and vendor_id is not distinct from p_vendor and cuadrilla_id is not distinct from p_cuadrilla), 0) then
      raise exception 'No tiene tanto en su poder' using errcode = '23514';
    end if;
  end if;
  insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, unit_cost, vendor_id, cuadrilla_id, work_order_id, origen, clave, notes, occurred_at, created_by)
  values (p_workspace, p_articulo, 'consumo', p_cantidad, a.unit_cost, p_vendor, p_cuadrilla, p_orden, p_origen, p_clave, nullif(btrim(p_notas), ''), p_fecha, auth.uid())
  returning * into m;
  if a.con_serie and p_origen = 'fibraport' then perform series_mover(m, s); end if;
  return m.id;
end $$;

-- Rectificar es anular el consumo entero, con motivo, y anotar otro si hace falta. El original se conserva.
create function public.material_anular_consumo(p_clave uuid, p_movimiento uuid, p_motivo text) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare o inventory_stock_movements; m inventory_stock_movements; ya inventory_stock_movements;
begin
  select * into o from inventory_stock_movements where id = p_movimiento and movement_type = 'consumo';
  if not found or not coalesce(permiso_interno(o.workspace_id, 'inventory', 'write')
      or trabaja_en_orden(o.work_order_id) and (o.created_by = auth.uid() or gestiona_incidencias(o.workspace_id)), false) then
    raise exception 'Consumo no disponible' using errcode = '42501';
  end if;
  if p_clave is null or nullif(btrim(p_motivo), '') is null then raise exception 'Indica el motivo' using errcode = '23514'; end if;
  perform 1 from inventory_items where id = o.inventory_item_id for update;
  select * into ya from inventory_stock_movements where anula_id = o.id;
  if found then
    if ya.clave is distinct from p_clave then raise exception 'Ese consumo ya está anulado' using errcode = '23514'; end if;
    return ya.id;
  end if;
  insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, unit_cost, vendor_id, cuadrilla_id, work_order_id, origen, anula_id, clave, notes, created_by)
  values (o.workspace_id, o.inventory_item_id, 'anula_consumo', o.quantity, o.unit_cost, o.vendor_id, o.cuadrilla_id, o.work_order_id, o.origen, o.id, p_clave, btrim(p_motivo), auth.uid())
  returning * into m;
  if exists (select 1 from movimiento_series where movimiento_id = o.id) then perform series_mover(m, '{}'); end if;
  return m.id;
end $$;

revoke all on function public.material_consumir(uuid, uuid, uuid, text, uuid, numeric, uuid, uuid, text[], text, timestamptz),
  public.material_anular_consumo(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.material_consumir(uuid, uuid, uuid, text, uuid, numeric, uuid, uuid, text[], text, timestamptz),
  public.material_anular_consumo(uuid, uuid, text) to authenticated, service_role;
