-- MR-028. Datos inventados. Todo se deshace al terminar.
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
insert into inventory_items(id, workspace_id, name) values (pg_temp.u(40), pg_temp.u(10), 'Cable');
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity) values (pg_temp.u(10), pg_temp.u(40), 'receive', 100), (pg_temp.u(10), pg_temp.u(40), 'issue', 10), (pg_temp.u(10), pg_temp.u(40), 'return', 10);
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
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.mover(clave int, tipo text, cantidad numeric, vendor int default null, cuadrilla int default null, orden int default null) returns text language sql as $$
  select pg_temp.como(1, format('select material_mover(pg_temp.u(10), pg_temp.u(%s), %L, pg_temp.u(40), %s, pg_temp.u(%L::int), pg_temp.u(%L::int), pg_temp.u(%L::int))', clave, tipo, cantidad, vendor, cuadrilla, orden)) $$;
-- almacén / en poder de A / de la cuadrilla de A / de la propia
create function pg_temp.saldos() returns text language sql as $$
  select concat_ws('/', on_hand_qty::float, (select coalesce(sum(cantidad), 0)::float from material_saldos where vendor_id = pg_temp.u(12) and cuadrilla_id is null),
    (select coalesce(sum(cantidad), 0)::float from material_saldos where cuadrilla_id = pg_temp.u(21)), (select coalesce(sum(cantidad), 0)::float from material_saldos where cuadrilla_id = pg_temp.u(20))) from inventory_items where id = pg_temp.u(40) $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.igual('los movimientos de siempre siguen cuadrando', '100/0/0/0', pg_temp.saldos());
select pg_temp.igual('entrega sin orden', '1', pg_temp.mover(101, 'entrega', 40, 12));
select pg_temp.igual('sale del almacén y queda en A', '60/40/0/0', pg_temp.saldos());
select pg_temp.igual('repetir el envío', '1', pg_temp.mover(101, 'entrega', 40, 12));
select pg_temp.igual('no repite la salida', '60/40/0/0', pg_temp.saldos());
select pg_temp.igual('la misma clave con otra cantidad', 'rechazado', pg_temp.mover(101, 'entrega', 41, 12));
select pg_temp.igual('no se entrega más de lo que hay', 'rechazado', pg_temp.mover(102, 'entrega', 60.001, 12));
select pg_temp.igual('no se devuelve más de lo que se tiene', 'rechazado', pg_temp.mover(103, 'devolucion', 41, 12));
select pg_temp.igual('ni lo que tiene otro', 'rechazado', pg_temp.mover(104, 'devolucion', 1, 13));
select pg_temp.igual('devolución parcial', '1', pg_temp.mover(105, 'devolucion', 15.5, 12));
select pg_temp.igual('saldo tras devolver', '75.5/24.5/0/0', pg_temp.saldos());
select pg_temp.igual('a cuadrillas', '1/1', pg_temp.mover(106, 'entrega', 10, null, 21) || '/' || pg_temp.mover(107, 'entrega', 5, null, 20));
select pg_temp.igual('cada saldo aparte', '60.5/24.5/10/5', pg_temp.saldos());
select pg_temp.igual('cuadrilla de otra contrata', 'rechazado', pg_temp.mover(108, 'entrega', 1, 13, 21));
select pg_temp.igual('sin destinatario', 'rechazado', pg_temp.mover(109, 'entrega', 1));
select pg_temp.igual('cantidad cero', 'rechazado', pg_temp.mover(110, 'entrega', 0, 12));

-- Vincular después
create function pg_temp.vincular(quien int, orden int) returns text language sql as $$ select pg_temp.como(quien, format('select material_vincular(id, pg_temp.u(%s)) from inventory_stock_movements where clave = pg_temp.u(101)', orden)) $$;
grant execute on all functions in schema pg_temp to authenticated;
select pg_temp.igual('vincular a la orden de A', '1', pg_temp.vincular(1, 30));
select pg_temp.igual('no mueve material', '60.5/24.5/10/5', pg_temp.saldos());
select pg_temp.igual('queda anotado con autor', '1', (select count(*)::text from settings_audit_events where target_type = 'inventory_stock_movements' and actor_user_id = pg_temp.u(1)));
select pg_temp.igual('no a la orden de B', 'rechazado', pg_temp.vincular(1, 31));
select pg_temp.igual('un técnico no vincula', 'denegado', pg_temp.vincular(2, 30));

-- Nadie rodea las reglas
select pg_temp.igual('alta directa', 'denegado', pg_temp.como(1, $$insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, vendor_id, clave) values (pg_temp.u(10), pg_temp.u(40), 'entrega', 1, pg_temp.u(12), gen_random_uuid())$$));
select pg_temp.igual('cambiar la cantidad', 'rechazado', pg_temp.como(1, $$update inventory_stock_movements set quantity = 1 where movement_type = 'entrega'$$));
select pg_temp.igual('vincular a mano', 'denegado', pg_temp.como(1, $$update inventory_stock_movements set work_order_id = null where clave = pg_temp.u(101)$$));
select pg_temp.igual('borrar', 'rechazado', pg_temp.como(1, $$delete from inventory_stock_movements where movement_type = 'entrega'$$));
select pg_temp.igual('borrar el artículo', 'rechazado', pg_temp.como(1, 'delete from inventory_items where id = pg_temp.u(40)'));
select pg_temp.igual('un técnico no entrega', 'denegado', pg_temp.como(2, 'select material_mover(pg_temp.u(10), pg_temp.u(120), ''entrega'', pg_temp.u(40), 1, pg_temp.u(12))'));
select pg_temp.igual('todo sigue igual', '60.5/24.5/10/5', pg_temp.saldos());
delete from workspaces where id = pg_temp.u(10);
select pg_temp.igual('la empresa se puede eliminar entera', '0', (select count(*)::text from inventory_stock_movements where workspace_id = pg_temp.u(10)));
rollback;
\echo Material entregado: correcto
