-- MR-030: fichas técnicas por orden: qué se pide, borrador, entrega, devolución y bloqueo de cierre. Se deshace al terminar.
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

create function pg_temp.campo(n int, clave int, orden int, tipo text, datos jsonb, momento timestamptz default now()) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  r := campo_aplicar(pg_temp.u(clave), pg_temp.u(orden), tipo, datos, momento);
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation then reset role; return sqlerrm;
end $$;
create function pg_temp.estado(n int) returns text language sql as $$ select status from work_orders where id = pg_temp.u(n) $$;
create function pg_temp.foto(n int, orden int, clave int) returns text language sql as $$
  select pg_temp.como(n, format('insert into storage.objects(bucket_id, name) values (''ordenes'', %L)', pg_temp.u(10) || '/' || pg_temp.u(orden) || '/' || pg_temp.u(clave) || '.jpg')) $$;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
insert into cuadrillas(id, workspace_id, nombre) values (pg_temp.u(30), pg_temp.u(10), 'C1');
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(30), pg_temp.u(2)), (pg_temp.u(10), pg_temp.u(30), pg_temp.u(3));

create function pg_temp.ficha(n int, clave int, orden int, nom text, resp text, entregar bool, visto timestamptz default null) returns text language sql as $$
  select pg_temp.campo(n, clave, orden, 'ficha', jsonb_build_object('ficha', (select id from orden_fichas where work_order_id = pg_temp.u(orden) and nombre = nom), 'respuestas', resp::jsonb, 'entregar', entregar, 'visto', visto)) $$;
create function pg_temp.fichas(orden int) returns text language sql as $$ select coalesce(string_agg(nombre, ',' order by nombre), '') from orden_fichas where work_order_id = pg_temp.u(orden) $$;
create function pg_temp.define(nom text, tipo text, campos text) returns text language sql as $$
  select pg_temp.como(1, format('insert into fichas_tecnicas(workspace_id, nombre, tipo_id, campos) values (%L, %L, %L, %L)', pg_temp.u(10), nom, (select id from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = tipo), campos)) $$;

insert into tipos_infraestructura(workspace_id, nombre, superior_id) select workspace_id, 'Sub FTTH', id from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'FTTH';
insert into tipos_infraestructura(workspace_id, nombre) values (pg_temp.u(10), 'Otra');
select pg_temp.igual('sin datos no hay ficha', 'rechazado', pg_temp.define('X', null, '[]'));
select pg_temp.igual('un dato sin nombre', 'rechazado', pg_temp.define('X', null, '[{"clave":"a","texto":" ","clase":"texto","obligatorio":true}]'));
select pg_temp.igual('una clase inventada', 'rechazado', pg_temp.define('X', null, '[{"clave":"a","texto":"A","clase":"firma","obligatorio":true}]'));
select pg_temp.igual('límites cruzados', 'rechazado', pg_temp.define('X', null, '[{"clave":"a","texto":"A","clase":"numero","obligatorio":true,"minimo":5,"maximo":1}]'));
select pg_temp.igual('una sola opción', 'rechazado', pg_temp.define('X', null, '[{"clave":"a","texto":"A","clase":"opcion","obligatorio":true,"opciones":["x"]}]'));
select pg_temp.igual('claves repetidas', 'rechazado', pg_temp.define('X', null, '[{"clave":"a","texto":"A","clase":"texto","obligatorio":true},{"clave":"a","texto":"B","clase":"texto","obligatorio":true}]'));
select pg_temp.igual('la general', '1', pg_temp.define('General', null, '[{"clave":"ok","texto":"Zona limpia","clase":"si_no","obligatorio":true}]'));
select pg_temp.igual('la de FTTH', '1', pg_temp.define('Fibra', 'FTTH', '[{"clave":"pot","texto":"Potencia","clase":"numero","unidad":"dBm","minimo":-27,"maximo":-8,"obligatorio":true},{"clave":"con","texto":"Conector","clase":"opcion","opciones":["SC","LC"],"obligatorio":false},{"clave":"foto","texto":"Foto","clase":"foto","obligatorio":true},{"clave":"obs","texto":"Notas","clase":"texto","obligatorio":false}]'));
select pg_temp.igual('la de otra infraestructura', '1', pg_temp.define('Ajena', 'Otra', '[{"clave":"a","texto":"A","clase":"texto","obligatorio":true}]'));
select pg_temp.igual('un técnico no define fichas', 'denegado', pg_temp.como(2, format('insert into fichas_tecnicas(workspace_id, nombre, campos) values (%L, ''Z'', %L)', pg_temp.u(10), '[{"clave":"a","texto":"A","clase":"texto","obligatorio":true}]')));

insert into work_orders(id, workspace_id, project_id, number, title, status, assigned_to, tipo_id) select pg_temp.u(60), pg_temp.u(10), pg_temp.u(11), 'O-3', 'O3', 'in_progress', pg_temp.u(2), id from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'Sub FTTH';
insert into work_orders(id, workspace_id, project_id, number, title, status, cuadrilla_id) values (pg_temp.u(61), pg_temp.u(10), pg_temp.u(11), 'O-4', 'O4', 'in_progress', pg_temp.u(30));
select pg_temp.igual('el subtipo lleva las de su tipo y las generales', 'Fibra,General', pg_temp.fichas(60));
select pg_temp.igual('sin tipo, solo las generales', 'General', pg_temp.fichas(61));
update work_orders set tipo_id = (select id from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'Otra') where id = pg_temp.u(61);
select pg_temp.igual('al conocerse el tipo se añaden', 'Ajena,General', pg_temp.fichas(61));
update work_orders set tipo_id = null where id = pg_temp.u(61);
select pg_temp.igual('y al corregirlo se quitan las no empezadas', 'General', pg_temp.fichas(61));

insert into incidencias(id, workspace_id, project_id, titulo) values (pg_temp.u(70), pg_temp.u(10), pg_temp.u(11), 'Avería sin clasificar');
insert into work_orders(id, workspace_id, project_id, number, title, status, incidencia_id) values (pg_temp.u(62), pg_temp.u(10), pg_temp.u(11), 'O-5', 'O5', 'issued', pg_temp.u(70));
update incidencias set tipo_id = (select id from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'FTTH') where id = pg_temp.u(70);
select pg_temp.igual('al clasificar la incidencia, su orden recibe la ficha', 'Fibra,General', pg_temp.fichas(62));

select pg_temp.igual('no se termina sin las fichas', 'Falta entregar la ficha «Fibra»', pg_temp.campo(2, 300, 60, 'estado', '{"desde":"in_progress","hasta":"completed"}'));
select pg_temp.igual('la oficina tampoco', 'rechazado', pg_temp.como(1, format('update work_orders set status = ''completed'' where id = %L', pg_temp.u(60))));
select pg_temp.igual('un borrador incompleto se guarda', 'hecha', pg_temp.ficha(2, 301, 60, 'Fibra', '{"pot":-31.5}', false));
select pg_temp.igual('reenviar no repite', 'repetida 1', pg_temp.ficha(2, 301, 60, 'Fibra', '{"pot":-31.5}', false) || ' ' || (select count(*) from orden_ficha_historial));
select pg_temp.igual('faltan datos para entregar', 'Falta «Foto»', pg_temp.ficha(2, 302, 60, 'Fibra', '{"pot":-31.5}', true));
select pg_temp.igual('la foto ha de haber llegado', 'Falta por llegar una foto de «Foto»', pg_temp.ficha(2, 303, 60, 'Fibra', format('{"pot":-31.5,"foto":["%s"]}', pg_temp.u(400)), true));
select pg_temp.igual('un número es un número', 'El valor de «Potencia» no es válido', pg_temp.ficha(2, 304, 60, 'Fibra', '{"pot":"mucho"}', false));
select pg_temp.igual('una opción de la lista', 'El valor de «Conector» no es válido', pg_temp.ficha(2, 305, 60, 'Fibra', '{"con":"FC"}', false));
select pg_temp.igual('un dato inventado', 'La ficha no tiene ese dato', pg_temp.ficha(2, 306, 60, 'Fibra', '{"zzz":1}', false));
select pg_temp.igual('quien no trabaja en la orden no la rellena', 'denegado', pg_temp.ficha(3, 307, 60, 'Fibra', '{"pot":-20}', false));
select pg_temp.igual('la contrata externa tampoco', 'denegado', pg_temp.ficha(4, 308, 60, 'Fibra', '{"pot":-20}', false));
select pg_temp.igual('la foto llega', '1', pg_temp.foto(2, 60, 400));
select pg_temp.igual('se entrega aunque la medida esté fuera de límites', 'hecha', pg_temp.ficha(2, 309, 60, 'Fibra', format('{"pot":-31.5,"con":"SC","foto":["%s"],"obs":" "}', pg_temp.u(400)), true));
select pg_temp.igual('lo vacío no se guarda', 'false', (select (respuestas ? 'obs')::text from orden_fichas where work_order_id = pg_temp.u(60) and nombre = 'Fibra'));
select pg_temp.igual('entregada no se toca', 'La ficha «Fibra» ya está entregada', pg_temp.ficha(2, 310, 60, 'Fibra', '{"pot":-20}', false));
select pg_temp.igual('se entrega la general', 'hecha', pg_temp.ficha(2, 311, 60, 'General', '{"ok":false}', true));

select pg_temp.igual('un técnico no devuelve', 'denegado', pg_temp.como(2, format('select ficha_devolver(id, ''x'') from orden_fichas where work_order_id = %L', pg_temp.u(60))));
select pg_temp.igual('devolver exige motivo', 'rechazado', pg_temp.como(1, format('select ficha_devolver(id, '' '') from orden_fichas where work_order_id = %L', pg_temp.u(60))));
select pg_temp.igual('la oficina la devuelve', '1', pg_temp.como(1, format('select ficha_devolver(id, ''Repite la medida'') from orden_fichas where nombre = ''Fibra'' and work_order_id = %L', pg_temp.u(60))));
select pg_temp.igual('y vuelve a bloquear el cierre', 'Falta entregar la ficha «Fibra»', pg_temp.campo(2, 312, 60, 'estado', '{"desde":"in_progress","hasta":"completed"}'));
select pg_temp.igual('lo guardado sin ver la devolución es un conflicto', 'Otra persona ha cambiado la ficha «Fibra» mientras tanto', pg_temp.ficha(2, 313, 60, 'Fibra', '{"pot":-20}', false));
select pg_temp.igual('vista la devolución, se corrige', 'hecha', pg_temp.ficha(2, 314, 60, 'Fibra', format('{"pot":-20,"foto":["%s"]}', pg_temp.u(400)), true, (select guardada_en from orden_fichas where work_order_id = pg_temp.u(60) and nombre = 'Fibra')));
select pg_temp.igual('todo queda en el historial', 'borrador,entregada,devuelta,entregada', (select string_agg(h.accion, ',' order by h.id) from orden_ficha_historial h join orden_fichas f on f.id = h.orden_ficha_id where f.nombre = 'Fibra'));

update fichas_tecnicas set campos = '[{"clave":"nuevo","texto":"Nuevo","clase":"texto","obligatorio":true}]' where workspace_id = pg_temp.u(10) and nombre = 'Fibra';
select pg_temp.igual('cambiar la ficha no altera lo ya pedido', 'Potencia', (select campos->0->>'texto' from orden_fichas where work_order_id = pg_temp.u(60) and nombre = 'Fibra'));
select pg_temp.igual('la ve quien ve la orden', '3 0 0', pg_temp.como(2, 'select 1 from orden_fichas') || ' ' || pg_temp.como(3, format('select 1 from orden_fichas where work_order_id = %L', pg_temp.u(60))) || ' ' || pg_temp.como(4, 'select 1 from orden_fichas'));
select pg_temp.igual('nadie la cambia a mano', 'denegado', pg_temp.como(1, 'update orden_fichas set estado = ''entregada'''));
select pg_temp.igual('ni llama a la función interna', 'false', has_function_privilege('authenticated', 'ficha_guardar(uuid, work_orders, jsonb, boolean, timestamptz, timestamptz)', 'execute')::text);
select pg_temp.igual('con todo entregado se termina', 'hecha', pg_temp.campo(2, 315, 60, 'estado', '{"desde":"in_progress","hasta":"completed"}'));
select pg_temp.igual('una orden terminada no se reabre por la ficha', 'rechazado', pg_temp.como(1, format('select ficha_devolver(id, ''x'') from orden_fichas where work_order_id = %L', pg_temp.u(60))));
\echo 'fichas: correcto'
rollback;
