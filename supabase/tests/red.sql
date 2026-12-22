-- MR-038: importación revisable, trazados y afectación por topología. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('dddddddd-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 y 3 son técnicos; 4 es contacto de la contrata A.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'asig' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 4) n;
insert into public.users(id, email) select pg_temp.u(n), 'asig' || n || '@example.com' from generate_series(1, 4) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'field_technician', 'Técnico'), (3, 'field_technician', 'Técnico'), (4, 'vendor', 'Contrata')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;
insert into projects(id, workspace_id, name) values (pg_temp.u(11), pg_temp.u(10), 'P');
insert into vendors(id, workspace_id, company_name) values (pg_temp.u(12), pg_temp.u(10), 'Contrata A'), (pg_temp.u(13), pg_temp.u(10), 'Contrata B');
insert into vendor_contacts(vendor_id, name, email, user_id) values (pg_temp.u(12), 'Contacto', 'asig4@example.com', pg_temp.u(4));

-- Ejecuta como esa persona y conserva el cambio. Devuelve filas, «denegado» o «rechazado».
create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r bigint;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'email', 'asig' || n || '@example.com')::text, true);
  set local role authenticated;
  if orden ~* '^select' then execute format('select count(*) from (%s) s', orden) into r; else execute orden; get diagnostics r = row_count; end if;
  reset role; return r::text;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation or unique_violation or foreign_key_violation then reset role; return 'rechazado';
end $$;
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.hist(n int) returns text language sql as $$ select string_agg(estado, ',' order by asignada_en) from orden_asignaciones where work_order_id = pg_temp.u(n) $$;
create function pg_temp.avisos(n int, t text) returns text language sql as $$ select count(*)::text from notifications where user_id = pg_temp.u(n) and type = t $$;
create function pg_temp.importa(n int, filas text, aplicar boolean) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  select string_agg(x->>'accion' || coalesce(':' || (x->>'mensaje'), ''), ' | ' order by (x->>'linea')::int) into r from jsonb_array_elements(activos_importar(pg_temp.u(10), filas::jsonb, aplicar)) x;
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
end $$;
create function pg_temp.activos() returns text language sql as $$ select count(*)::text from activos_red where workspace_id = pg_temp.u(10) $$;
create function pg_temp.aislados(c text) returns text language sql as $$
  select coalesce(string_agg(a.codigo, ',' order by a.codigo), 'nada') from activos_red f cross join lateral activo_afectacion(f.id) x join activos_red a on a.id = x.activo_id where f.workspace_id = pg_temp.u(10) and f.codigo = c $$;

insert into zonas(id, workspace_id, nombre, nivel) values (pg_temp.u(19), pg_temp.u(10), 'Com', 'comunidad');
insert into zonas(id, workspace_id, nombre, nivel, superior_id) values (pg_temp.u(20), pg_temp.u(10), 'Norte', 'provincia', pg_temp.u(19));
insert into zonas(id, workspace_id, nombre, nivel, superior_id) values (pg_temp.u(21), pg_temp.u(10), 'Centro', 'localidad', pg_temp.u(20));
-- Una cabecera A alimenta B y D; C cuelga de B. El anillo A-B-D tiene dos caminos.
create temp table red as select '[
 {"codigo":"A","nombre":"Central","clase":"nodo","tipo":"ftth","cabecera":true,"latitud":40.1,"longitud":-3.1,"zona":"centro"},
 {"codigo":"B","nombre":"Nodo B","clase":"nodo","tipo":"FTTH","latitud":40.2,"longitud":-3.2,"zona":"Com/Norte/Centro"},
 {"codigo":"C","nombre":"Nodo C","clase":"nodo","tipo":"FTTH"},{"codigo":"D","nombre":"Nodo D","clase":"nodo","tipo":"FTTH"},
 {"codigo":"T-AB","nombre":"A-B","clase":"tramo","tipo":"FTTH","origen":"A","destino":"b","trazado":[[40.1,-3.1],[40.15,-3.15],[40.2,-3.2]],"precision_m":5},
 {"codigo":"T-AD","nombre":"A-D","clase":"tramo","tipo":"FTTH","origen":"A","destino":"D"},{"codigo":"T-DB","nombre":"D-B","clase":"tramo","tipo":"FTTH","origen":"D","destino":"B"},
 {"codigo":"T-BC","nombre":"B-C","clase":"tramo","tipo":"FTTH","origen":"B","destino":"C"},
 {"codigo":"CTO-1","nombre":"Caja 1","clase":"elemento","tipo":"FTTH","situado_en":"C"}]'::text as filas;
grant select on red to authenticated;
select pg_temp.igual('un técnico no importa', 'denegado', pg_temp.importa(2, filas, true)) from red;
select pg_temp.igual('la vista previa anuncia nueve altas', 'nuevo | nuevo | nuevo | nuevo | nuevo | nuevo | nuevo | nuevo | nuevo', pg_temp.importa(1, filas, false)) from red;
select pg_temp.igual('la vista previa no guarda nada', '0', pg_temp.activos());
select pg_temp.importa(1, filas, true) from red;
select pg_temp.igual('importar guarda los nueve', '9', pg_temp.activos());
select pg_temp.igual('repetir el fichero no cambia nada', 'igual | igual | igual | igual | igual | igual | igual | igual | igual', pg_temp.importa(1, filas, true)) from red;
select pg_temp.igual('una fila mala detiene todo', 'nuevo | error:No existe Z-9', pg_temp.importa(1, '[{"codigo":"E","nombre":"E","clase":"nodo","tipo":"FTTH"},{"codigo":"T-X","nombre":"X","clase":"tramo","tipo":"FTTH","origen":"A","destino":"Z-9"}]', true));
select pg_temp.igual('no entra ninguna de las dos', '9', pg_temp.activos());
select pg_temp.igual('explica cada error', 'error:Falta el código | error:Un activo nuevo necesita nombre, clase y tipo | error:La clase de un activo no se cambia | error:No hay un único tipo llamado «Cobre» | error:No existe la zona «Sur» | error:Faltan la latitud o la longitud | error:Hay un número o un valor mal escrito | error:El código está repetido en el fichero',
  pg_temp.importa(1, '[{"nombre":"x"},{"codigo":"N"},{"codigo":"A","clase":"tramo"},{"codigo":"B","tipo":"Cobre"},{"codigo":"C","zona":"Sur"},{"codigo":"D","latitud":"1"},{"codigo":"T-AB","precision_m":"poco"},{"codigo":"d"}]', false));
select pg_temp.igual('un trazado mal escrito se rechaza', 'error:El trazado tiene coordenadas no válidas', pg_temp.importa(1, '[{"codigo":"T-AB","trazado":[[40,-3],[95,0]]}]', false));
select pg_temp.igual('un extremo que no es nodo se rechaza', 'error:Los extremos de un tramo son nodos', pg_temp.importa(1, '[{"codigo":"T-AB","destino":"CTO-1"}]', false));
select pg_temp.igual('avisa de un posible duplicado', 'nuevo:Puede ser el mismo que A: está a menos de 15 metros', pg_temp.importa(1, '[{"codigo":"A2","nombre":"Otra","clase":"nodo","tipo":"FTTH","latitud":40.10001,"longitud":-3.10001}]', false));
select pg_temp.igual('un dato vacío no borra el que había', 'cambia', pg_temp.importa(1, '[{"codigo":"a","nombre":"Central A","zona":"","latitud":"","longitud":null}]', true));
select pg_temp.igual('conserva zona y posición', 'Central A 40.100000 Com/Norte/Centro', (select nombre || ' ' || latitud || ' ' || zona_ruta(zona_id) from activos_red where codigo = 'A' and workspace_id = pg_temp.u(10)));

select pg_temp.igual('un tramo del anillo tiene otro camino', 'nada', pg_temp.aislados('T-AB'));
select pg_temp.igual('un nodo aísla lo que cuelga de él', 'C,CTO-1', pg_temp.aislados('B'));
select pg_temp.igual('un tramo sin alternativa aísla su extremo', 'C,CTO-1', pg_temp.aislados('T-BC'));
select pg_temp.igual('la cabecera aísla todo', 'B,C,CTO-1,D', pg_temp.aislados('A'));
update activos_red set estado = 'fuera_de_servicio' where codigo = 'T-AD' and workspace_id = pg_temp.u(10);
select pg_temp.igual('sin el otro lado del anillo ya no hay alternativa', 'B,C,CTO-1,D', pg_temp.aislados('T-AB'));
select pg_temp.igual('una persona ajena no ve la afectación', '0', pg_temp.como(4, 'select a.* from activos_red r, lateral activo_afectacion(r.id) a'));
select pg_temp.igual('solo un tramo tiene trazado', 'rechazado', pg_temp.como(1, 'update activos_red set trazado = ''[[1,1],[2,2]]'' where codigo = ''A'''));
-- Datos propios de cada tipo
select pg_temp.igual('quien administra define los datos del tipo', '1', pg_temp.como(1, $$update tipos_infraestructura set atributos = '[{"clave":"fibras","texto":"Fibras","clase":"numero","obligatorio":true},{"clave":"cubierta","texto":"Cubierta","clase":"opcion","obligatorio":false,"opciones":["PKP","KP"]}]' where nombre = 'FTTH'$$));
select pg_temp.igual('un inventario no guarda fotos', 'rechazado', pg_temp.como(1, $$update tipos_infraestructura set atributos = '[{"clave":"f","texto":"F","clase":"foto","obligatorio":true}]' where nombre = 'FTTH'$$));
insert into tipos_infraestructura(id, workspace_id, superior_id, nombre, atributos) select pg_temp.u(90), workspace_id, id, 'CTO', '[{"clave":"puertos","texto":"Puertos","clase":"numero","obligatorio":false}]' from tipos_infraestructura where nombre = 'FTTH' and workspace_id = pg_temp.u(10);
select pg_temp.igual('el subtipo hereda', '1', pg_temp.como(1, $$update activos_red set tipo_id = pg_temp.u(90), atributos = '{"fibras": 48, "puertos": 16, "cubierta": "PKP", "inventado": 1}' where codigo = 'CTO-1'$$));
select pg_temp.igual('lo que no está definido no se guarda', '{"fibras": 48, "puertos": 16, "cubierta": "PKP"}', (select atributos::text from activos_red where codigo = 'CTO-1' and workspace_id = pg_temp.u(10)));
select pg_temp.igual('un número no admite texto', 'rechazado', pg_temp.como(1, $$update activos_red set atributos = '{"fibras": "muchas"}' where codigo = 'CTO-1'$$));
select pg_temp.igual('solo las opciones de la lista', 'rechazado', pg_temp.como(1, $$update activos_red set atributos = '{"cubierta": "Otra"}' where codigo = 'CTO-1'$$));
update activos_red set tipo_id = (select id from tipos_infraestructura where nombre = 'FTTH' and workspace_id = pg_temp.u(10)) where codigo = 'CTO-1' and workspace_id = pg_temp.u(10);
select pg_temp.igual('al cambiar de tipo quedan los comunes', '{"fibras": 48, "cubierta": "PKP"}', (select atributos::text from activos_red where codigo = 'CTO-1' and workspace_id = pg_temp.u(10)));
\echo 'red: correcto'
rollback;
