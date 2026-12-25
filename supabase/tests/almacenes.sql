-- MR-043. Datos inventados. Todo se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('cccccccc-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'mat' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 2) n;
insert into public.users(id, email) select pg_temp.u(n), 'mat' || n || '@example.com' from generate_series(1, 2) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id) select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id
  from (values (1, 'project_manager', 'Almacén'), (2, 'field_technician', 'Técnico')) v(n, r, p) join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p
  on conflict (workspace_id, user_id) do update set role = excluded.role, role_template_id = excluded.role_template_id;
insert into projects(id, workspace_id, name) values (pg_temp.u(11), pg_temp.u(10), 'P');
insert into vendors(id, workspace_id, company_name) values (pg_temp.u(12), pg_temp.u(10), 'Contrata A'), (pg_temp.u(13), pg_temp.u(10), 'Contrata B');
insert into cuadrillas(id, workspace_id, nombre, vendor_id) values (pg_temp.u(20), pg_temp.u(10), 'Propia', null), (pg_temp.u(21), pg_temp.u(10), 'De A', pg_temp.u(12));
insert into work_orders(id, workspace_id, project_id, title, vendor_id) values (pg_temp.u(30), pg_temp.u(10), pg_temp.u(11), 'De A', pg_temp.u(12)), (pg_temp.u(31), pg_temp.u(10), pg_temp.u(11), 'De B', pg_temp.u(13));
insert into inventory_items(id, workspace_id, name, con_serie) values (pg_temp.u(40), pg_temp.u(10), 'Cable', false), (pg_temp.u(41), pg_temp.u(10), 'ONT', true);
-- Ejecuta como esa persona y conserva el cambio. Devuelve filas, «denegado» o «rechazado».
create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r bigint;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'email', 'mat' || n || '@example.com')::text, true);
  set local role authenticated;
  if orden ~* '^select' then execute format('select count(*) from (%s) s', orden) into r; else execute orden; get diagnostics r = row_count; end if;
  reset role; return r::text;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation or unique_violation or foreign_key_violation then reset role; return 'rechazado';
end $$;
create function pg_temp.mover(clave int, tipo text, cantidad numeric, almacen int, destino int default null, notas text default null, quien int default 1) returns text language sql as $$
  select pg_temp.como(quien, format('select almacen_mover(pg_temp.u(10), pg_temp.u(%s), %L, pg_temp.u(40), pg_temp.u(%L::int), %L, pg_temp.u(%L::int), null, null, %L)', clave, tipo, almacen, cantidad, destino, notas)) $$;
create function pg_temp.serie(clave int, tipo text, series text, almacen int, destino int default null, notas text default null) returns text language sql as $$
  select pg_temp.como(1, format('select almacen_mover(pg_temp.u(10), pg_temp.u(%s), %L, pg_temp.u(41), pg_temp.u(%L::int), null, pg_temp.u(%L::int), %L, null, %L)', clave, tipo, almacen, destino, series, notas)) $$;
create function pg_temp.entrega(clave int, tipo text, articulo int, cantidad numeric, almacen int, series text default null, vendor int default 12) returns text language sql as $$
  select pg_temp.como(1, format('select material_mover(pg_temp.u(10), pg_temp.u(%s), %L, pg_temp.u(%s), %L, pg_temp.u(%s), p_almacen => pg_temp.u(%L::int), p_series => %L)', clave, tipo, articulo, cantidad, vendor, almacen, series)) $$;
-- total / central / furgoneta / sin ubicar
create function pg_temp.saldos(articulo int default 40) returns text language sql as $$
  select concat_ws('/', on_hand_qty::float, (select coalesce(sum(cantidad), 0)::float from almacen_existencias e where e.inventory_item_id = i.id and almacen_id = pg_temp.u(50)),
    (select coalesce(sum(cantidad), 0)::float from almacen_existencias e where e.inventory_item_id = i.id and almacen_id = pg_temp.u(51)),
    (select coalesce(sum(cantidad), 0)::float from almacen_existencias e where e.inventory_item_id = i.id and almacen_id is null)) from inventory_items i where id = pg_temp.u(articulo) $$;
create function pg_temp.donde(n text) returns text language sql as $$
  select coalesce((select nombre from almacenes where id = almacen_id), (select company_name from vendors where id = vendor_id), 'baja') from material_series where numero = n $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.igual('crear almacenes', '2', pg_temp.como(1, $$insert into almacenes(id, workspace_id, nombre, clase, cuadrilla_id) values (pg_temp.u(50), pg_temp.u(10), 'Central', 'almacen', null), (pg_temp.u(51), pg_temp.u(10), 'Furgoneta 1', 'furgoneta', pg_temp.u(20))$$));
select pg_temp.igual('un técnico no los crea', 'denegado', pg_temp.como(2, $$insert into almacenes(workspace_id, nombre) values (pg_temp.u(10), 'X')$$));
select pg_temp.igual('pero los ve', '2', pg_temp.como(2, 'select 1 from almacenes'));
select pg_temp.igual('nombre repetido', 'rechazado', pg_temp.como(1, $$insert into almacenes(workspace_id, nombre) values (pg_temp.u(10), ' central')$$));

-- Cantidades
select pg_temp.igual('entrada', '1', pg_temp.mover(101, 'receive', 100, 50));
select pg_temp.igual('repetir el envío', '1', pg_temp.mover(101, 'receive', 100, 50));
select pg_temp.igual('entra una vez', '100/100/0/0', pg_temp.saldos());
select pg_temp.igual('la misma clave con otra cantidad', 'rechazado', pg_temp.mover(101, 'receive', 99, 50));
select pg_temp.igual('entrada sin almacén', 'rechazado', pg_temp.mover(102, 'receive', 1, null));
select pg_temp.igual('entrada de cero', 'rechazado', pg_temp.mover(102, 'receive', 0, 50));
select pg_temp.igual('un técnico no da entradas', 'denegado', pg_temp.mover(102, 'receive', 1, 50, quien => 2));
select pg_temp.igual('traslado', '1', pg_temp.mover(103, 'traslado', 30.5, 50, 51));
select pg_temp.igual('no cambia el total', '100/69.5/30.5/0', pg_temp.saldos());
select pg_temp.igual('más de lo que hay en ese almacén', 'rechazado', pg_temp.mover(104, 'traslado', 31, 51, 50));
select pg_temp.igual('al mismo almacén', 'rechazado', pg_temp.mover(104, 'traslado', 1, 50, 50));
select pg_temp.igual('entregar más de lo que hay en la furgoneta', 'rechazado', pg_temp.entrega(105, 'entrega', 40, 31, 51));
select pg_temp.igual('entregar de la furgoneta', '1', pg_temp.entrega(105, 'entrega', 40, 10.5, 51));
select pg_temp.igual('devolver al central', '1', pg_temp.entrega(106, 'devolucion', 40, 5, 50));
select pg_temp.igual('saldos tras entregar y devolver', '94.5/74.5/20/0', pg_temp.saldos());
select pg_temp.igual('recuento que no cuadra, sin explicar', 'rechazado', pg_temp.mover(107, 'adjust', 70, 50));
select pg_temp.igual('explicado', '1', pg_temp.mover(107, 'adjust', 70, 50, notas => 'Merma'));
select pg_temp.igual('repetido no vuelve a restar', '1', pg_temp.mover(107, 'adjust', 70, 50, notas => 'Merma'));
select pg_temp.igual('la misma clave con otro recuento', 'rechazado', pg_temp.mover(107, 'adjust', 69, 50, notas => 'Merma'));
select pg_temp.igual('recuento que cuadra', '1', pg_temp.mover(108, 'adjust', 20, 51));
select pg_temp.igual('queda lo contado', '90/70/20/0', pg_temp.saldos());
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity) values (pg_temp.u(10), pg_temp.u(40), 'receive', 7);
select pg_temp.igual('ubicar lo que no lo estaba', '1', pg_temp.mover(109, 'traslado', 7, null, 50));
select pg_temp.igual('ya está ubicado', '97/77/20/0', pg_temp.saldos());

-- Números de serie
select pg_temp.igual('entrada con series', '1', pg_temp.serie(201, 'receive', '{a1," A2 ",a3,A3}', 50));
select pg_temp.igual('una unidad por serie', '3/3/0/0', pg_temp.saldos(41));
select pg_temp.igual('repetir con las mismas series', '1', pg_temp.serie(201, 'receive', '{A3,a2,A1}', 50));
select pg_temp.igual('la misma clave con otras series en la entrada', 'rechazado', pg_temp.serie(201, 'receive', '{B1,B2,B3}', 50));
select pg_temp.igual('serie repetida', 'rechazado', pg_temp.serie(202, 'receive', '{A1}', 50));
select pg_temp.igual('sin series', 'rechazado', pg_temp.serie(202, 'receive', '{}', 50));
select pg_temp.igual('trasladar una', '1', pg_temp.serie(203, 'traslado', '{A1}', 50, 51));
select pg_temp.igual('la misma clave con otra serie en el traslado', 'rechazado', pg_temp.serie(203, 'traslado', '{A2}', 50, 51));
select pg_temp.igual('no desde donde no está', 'rechazado', pg_temp.serie(204, 'traslado', '{A1}', 50, 51));
select pg_temp.igual('entregar otra', '1', pg_temp.entrega(205, 'entrega', 41, null, 50, '{A2}'));
select pg_temp.igual('repetir la entrega', '1', pg_temp.entrega(205, 'entrega', 41, null, 50, '{A2}'));
select pg_temp.igual('la misma clave con otra serie en la entrega', 'rechazado', pg_temp.entrega(205, 'entrega', 41, null, 50, '{A3}'));
select pg_temp.igual('la contrata no la tiene dos veces', 'rechazado', pg_temp.entrega(206, 'entrega', 41, null, 50, '{A2}'));
select pg_temp.igual('otra contrata no la devuelve', 'rechazado', pg_temp.entrega(206, 'devolucion', 41, null, 50, '{A2}', 13));
select pg_temp.igual('dónde está cada una', 'Furgoneta 1/Contrata A/Central', concat_ws('/', pg_temp.donde('A1'), pg_temp.donde('A2'), pg_temp.donde('A3')));
select pg_temp.igual('la entregada no aparece en un recuento', 'rechazado', pg_temp.serie(207, 'adjust', '{A2,A3}', 50, notas => 'x'));
select pg_temp.igual('recuento sin A3', '1', pg_temp.serie(207, 'adjust', '{}', 50, notas => 'No aparece'));
select pg_temp.igual('repetir el recuento', '1', pg_temp.serie(207, 'adjust', '{}', 50, notas => 'No aparece'));
select pg_temp.igual('la misma clave con otras series en el recuento', 'rechazado', pg_temp.serie(207, 'adjust', '{A3}', 50, notas => 'No aparece'));
select pg_temp.igual('se da de baja', 'baja 1/0/1/0', pg_temp.donde('A3') || ' ' || pg_temp.saldos(41));
select pg_temp.igual('y vuelve si aparece', '1', pg_temp.serie(208, 'adjust', '{A3}', 50, notas => 'Apareció'));
select pg_temp.igual('devolver la entregada', '1', pg_temp.entrega(209, 'devolucion', 41, null, 51, '{A2}'));
select pg_temp.igual('todas en su sitio', 'Furgoneta 1/Furgoneta 1/Central 3/1/2/0', concat_ws('/', pg_temp.donde('A1'), pg_temp.donde('A2'), pg_temp.donde('A3')) || ' ' || pg_temp.saldos(41));
select pg_temp.igual('historial de A2', '3', (select count(*)::text from movimiento_series join material_series s on s.id = serie_id where numero = 'A2'));
select pg_temp.igual('series en un artículo sin serie', 'rechazado', pg_temp.entrega(210, 'entrega', 40, 1, 50, '{Z}'));

-- Nadie rodea las reglas
select pg_temp.igual('movimiento a mano', 'denegado', pg_temp.como(1, $$insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity) values (pg_temp.u(10), pg_temp.u(40), 'receive', 1)$$));
select pg_temp.igual('existencias a mano', 'denegado', pg_temp.como(1, 'update inventory_items set on_hand_qty = 5'));
select pg_temp.igual('artículo nuevo con existencias', 'denegado', pg_temp.como(1, $$insert into inventory_items(workspace_id, name, on_hand_qty) values (pg_temp.u(10), 'Y', 5)$$));
select pg_temp.igual('editar el artículo sí', '2', pg_temp.como(1, 'update inventory_items set reorder_point = 5'));
select pg_temp.igual('quitar la serie con movimientos', 'rechazado', pg_temp.como(1, 'update inventory_items set con_serie = false where con_serie'));
select pg_temp.igual('mover una serie a mano', 'denegado', pg_temp.como(1, 'update material_series set almacen_id = null'));
select pg_temp.igual('borrar un almacén usado', 'rechazado', pg_temp.como(1, 'delete from almacenes'));
select pg_temp.igual('desactivarlo', '1', pg_temp.como(1, 'update almacenes set activo = false where id = pg_temp.u(51)'));
select pg_temp.igual('no recibe', 'rechazado', pg_temp.mover(301, 'receive', 1, 51));
select pg_temp.igual('pero se vacía', '1', pg_temp.mover(302, 'traslado', 20, 51, 50));
delete from workspaces where id = pg_temp.u(10);
select pg_temp.igual('la empresa se puede eliminar entera', '0', (select count(*)::text from almacenes where workspace_id = pg_temp.u(10)));
rollback;
\echo Almacenes: correcto
