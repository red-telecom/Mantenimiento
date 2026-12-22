-- MR-043. Existencias por almacén y furgoneta, entradas, traslados, recuentos y números de serie.
-- on_hand_qty sigue siendo el total; el reparto por almacén sale de los movimientos. Sin almacén: «Sin ubicar».
create table public.almacenes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> ''),
  clase text not null default 'almacen' check (clase in ('almacen', 'furgoneta')),
  cuadrilla_id uuid,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  unique (workspace_id, id),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id),
  constraint cuadrilla_solo_en_furgoneta check (cuadrilla_id is null or clase = 'furgoneta')
);
create unique index almacenes_nombre on public.almacenes (workspace_id, lower(btrim(nombre)));

alter table public.inventory_items add column con_serie boolean not null default false;
alter table public.inventory_stock_movements
  add column almacen_id uuid, add column almacen_destino_id uuid,
  add foreign key (workspace_id, almacen_id) references public.almacenes(workspace_id, id),
  add foreign key (workspace_id, almacen_destino_id) references public.almacenes(workspace_id, id),
  add constraint movimiento_de_traslado check (case when movement_type = 'traslado'
    then quantity > 0 and almacen_destino_id is not null and almacen_id is distinct from almacen_destino_id else almacen_destino_id is null end);
create index movimientos_almacen on public.inventory_stock_movements (workspace_id, inventory_item_id, almacen_id);

-- Dónde está cada unidad: en un almacén, en poder de alguien o, si no consta ninguno, de baja por recuento.
create table public.material_series (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  inventory_item_id uuid not null references public.inventory_items(id) on delete cascade,
  numero text not null check (numero = upper(btrim(numero)) and numero <> ''),
  almacen_id uuid, vendor_id uuid references public.vendors(id), cuadrilla_id uuid,
  created_at timestamptz not null default now(),
  unique (workspace_id, inventory_item_id, numero),
  foreign key (workspace_id, almacen_id) references public.almacenes(workspace_id, id),
  foreign key (workspace_id, cuadrilla_id) references public.cuadrillas(workspace_id, id),
  check (almacen_id is null or num_nonnulls(vendor_id, cuadrilla_id) = 0)
);
create table public.movimiento_series (
  movimiento_id uuid not null references public.inventory_stock_movements(id) on delete cascade,
  serie_id uuid not null references public.material_series(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  primary key (movimiento_id, serie_id)
);
create index movimiento_series_serie on public.movimiento_series (serie_id);

create view public.almacen_existencias with (security_invoker = true) as
  select workspace_id, inventory_item_id, almacen_id, sum(cantidad) as cantidad from (
    select workspace_id, inventory_item_id, almacen_id, case when movement_type = 'traslado' then -quantity else signo_almacen(movement_type) * quantity end as cantidad
    from public.inventory_stock_movements
    union all
    select workspace_id, inventory_item_id, almacen_destino_id, quantity from public.inventory_stock_movements where movement_type = 'traslado') m
  group by workspace_id, inventory_item_id, almacen_id;

-- Ningún movimiento deja un almacén en negativo, venga de donde venga. Va después de trg_inv_sm_apply, que bloquea el artículo.
create function public.existencias_no_negativas() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if (select cantidad from almacen_existencias where workspace_id = new.workspace_id and inventory_item_id = new.inventory_item_id and almacen_id is not distinct from new.almacen_id) < 0 then
    raise exception 'No hay tanto en ese almacén' using errcode = '23514';
  end if;
  return null;
end $$;
create trigger zz_existencias after insert or update of quantity, almacen_id on public.inventory_stock_movements for each row execute function public.existencias_no_negativas();

-- Los movimientos solo entran por las funciones de abajo, y no se corrigen: se compensan con otro.
revoke insert, update, delete, truncate on public.inventory_stock_movements from anon, authenticated;
create or replace function public.movimiento_entrega_protegido() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if tg_op <> 'INSERT' and old.clave is not null then
    if tg_op = 'DELETE' then
      if exists (select 1 from workspaces where id = old.workspace_id) then
        raise exception 'Los movimientos de almacén no se borran' using errcode = '23503';
      end if;
    elsif to_jsonb(new) - 'work_order_id' <> to_jsonb(old) - 'work_order_id' then
      raise exception 'Los movimientos de almacén no se modifican' using errcode = '23514';
    end if;
  end if;
  return coalesce(new, old);
end $$;
-- La entrega a proyecto heredada creaba además un cargo a cliente y no decía quién recibía. La sustituye «Material entregado».
revoke execute on function public.inventory_issue_to_job(uuid, uuid, uuid, numeric, numeric, numeric, text, uuid, text, timestamptz, boolean),
  public.inventory_update_issue(uuid, numeric, numeric, numeric, text, text, boolean), public.inventory_reverse_issue(uuid),
  public.receive_document_po_line(uuid, text, numeric) from public, anon, authenticated;

-- Sin security definer a propósito: current_user distingue al cliente de las funciones de abajo.
create function public.articulo_protegido() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if current_user in ('authenticated', 'anon') and new.on_hand_qty is distinct from (case when tg_op = 'UPDATE' then old.on_hand_qty else 0 end) then
    raise exception 'Las existencias cambian con movimientos de almacén' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' and new.con_serie <> old.con_serie and exists (select 1 from inventory_stock_movements where inventory_item_id = new.id) then
    raise exception 'El artículo ya tiene movimientos: no se puede cambiar si lleva número de serie' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger articulo_protegido before insert or update on public.inventory_items for each row execute function public.articulo_protegido();

create function public.almacen_valido(p_workspace uuid, p_almacen uuid, p_entra boolean) returns void language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if p_almacen is not null and not exists (select 1 from almacenes where id = p_almacen and workspace_id = p_workspace and (activo or not p_entra)) then
    raise exception 'El almacén no está disponible' using errcode = '23514';
  end if;
end $$;

create function public.series_limpias(p_articulo public.inventory_items, p_series text[]) returns text[] language plpgsql immutable set search_path = public, pg_temp as $$
declare r text[];
begin
  select coalesce(array_agg(distinct upper(btrim(s))), '{}') into r from unnest(p_series) s where btrim(s) <> '';
  if not p_articulo.con_serie and cardinality(r) > 0 then raise exception 'Este artículo no lleva número de serie' using errcode = '23514'; end if;
  if cardinality(r) > 1000 then raise exception 'Demasiados números de serie: hazlo en varias veces' using errcode = '23514'; end if;
  return r;
end $$;

-- Cambia de sitio las unidades de un movimiento ya anotado. Falla si alguna no estaba donde dice el movimiento.
create function public.series_mover(m public.inventory_stock_movements, p_series text[]) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare movidas uuid[]; sobra text; vuelve boolean := m.movement_type = 'devolucion';
begin
  if m.movement_type = 'receive' then
    select string_agg(numero, ', ') into sobra from material_series where workspace_id = m.workspace_id and inventory_item_id = m.inventory_item_id and numero = any (p_series);
    if sobra is not null then raise exception 'Ya constan estos números de serie: %', sobra using errcode = '23514'; end if;
    with n as (insert into material_series(workspace_id, inventory_item_id, numero, almacen_id)
      select m.workspace_id, m.inventory_item_id, s, m.almacen_id from unnest(p_series) s returning id) select array_agg(id) into movidas from n;
  else
    with n as (update material_series set almacen_id = case m.movement_type when 'traslado' then m.almacen_destino_id when 'devolucion' then m.almacen_id end,
        vendor_id = case when m.movement_type = 'entrega' then m.vendor_id end, cuadrilla_id = case when m.movement_type = 'entrega' then m.cuadrilla_id end
      where workspace_id = m.workspace_id and inventory_item_id = m.inventory_item_id and numero = any (p_series)
        and case when vuelve then almacen_id is null and num_nonnulls(vendor_id, cuadrilla_id) > 0 and vendor_id is not distinct from m.vendor_id and cuadrilla_id is not distinct from m.cuadrilla_id
          else almacen_id = m.almacen_id end returning id, numero)
    select array_agg(id), (select string_agg(s, ', ') from unnest(p_series) s where s not in (select numero from n)) into movidas, sobra from n;
    if sobra is not null then raise exception 'Estos números de serie no están ahí: %', sobra using errcode = '23514'; end if;
  end if;
  insert into movimiento_series(movimiento_id, serie_id, workspace_id) select m.id, s, m.workspace_id from unnest(movidas) s;
end $$;

-- receive: entrada. traslado: de un almacén (o de «Sin ubicar») a otro. adjust: recuento; p_cantidad o p_series dicen lo que hay
-- de verdad y se anota la diferencia, aunque sea cero.
create function public.almacen_mover(p_workspace uuid, p_clave uuid, p_tipo text, p_articulo uuid, p_almacen uuid, p_cantidad numeric default null, p_destino uuid default null,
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
      or p_tipo <> 'adjust' and ya.quantity is distinct from cantidad_ then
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
  insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, unit_cost, almacen_id, almacen_destino_id, referencia, clave, notes, created_by)
  values (p_workspace, a.id, p_tipo, cantidad_, a.unit_cost, p_almacen, case when p_tipo = 'traslado' then p_destino end, nullif(btrim(p_referencia), ''), p_clave, nullif(btrim(p_notas), ''), auth.uid())
  returning * into m;
  if a.con_serie and p_tipo = 'adjust' then
    insert into movimiento_series(movimiento_id, serie_id, workspace_id) select m.id, x, p_workspace from unnest(faltan || vuelven) x;
  elsif a.con_serie then perform series_mover(m, s);
  end if;
  return m.id;
end $$;

drop function public.material_mover(uuid, uuid, text, uuid, numeric, uuid, uuid, uuid, text, text, timestamptz);
create function public.material_mover(p_workspace uuid, p_clave uuid, p_tipo text, p_articulo uuid, p_cantidad numeric, p_vendor uuid default null, p_cuadrilla uuid default null,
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
    if (ya.movement_type, ya.inventory_item_id, ya.quantity, ya.vendor_id, ya.cuadrilla_id, ya.almacen_id) is distinct from (p_tipo, p_articulo, p_cantidad, p_vendor, p_cuadrilla, p_almacen) then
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

create trigger auditoria after insert or update or delete on public.almacenes for each row execute function public.auditar_configuracion();
do $$ declare t text; f regprocedure; begin
  foreach t in array array['almacenes', 'material_series', 'movimiento_series'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy lectura on public.%I for select to authenticated using (public.permiso_interno(workspace_id, ''inventory'', ''read''))', t);
  end loop;
  foreach f in array array['public.existencias_no_negativas()', 'public.articulo_protegido()', 'public.almacen_valido(uuid, uuid, boolean)', 'public.series_limpias(public.inventory_items, text[])',
    'public.series_mover(public.inventory_stock_movements, text[])', 'public.almacen_mover(uuid, uuid, text, uuid, uuid, numeric, uuid, text[], text, text)',
    'public.material_mover(uuid, uuid, text, uuid, numeric, uuid, uuid, uuid, text, text, timestamptz, uuid, text[])']::regprocedure[] loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
    if f::text ~ '(almacen|material)_mover' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;
grant insert, update, delete on public.almacenes to authenticated;
create policy alta on public.almacenes for insert to authenticated with check (public.permiso_interno(workspace_id, 'inventory', 'write'));
create policy cambio on public.almacenes for update to authenticated using (public.permiso_interno(workspace_id, 'inventory', 'write')) with check (public.permiso_interno(workspace_id, 'inventory', 'write'));
create policy baja on public.almacenes for delete to authenticated using (public.permiso_interno(workspace_id, 'inventory', 'write'));
revoke all on public.almacen_existencias from public, anon, authenticated;
grant select on public.almacen_existencias to authenticated, service_role;
