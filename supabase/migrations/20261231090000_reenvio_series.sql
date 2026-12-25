-- Reenviar con la misma clave y otras unidades (u otro recuento) se rechaza en vez de darse por hecho.
-- Los recuentos anteriores a este cambio no guardaron lo enviado: se siguen aceptando como hasta ahora.
alter table public.inventory_stock_movements add column recuento jsonb;

create function public.series_de(p_movimiento uuid) returns text[] language sql stable security definer set search_path = public, pg_temp as $$
  select array(select n.numero from movimiento_series x join material_series n on n.id = x.serie_id where x.movimiento_id = p_movimiento order by n.numero)
$$;
revoke all on function public.series_de(uuid) from public, anon, authenticated;
grant execute on function public.series_de(uuid) to service_role;

create or replace function public.almacen_mover(p_workspace uuid, p_clave uuid, p_tipo text, p_articulo uuid, p_almacen uuid, p_cantidad numeric default null, p_destino uuid default null,
  p_series text[] default null, p_referencia text default null, p_notas text default null) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare a inventory_items; ya inventory_stock_movements; m inventory_stock_movements; s text[]; cantidad_ numeric := p_cantidad; faltan uuid[]; vuelven uuid[]; raras text;
begin
  if not coalesce(permiso_interno(p_workspace, 'inventory', 'write'), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_tipo is null or p_tipo not in ('receive', 'traslado', 'adjust') or p_clave is null then raise exception 'Movimiento no válido' using errcode = '23514'; end if;
  -- El bloqueo del artículo ordena los movimientos simultáneos.
  select * into a from inventory_items where id = p_articulo and workspace_id = p_workspace for update;
  if not found then raise exception 'El artículo no está disponible' using errcode = '23514'; end if;
  if p_almacen is null and (p_tipo <> 'traslado' or a.con_serie) then raise exception 'Elige un almacén' using errcode = '23514'; end if;
  if p_tipo = 'traslado' and (p_destino is null or p_destino is not distinct from p_almacen) then raise exception 'Elige otro almacén de destino' using errcode = '23514'; end if;
  s := series_limpias(a, p_series);
  if a.con_serie then cantidad_ := cardinality(s); end if;
  select * into ya from inventory_stock_movements where workspace_id = p_workspace and clave = p_clave;
  if found then
    if (ya.movement_type, ya.inventory_item_id, ya.almacen_id, ya.almacen_destino_id) is distinct from (p_tipo, p_articulo, p_almacen, case when p_tipo = 'traslado' then p_destino end)
      or p_tipo <> 'adjust' and ya.quantity is distinct from cantidad_
      -- Un recuento guarda la diferencia: se compara lo que se envió.
      or ya.recuento is not null and ya.recuento is distinct from (case when a.con_serie then to_jsonb(array(select n from unnest(s) n order by n)) else to_jsonb(cantidad_) end)
      -- Misma cantidad no basta: tienen que ser las mismas unidades.
      or p_tipo <> 'adjust' and a.con_serie and series_de(ya.id) is distinct from array(select n from unnest(s) n order by n) then
      raise exception 'Ya se registró otro movimiento con esa clave' using errcode = '23514';
    end if;
    return ya.id;
  end if;
  if cantidad_ is null or cantidad_ < 0 or cantidad_ <> round(cantidad_, 3) or p_tipo <> 'adjust' and cantidad_ = 0 then
    raise exception '%', case when a.con_serie then 'Indica los números de serie' else 'La cantidad no es válida' end using errcode = '23514';
  end if;
  perform almacen_valido(p_workspace, p_almacen, p_tipo = 'receive'), almacen_valido(p_workspace, p_destino, true);
  if p_tipo = 'adjust' then
    if a.con_serie then
      select string_agg(n, ', ') into raras from unnest(s) n where not exists (select 1 from material_series where inventory_item_id = a.id and numero = n
        and (almacen_id = p_almacen or num_nonnulls(almacen_id, vendor_id, cuadrilla_id) = 0));
      if raras is not null then raise exception 'Constan en otro sitio o no tienen entrada: %', raras using errcode = '23514'; end if;
      with n as (update material_series set almacen_id = null where inventory_item_id = a.id and almacen_id = p_almacen and numero <> all (s) returning id) select coalesce(array_agg(id), '{}') into faltan from n;
      with n as (update material_series set almacen_id = p_almacen where inventory_item_id = a.id and almacen_id is null and numero = any (s) returning id) select coalesce(array_agg(id), '{}') into vuelven from n;
      cantidad_ := cardinality(vuelven) - cardinality(faltan);
    else
      cantidad_ := cantidad_ - coalesce((select cantidad from almacen_existencias where workspace_id = p_workspace and inventory_item_id = a.id and almacen_id = p_almacen), 0);
    end if;
    if (cantidad_ <> 0 or cardinality(faltan) > 0) and nullif(btrim(p_notas), '') is null then
      raise exception 'El recuento no cuadra con lo anotado: explica la diferencia en las notas' using errcode = '23514';
    end if;
  end if;
  insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, unit_cost, almacen_id, almacen_destino_id, referencia, clave, notes, created_by, recuento)
  values (p_workspace, a.id, p_tipo, cantidad_, a.unit_cost, p_almacen, case when p_tipo = 'traslado' then p_destino end, nullif(btrim(p_referencia), ''), p_clave, nullif(btrim(p_notas), ''), auth.uid(),
    case when p_tipo = 'adjust' then case when a.con_serie then to_jsonb(array(select n from unnest(s) n order by n)) else to_jsonb(p_cantidad) end end)
  returning * into m;
  if a.con_serie and p_tipo = 'adjust' then
    insert into movimiento_series(movimiento_id, serie_id, workspace_id) select m.id, x, p_workspace from unnest(faltan || vuelven) x;
  elsif a.con_serie then perform series_mover(m, s);
  end if;
  return m.id;
end $$;

create or replace function public.material_mover(p_workspace uuid, p_clave uuid, p_tipo text, p_articulo uuid, p_cantidad numeric, p_vendor uuid default null, p_cuadrilla uuid default null,
  p_orden uuid default null, p_referencia text default null, p_notas text default null, p_fecha timestamptz default now(), p_almacen uuid default null, p_series text[] default null) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare m inventory_stock_movements; ya inventory_stock_movements; articulo inventory_items; c cuadrillas; s text[];
begin
  if not coalesce(permiso_interno(p_workspace, 'inventory', 'write'), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_tipo is null or p_tipo not in ('entrega', 'devolucion') or p_clave is null then raise exception 'Movimiento no válido' using errcode = '23514'; end if;
  if p_fecha is null or p_fecha > now() + interval '5 minutes' then raise exception 'La fecha no puede estar en el futuro' using errcode = '23514'; end if;
  -- El bloqueo del artículo ordena los movimientos simultáneos.
  select * into articulo from inventory_items where id = p_articulo and workspace_id = p_workspace for update;
  if not found then raise exception 'El artículo no está disponible' using errcode = '23514'; end if;
  s := series_limpias(articulo, p_series);
  if articulo.con_serie then
    if p_almacen is null then raise exception 'Elige un almacén' using errcode = '23514'; end if;
    if cardinality(s) = 0 then raise exception 'Indica los números de serie' using errcode = '23514'; end if;
    p_cantidad := cardinality(s);
  end if;
  if p_cantidad is null or p_cantidad <= 0 or p_cantidad <> round(p_cantidad, 3) then raise exception 'La cantidad tiene que ser mayor que cero, con tres decimales como mucho' using errcode = '23514'; end if;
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
    if (ya.movement_type, ya.inventory_item_id, ya.quantity, ya.vendor_id, ya.cuadrilla_id, ya.almacen_id) is distinct from (p_tipo, p_articulo, p_cantidad, p_vendor, p_cuadrilla, p_almacen)
      -- Misma cantidad no basta: tienen que ser las mismas unidades.
      or articulo.con_serie and series_de(ya.id) is distinct from array(select n from unnest(s) n order by n) then
      raise exception 'Ya se registró otro movimiento con esa clave' using errcode = '23514';
    end if;
    return ya.id;
  end if;
  perform almacen_valido(p_workspace, p_almacen, p_tipo = 'devolucion'), material_orden_valida(m, p_orden);
  if p_tipo = 'devolucion' and p_cantidad > (select coalesce(sum(cantidad), 0) from material_saldos
    where workspace_id = p_workspace and inventory_item_id = p_articulo and vendor_id is not distinct from p_vendor and cuadrilla_id is not distinct from p_cuadrilla) then
    raise exception 'No tiene tanto en su poder' using errcode = '23514';
  end if;
  insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, unit_cost, vendor_id, cuadrilla_id, work_order_id, referencia, clave, notes, occurred_at, created_by, almacen_id)
  values (p_workspace, p_articulo, p_tipo, p_cantidad, articulo.unit_cost, p_vendor, p_cuadrilla, p_orden, nullif(btrim(p_referencia), ''), p_clave, nullif(btrim(p_notas), ''), p_fecha, auth.uid(), p_almacen)
  returning * into m;
  if articulo.con_serie then perform series_mover(m, s); end if;
  return m.id;
end $$;
