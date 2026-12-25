-- MR-031 y MR-045. Datos inventados. Todo se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('c0c0c0c0-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 almacén, 2 técnico de la cuadrilla, 3 técnico ajeno, 4 contacto de la contrata A, 5 oficina, 6 administra, 7 auditor
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'con' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 7) n;
insert into public.users(id, email) select pg_temp.u(n), 'con' || n || '@example.com' from generate_series(1, 7) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(6));
insert into workspace_members(workspace_id, user_id, role, role_template_id) select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id
  from (values (1, 'project_manager', 'Almacén'), (2, 'field_technician', 'Técnico'), (3, 'field_technician', 'Técnico'), (4, 'vendor', 'Contrata'),
    (5, 'project_manager', 'Oficina'), (6, 'admin', 'Administrador'), (7, 'project_manager', 'Auditor')) v(n, r, p) join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p
  on conflict (workspace_id, user_id) do update set role = excluded.role, role_template_id = excluded.role_template_id;
insert into projects(id, workspace_id, name) values (pg_temp.u(11), pg_temp.u(10), 'P');
insert into vendors(id, workspace_id, company_name) values (pg_temp.u(12), pg_temp.u(10), 'Contrata A'), (pg_temp.u(13), pg_temp.u(10), 'Contrata B');
insert into vendor_contacts(vendor_id, name, email, user_id) values (pg_temp.u(12), 'Contacto', 'con4@example.com', pg_temp.u(4));
insert into cuadrillas(id, workspace_id, nombre, vendor_id) values (pg_temp.u(20), pg_temp.u(10), 'De A', pg_temp.u(12)), (pg_temp.u(21), pg_temp.u(10), 'De B', pg_temp.u(13));
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(20), pg_temp.u(2));
insert into work_orders(id, workspace_id, project_id, title, vendor_id, cuadrilla_id, status) values
  (pg_temp.u(30), pg_temp.u(10), pg_temp.u(11), 'De A', pg_temp.u(12), pg_temp.u(20), 'issued'),
  (pg_temp.u(31), pg_temp.u(10), pg_temp.u(11), 'Sin contrata', null, null, 'issued'),
  (pg_temp.u(32), pg_temp.u(10), pg_temp.u(11), 'Cancelada', pg_temp.u(12), pg_temp.u(20), 'cancelled');
insert into almacenes(id, workspace_id, nombre) values (pg_temp.u(25), pg_temp.u(10), 'Central');
insert into inventory_items(id, workspace_id, name, con_serie) values (pg_temp.u(40), pg_temp.u(10), 'Cable', false), (pg_temp.u(41), pg_temp.u(10), 'Equipo', true);

create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r bigint;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'email', 'con' || n || '@example.com')::text, true);
  set local role authenticated;
  if orden ~* '^select' then execute format('select count(*) from (%s) s', orden) into r; else execute orden; get diagnostics r = row_count; end if;
  reset role; return r::text;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation or unique_violation or foreign_key_violation then reset role; return 'rechazado';
end $$;
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.consumir(quien int, clave int, orden int, origen text, cantidad text, cuadrilla int default 20, articulo int default 40, series text default null) returns text language sql as $$
  select pg_temp.como(quien, format('select material_consumir(pg_temp.u(10), pg_temp.u(%s), pg_temp.u(%s), %L, pg_temp.u(%s), %s, null, pg_temp.u(%L::int), %L::text[])',
    clave, orden, origen, articulo, coalesce(cantidad, 'null'), cuadrilla, series)) $$;
create function pg_temp.anular(quien int, envio int, de int, motivo text default 'Contado mal') returns text language plpgsql as $$
declare m uuid; begin
  select id into m from inventory_stock_movements where clave = pg_temp.u(de);
  return pg_temp.como(quien, format('select material_anular_consumo(pg_temp.u(%s), %L, %L)', envio, m, motivo));
end $$;
-- almacén / en poder de la cuadrilla
create function pg_temp.saldos() returns text language sql as $$
  select concat_ws('/', on_hand_qty::float, (select coalesce(sum(cantidad), 0)::float from material_saldos where cuadrilla_id = pg_temp.u(20) and inventory_item_id = pg_temp.u(40))) from inventory_items where id = pg_temp.u(40) $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.como(1, 'select almacen_mover(pg_temp.u(10), pg_temp.u(100), ''receive'', pg_temp.u(40), pg_temp.u(25), 100)');
select pg_temp.como(1, 'select material_mover(pg_temp.u(10), pg_temp.u(101), ''entrega'', pg_temp.u(40), 50, null, pg_temp.u(20), pg_temp.u(30), p_almacen => pg_temp.u(25))');
select pg_temp.igual('punto de partida', '50/50', pg_temp.saldos());

select pg_temp.igual('el técnico anota lo que gasta', '1', pg_temp.consumir(2, 110, 30, 'fibraport', '12.5'));
select pg_temp.igual('baja de su poder y no del almacén', '50/37.5', pg_temp.saldos());
select pg_temp.igual('reenviar no repite', '1', pg_temp.consumir(2, 110, 30, 'fibraport', '12.5'));
select pg_temp.igual('sigue igual', '50/37.5', pg_temp.saldos());
select pg_temp.igual('la misma clave con otra cantidad', 'rechazado', pg_temp.consumir(2, 110, 30, 'fibraport', '1'));
select pg_temp.igual('no gasta más de lo que tiene', 'rechazado', pg_temp.consumir(2, 111, 30, 'fibraport', '37.501'));
select pg_temp.igual('cantidad cero', 'rechazado', pg_temp.consumir(2, 111, 30, 'fibraport', '0'));
select pg_temp.igual('ni material de otra cuadrilla', 'rechazado', pg_temp.consumir(2, 111, 30, 'fibraport', '1', 21));
select pg_temp.igual('orden cancelada', 'rechazado', pg_temp.consumir(2, 111, 32, 'fibraport', '1'));
select pg_temp.igual('técnico ajeno a la orden', 'denegado', pg_temp.consumir(3, 111, 30, 'fibraport', '1'));
select pg_temp.igual('la contrata externa no', 'denegado', pg_temp.consumir(4, 111, 30, 'fibraport', '1'));
select pg_temp.igual('el auditor no', 'denegado', pg_temp.consumir(7, 111, 30, 'fibraport', '1'));
select pg_temp.igual('material propio de la contrata', '1', pg_temp.consumir(2, 112, 30, 'contrata', '80'));
select pg_temp.igual('no toca saldos', '50/37.5', pg_temp.saldos());
select pg_temp.igual('orden sin contrata: no hay material de contrata', 'rechazado', pg_temp.consumir(1, 113, 31, 'contrata', '1'));

-- Rectificación compensatoria
select pg_temp.igual('anular sin motivo', 'rechazado', pg_temp.anular(2, 120, 110, ' '));
select pg_temp.igual('un técnico ajeno no anula', 'denegado', pg_temp.anular(3, 120, 110));
select pg_temp.igual('quien lo anotó lo anula', '1', pg_temp.anular(2, 120, 110));
select pg_temp.igual('vuelve a su poder', '50/50', pg_temp.saldos());
select pg_temp.igual('reenviar la anulación', '1', pg_temp.anular(2, 120, 110));
select pg_temp.igual('no se anula dos veces', 'rechazado', pg_temp.anular(2, 121, 110));
select pg_temp.igual('el original se conserva', '2', (select count(*)::text from inventory_stock_movements where id in (select id from inventory_stock_movements where clave = pg_temp.u(110)) or clave = pg_temp.u(120)));
select pg_temp.igual('el consumo correcto se anota aparte', '1', pg_temp.consumir(5, 122, 30, 'fibraport', '20'));
select pg_temp.igual('saldo final', '50/30', pg_temp.saldos());
select pg_temp.igual('nadie lo edita', 'denegado', pg_temp.como(1, $$update inventory_stock_movements set quantity = 1 where movement_type = 'consumo'$$));
select pg_temp.igual('nadie lo borra', 'denegado', pg_temp.como(6, $$delete from inventory_stock_movements where movement_type = 'consumo'$$));
select pg_temp.igual('ni lo inventa a mano', 'denegado', pg_temp.como(6, $$insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity) values (pg_temp.u(10), pg_temp.u(40), 'consumo', 1)$$));

-- Con número de serie
select pg_temp.como(1, 'select almacen_mover(pg_temp.u(10), pg_temp.u(102), ''receive'', pg_temp.u(41), pg_temp.u(25), p_series => ''{S1,S2}'')');
select pg_temp.como(1, 'select material_mover(pg_temp.u(10), pg_temp.u(103), ''entrega'', pg_temp.u(41), null, null, pg_temp.u(20), p_almacen => pg_temp.u(25), p_series => ''{S1,S2}'')');
select pg_temp.igual('instalar un equipo', '1', pg_temp.consumir(2, 130, 30, 'fibraport', null, 20, 41, '{S1}'));
select pg_temp.igual('reenviar con las mismas unidades', '1', pg_temp.consumir(2, 130, 30, 'fibraport', null, 20, 41, '{s1}'));
select pg_temp.igual('la misma clave con otra unidad', 'rechazado', pg_temp.consumir(2, 130, 30, 'fibraport', null, 20, 41, '{S2}'));
select pg_temp.igual('el mismo equipo no dos veces', 'rechazado', pg_temp.consumir(2, 131, 30, 'fibraport', null, 20, 41, '{S1}'));
select pg_temp.igual('ni se devuelve', 'rechazado', pg_temp.como(1, 'select material_mover(pg_temp.u(10), pg_temp.u(132), ''devolucion'', pg_temp.u(41), null, null, pg_temp.u(20), p_almacen => pg_temp.u(25), p_series => ''{S1}'')'));
select pg_temp.igual('anulado, se puede devolver', '1/1', pg_temp.anular(2, 133, 130) || '/' || pg_temp.como(1, 'select material_mover(pg_temp.u(10), pg_temp.u(134), ''devolucion'', pg_temp.u(41), null, null, pg_temp.u(20), p_almacen => pg_temp.u(25), p_series => ''{S1}'')'));

-- Informes
create function pg_temp.informe(quien int, cual text, campo text default null) returns text language plpgsql as $$
declare r jsonb; begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(quien), 'role', 'authenticated')::text, true);
  set local role authenticated;
  r := informe(pg_temp.u(10), cual, current_date - 30, current_date + 1);
  reset role;
  if campo is null then return jsonb_array_length(r)::text; end if;
  return (select string_agg((x->>campo), '|') from jsonb_array_elements(r) x where x->>'articulo' = 'Cable' or x->>'articulo' is null);
exception when insufficient_privilege then reset role; return 'denegado';
end $$;
grant execute on all functions in schema pg_temp to authenticated;
select pg_temp.igual('entregado de la orden', '50', (pg_temp.informe(5, 'materiales', 'entregado')::numeric::float)::text);
select pg_temp.igual('consumido, sin lo anulado', '20', (pg_temp.informe(5, 'materiales', 'consumido')::numeric::float)::text);
select pg_temp.igual('material de la contrata aparte', '80', (pg_temp.informe(5, 'materiales', 'consumido_contrata')::numeric::float)::text);
select pg_temp.igual('entregado menos devuelto y consumido', '30', (pg_temp.informe(5, 'materiales', 'diferencia')::numeric::float)::text);
select pg_temp.igual('saldo conciliado', '30', (pg_temp.informe(1, 'saldos', 'saldo')::numeric::float)::text);
select pg_temp.igual('trabajos', '3', pg_temp.informe(5, 'trabajos'));
update work_orders set status = 'in_progress' where id = pg_temp.u(30);
update work_orders set status = 'completed', completed_at = now() where id = pg_temp.u(30);
select pg_temp.igual('calidad señala lo que falta', 'true', (pg_temp.informe(5, 'calidad', 'problema') like '%sin notas ni fotos%')::text);
select pg_temp.igual('y lo anulado', 'true', (pg_temp.informe(5, 'calidad', 'problema') like '%Consumo anulado: Contado mal%')::text);
select pg_temp.igual('la auditoría enseña las anulaciones', 'true', (pg_temp.informe(7, 'auditoria', 'accion') like '%anulacion%')::text);
select pg_temp.igual('oficina no ve la auditoría', 'denegado', pg_temp.informe(5, 'auditoria'));
select pg_temp.igual('un técnico no saca informes', 'denegado', pg_temp.informe(2, 'materiales'));
select pg_temp.igual('la contrata externa tampoco', 'denegado', pg_temp.informe(4, 'trabajos'));
select pg_temp.igual('anónimo tampoco', 'false', has_function_privilege('anon', 'public.informe(uuid,text,date,date,uuid,uuid)', 'execute')::text);
select pg_temp.igual('ni consume', 'false', has_function_privilege('anon', 'public.material_consumir(uuid,uuid,uuid,text,uuid,numeric,uuid,uuid,text[],text,timestamptz)', 'execute')::text);

-- El historial de auditoría no lo escribe cualquiera
create function pg_temp.auditar(quien int, objeto text, autor int default null) returns text language sql as $$
  select pg_temp.como(quien, format('insert into settings_audit_events(workspace_id, actor_user_id, target_type, target_id, event_type) values (pg_temp.u(10), pg_temp.u(%s), %L, ''x'', ''x'')', coalesce(autor, quien), objeto)) $$;
grant execute on all functions in schema pg_temp to authenticated;
select pg_temp.igual('quien administra anota sus cambios', '1/1/1', pg_temp.auditar(6, 'workspace') || '/' || pg_temp.auditar(6, 'workspace_member') || '/' || pg_temp.auditar(6, 'role_template'));
select pg_temp.igual('un técnico no escribe auditoría', 'denegado', pg_temp.auditar(2, 'workspace_member'));
select pg_temp.igual('oficina tampoco', 'denegado', pg_temp.auditar(5, 'workspace'));
select pg_temp.igual('ni el auditor', 'denegado', pg_temp.auditar(7, 'role_template'));
select pg_temp.igual('ni la contrata externa', 'denegado', pg_temp.auditar(4, 'workspace_member'));
select pg_temp.igual('ni quien administra inventa registros de otros objetos', 'denegado', pg_temp.auditar(6, 'inventory_stock_movements'));
select pg_temp.igual('ni en nombre de otra persona', 'denegado', pg_temp.auditar(6, 'workspace', 2));

delete from workspaces where id = pg_temp.u(10);
select pg_temp.igual('la empresa se puede eliminar entera', '0', (select count(*)::text from inventory_stock_movements where workspace_id = pg_temp.u(10)));
rollback;
\echo Consumo e informes: correcto
