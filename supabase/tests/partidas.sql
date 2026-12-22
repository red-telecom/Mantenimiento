-- MR-032 y MR-033: catálogos con versiones, carga revisable y equivalencias. Códigos y precios inventados. Se deshace al terminar.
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
create function pg_temp.valor(n int, consulta text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated; execute consulta into r; reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado'; when check_violation or unique_violation or exclusion_violation then reset role; return 'rechazado';
end $$;
grant execute on all functions in schema pg_temp to authenticated;
create temp table v(n int, id uuid); grant all on v to authenticated;
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values (pg_temp.u(20), pg_temp.u(10), 'comunidad', null, 'Norte'), (pg_temp.u(21), pg_temp.u(10), 'provincia', pg_temp.u(20), 'Norte 1');

-- Catálogos
select pg_temp.igual('se crean los dos catálogos', '2', pg_temp.como(1, format('insert into partida_catalogos(id, workspace_id, nombre, lado) values (%L, %L, ''Contrata sintética'', ''origen''), (%L, %L, ''Operador sintético'', ''destino'')', pg_temp.u(40), pg_temp.u(10), pg_temp.u(41), pg_temp.u(10))));
select pg_temp.igual('un técnico no los crea', 'denegado', pg_temp.como(2, format('insert into partida_catalogos(workspace_id, nombre, lado) values (%L, ''x'', ''origen'')', pg_temp.u(10))));
select pg_temp.como(1, format('insert into v select 1, catalogo_nueva_version(%L, ''2027-01-01'')', pg_temp.u(40))); select pg_temp.como(1, format('insert into v select 2, catalogo_nueva_version(%L, ''2027-01-01'')', pg_temp.u(41)));
create function pg_temp.carga(v_ int, filas text, aplica boolean) returns text language sql as $$
  select pg_temp.valor(1, format('select (select string_agg(coalesce(x->>''codigo'', ''?'') || '' '' || (x->>''resultado''), '', '' order by (x->>''fila'')::int) from jsonb_array_elements(r->''filas'') x) || '' | '' || (r->>''ausentes'') from partidas_importar(%L, %L, %L) r', (select id from v where n = v_), filas, aplica)) $$;
grant execute on all functions in schema pg_temp to authenticated;
select pg_temp.igual('la vista previa señala cada fila', 'A nueva, B error, B error, ? error, C error | []', pg_temp.carga(1, '[{"codigo":"A","descripcion":"Uno","unidad":"m","precio":"1.5"},{"codigo":"B","descripcion":"x","unidad":"ud"},{"codigo":"B","descripcion":"y","unidad":"ud"},{"descripcion":"z","unidad":"ud"},{"codigo":"C","descripcion":"c","unidad":"ud","precio":"1,5"}]', false));
select pg_temp.igual('la vista previa no guarda', '0', (select count(*)::text from partidas));
select pg_temp.igual('con errores no se carga nada', 'rechazado', pg_temp.carga(1, '[{"codigo":"A","descripcion":"Uno","unidad":"m"},{"codigo":"B","descripcion":"","unidad":"ud"}]', true));
select pg_temp.carga(1, '[{"codigo":"A","descripcion":"Uno","unidad":"m","precio":"1.5"},{"codigo":"B","descripcion":"Dos","unidad":"ud"},{"codigo":"C","descripcion":"Tres","unidad":"ud"},{"codigo":"D","descripcion":"Cuatro","unidad":"h"}]', true);
select pg_temp.igual('repetir no duplica y avisa de lo que falta', 'A igual, B cambia | ["C", "D"]', pg_temp.carga(1, '[{"codigo":"A","descripcion":"Uno","unidad":"m","precio":"1.5"},{"codigo":"B","descripcion":"Dos","unidad":"ud","precio":"2"}]', true));
select pg_temp.igual('lo ausente no se borra', '4', (select count(*)::text from partidas));
select pg_temp.carga(2, '[{"codigo":"X","descripcion":"Equis","unidad":"km"},{"codigo":"Y","descripcion":"I griega","unidad":"ud"},{"codigo":"Z","descripcion":"Zeta","unidad":"conjunto"}]', true);
select pg_temp.igual('se publica', '1', pg_temp.como(1, format('select catalogo_publicar(%L)', (select id from v where n = 1)))); select pg_temp.como(1, format('select catalogo_publicar(%L)', (select id from v where n = 2)));
select pg_temp.igual('publicado no se cambia', 'rechazado', pg_temp.como(1, 'update partidas set precio = 9 where codigo = ''A'''));
select pg_temp.igual('publicado no se borra', 'rechazado', pg_temp.como(1, format('delete from partida_versiones where id = %L', (select id from v where n = 1))));
select pg_temp.igual('los precios no los ve un técnico', '0', pg_temp.como(2, 'select 1 from partidas')); select pg_temp.igual('ni una contrata', '0', pg_temp.como(4, 'select 1 from partidas'));

-- Reglas: conjunto, desglose condicionado, simple con factor
select pg_temp.igual('origen y destino no se intercambian', 'rechazado', pg_temp.como(1, format('select equivalencia_nueva(%L, %L, ''2027-01-01'')', pg_temp.u(41), pg_temp.u(40))));
select pg_temp.como(1, format('insert into v select 3, equivalencia_nueva(%L, %L, ''2027-01-01'')', pg_temp.u(40), pg_temp.u(41)));
create function pg_temp.regla(o int, origen text, destino text, extra text default 'false, null, null, null') returns text language sql as $$
  select pg_temp.como(1, format('insert into equivalencia_reglas(workspace_id, equivalencia_id, orden, origen, destino, enteros, zona_id, minimo, maximo) values (%L, %L, %s, %L, %L, %s)', pg_temp.u(10), (select id from v where n = 3), o, origen, destino, extra)) $$;
select pg_temp.igual('una regla vacía se rechaza', 'rechazado', pg_temp.regla(1, '[]', '[{"codigo":"X","cantidad":1}]')); select pg_temp.igual('una cantidad cero se rechaza', 'rechazado', pg_temp.regla(1, '[{"codigo":"A","cantidad":0}]', '[{"codigo":"X","cantidad":1}]'));
select pg_temp.igual('agrupación', '1', pg_temp.regla(1, '[{"codigo":"B","cantidad":2},{"codigo":"C","cantidad":1}]', '[{"codigo":"Z","cantidad":1}]', 'true, null, null, null'));
select pg_temp.igual('desglose en una zona', '1', pg_temp.regla(2, '[{"codigo":"C","cantidad":1}]', '[{"codigo":"Y","cantidad":1},{"codigo":"X","cantidad":0.5}]', format('false, %L, null, null', pg_temp.u(20))));
select pg_temp.igual('conversión de unidad', '1', pg_temp.regla(3, '[{"codigo":"A","cantidad":1000}]', '[{"codigo":"X","cantidad":1}]')); select pg_temp.regla(4, '[{"codigo":"D","cantidad":1}]', '[{"codigo":"NO","cantidad":1}]');
select pg_temp.igual('no se publica con un código inexistente', 'rechazado', pg_temp.como(1, format('select equivalencia_publicar(%L)', (select id from v where n = 3))));
select pg_temp.igual('dice cuál falta', '4 destino NO', pg_temp.valor(1, format('select orden || '' '' || lado || '' '' || codigo from equivalencia_faltas(%L)', (select id from v where n = 3))));
select pg_temp.igual('se quita la regla', '1', pg_temp.como(1, 'delete from equivalencia_reglas where orden = 4'));
select pg_temp.igual('se publica la equivalencia', '1', pg_temp.como(1, format('select equivalencia_publicar(%L)', (select id from v where n = 3))));
select pg_temp.igual('publicada no se cambia', 'rechazado', pg_temp.como(1, 'delete from equivalencia_reglas where orden = 1'));

create function pg_temp.pasa(lineas text, extra text default '', dia text default '2027-02-01') returns text language sql as $$
  select pg_temp.valor(1, format('select coalesce((select string_agg(x->>''codigo'' || ''='' || (x->>''cantidad''), '' '' order by n) from jsonb_array_elements(r->''lineas'') with ordinality t(x, n)), ''-'') || '' | '' || coalesce((select string_agg(coalesce(x->>''codigo'', ''?'') || '':'' || (x->>''motivo'') || coalesce(''='' || (x->>''cantidad''), ''''), '' '' order by n) from jsonb_array_elements(r->''excepciones'') with ordinality t(x, n)), ''-'') from equivalencia_aplicar(%L, %L, %L%s) r',
    (select id from v where n = 3), lineas, dia, extra)) $$;
select pg_temp.igual('uno a uno con cambio de unidad', 'X=2.5 | -', pg_temp.pasa('[{"codigo":"A","unidad":"M","cantidad":2500}]'));
select pg_temp.igual('agrupa conjuntos completos y deja el resto', 'Z=2 | B:sin_regla=1 C:sin_regla=1', pg_temp.pasa('[{"codigo":"B","unidad":"ud","cantidad":5},{"codigo":"C","unidad":"ud","cantidad":3}]'));
select pg_temp.igual('en la zona, el resto se desglosa', 'Z=2 Y=1 X=0.5 | B:sin_regla=1', pg_temp.pasa('[{"codigo":"B","unidad":"ud","cantidad":5},{"codigo":"C","unidad":"ud","cantidad":3}]', format(', null, %L', pg_temp.u(21))));
select pg_temp.igual('sin equivalencia no se inventa', '- | D:sin_regla=4', pg_temp.pasa('[{"codigo":"D","unidad":"h","cantidad":4}]'));
select pg_temp.igual('cada error con su motivo', '- | Q:codigo_desconocido=1 A:unidad_distinta=1 A:cantidad_no_valida=-3 A:cantidad_no_valida', pg_temp.pasa('[{"codigo":"Q","unidad":"m","cantidad":1},{"codigo":"A","unidad":"km","cantidad":1},{"codigo":"A","unidad":"m","cantidad":-3},{"codigo":"A","unidad":"m"}]'));
select pg_temp.igual('conserva de qué líneas sale', '[{"linea": 7, "codigo": "A", "cantidad": 400}, {"linea": 9, "codigo": "A", "cantidad": 600}]', pg_temp.valor(1, format('select r->''lineas''->0->>''origen'' from equivalencia_aplicar(%L, ''[{"linea":7,"codigo":"A","unidad":"m","cantidad":400},{"linea":9,"codigo":"A","unidad":"m","cantidad":600}]'', ''2027-02-01'') r', (select id from v where n = 3))));
select pg_temp.igual('un tercio no deja resto falso', 'X=0.000333 | -', pg_temp.pasa('[{"codigo":"A","unidad":"m","cantidad":0.333333}]'));
select pg_temp.igual('fuera de vigencia se rechaza', 'rechazado', pg_temp.pasa('[]', '', '2026-12-31'));
select pg_temp.igual('un técnico no la aplica', 'denegado', pg_temp.valor(2, format('select equivalencia_aplicar(%L, ''[]'', ''2027-02-01'')', (select id from v where n = 3))));

-- Una versión nueva no cambia el resultado de la anterior
select pg_temp.como(1, format('insert into v select 4, equivalencia_nueva(%L, %L, ''2027-06-01'')', pg_temp.u(40), pg_temp.u(41)));
select pg_temp.como(1, format('update equivalencia_reglas set destino = ''[{"codigo":"Y","cantidad":7}]'' where orden = 3 and equivalencia_id = %L', (select id from v where n = 4)));
select pg_temp.igual('se publica la siguiente', '1', pg_temp.como(1, format('select equivalencia_publicar(%L)', (select id from v where n = 4))));
select pg_temp.igual('la anterior da lo mismo que antes', 'X=2.5 | -', pg_temp.pasa('[{"codigo":"A","unidad":"m","cantidad":2500}]'));
select pg_temp.igual('la anterior queda cerrada', '2027-05-31', (select vigente_hasta::text from equivalencias where id = (select id from v where n = 3)));
select pg_temp.igual('un borrador se descarta entero', '1', pg_temp.como(1, format('with x as (select catalogo_nueva_version(%L, ''2028-01-01'')) select * from x', pg_temp.u(40))));
select pg_temp.igual('con sus partidas', '1', pg_temp.como(1, 'delete from partida_versiones where publicada_en is null')); select pg_temp.igual('no queda ninguna suelta', '7', (select count(*)::text from partidas));
\echo 'partidas: correcto'
rollback;
