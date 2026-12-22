-- MR-058 a MR-061: conexiones, orden de modelos, límites, coste con tarifa, conciliación, privacidad del margen y permisos. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('cccccccc-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 presta el servicio (y no administra); 3 es técnico.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'ia' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 3) n;
insert into public.users(id, email) select pg_temp.u(n), 'ia' || n || '@example.com' from generate_series(1, 3) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'project_manager', 'Auditor'), (3, 'field_technician', 'Técnico')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;
insert into ia_operadores values (pg_temp.u(10), pg_temp.u(2));
delete from ia_cambios; insert into ia_cambios values ('USD', hoy() - 1, 0.5);

create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'email', 'ia' || n || '@example.com')::text, true);
  set local role authenticated; execute orden into r; reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation or unique_violation or foreign_key_violation or not_null_violation then reset role; return 'rechazado';
end $$;
create function pg_temp.reserva(peticion int, modelo text, funcion text default 'consulta', entrada int default 1000) returns jsonb language plpgsql as $$
begin return ia_reservar(pg_temp.u(10), pg_temp.u(3), pg_temp.u(peticion), funcion, (select id from ia_modelos m where m.modelo = reserva.modelo), entrada, 1000);
exception when check_violation then return jsonb_build_object('no', sqlerrm); end $$;
create function pg_temp.op(peticion int, campo text) returns text language sql as $$ select to_jsonb(o)->>campo from ia_operaciones o where o.peticion = pg_temp.u($1) order by intento desc limit 1 $$;
grant execute on all functions in schema pg_temp to authenticated;

-- Conexiones y claves
select pg_temp.igual('quien administra no crea conexiones del servicio', 'denegado', pg_temp.como(1, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"openrouter","gestion":"operador","nombre":"X"}')$$));
select pg_temp.igual('quien presta el servicio no crea las del cliente', 'denegado', pg_temp.como(2, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"openai","gestion":"propia","nombre":"X"}')$$));
select set_config('ia.r', pg_temp.como(2, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"openrouter","gestion":"operador","nombre":"Servicio"}')$$), true);
select set_config('ia.o', pg_temp.como(1, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"openai","gestion":"propia","nombre":"Propia"}')$$), true);
select set_config('ia.g', pg_temp.como(2, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"opencode_go","gestion":"operador","nombre":"Go"}')$$), true);
select set_config('ia.c', pg_temp.como(1, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"compatible","gestion":"propia","nombre":"Otro","url":"https://ia.example.com/v1/"}')$$), true);
create function pg_temp.c(x text) returns uuid language sql as $$ select current_setting('ia.' || x)::uuid $$;
grant execute on function pg_temp.c(text) to authenticated;
select pg_temp.igual('sin clave no se activa', 'rechazado', pg_temp.como(1, $$select ia_cambiar_conexion(pg_temp.c('r'), true, true)$$));
update ia_conexiones set clave_cifrada = 'v1.x.y', clave_pista = 'abcd';
select pg_temp.igual('sin comprobar no se activa', 'rechazado', pg_temp.como(1, $$select ia_cambiar_conexion(pg_temp.c('r'), true, true)$$));
update ia_conexiones set estado = 'correcta';
select pg_temp.igual('quien presta el servicio no autoriza los datos', 'denegado', pg_temp.como(2, $$select ia_cambiar_conexion(pg_temp.c('r'), true, true)$$));
select pg_temp.igual('quien administra sí', '', pg_temp.como(1, $$select ia_cambiar_conexion(pg_temp.c('r'), true, true)$$));
select pg_temp.igual('y la propia', '', pg_temp.como(1, $$select ia_cambiar_conexion(pg_temp.c('o'), true, true)$$));
select pg_temp.igual('OpenCode Go espera a las condiciones', 'rechazado', pg_temp.como(1, $$select ia_cambiar_conexion(pg_temp.c('g'), true, true)$$));
do $$ begin update ia_conexiones set activa = true where id = pg_temp.c('g'); raise exception 'FALLO: OpenCode Go activado sin condiciones'; exception when check_violation then null; end $$;
select pg_temp.igual('cambiar la dirección borra la clave', 'true', (select (pg_temp.como(1, $$select ia_guardar_conexion(pg_temp.u(10), pg_temp.c('c'), '{"nombre":"Otro","url":"https://otra.example.com"}')$$) is not null)::text));
select pg_temp.igual('y la desautoriza', 'sin_verificar|', (select estado || '|' || coalesce(clave_cifrada, '') from ia_conexiones where id = pg_temp.c('c')));
select pg_temp.igual('la clave cifrada no sale en el panel', 'false', (pg_temp.como(1, $$select ia_panel(pg_temp.u(10))::text$$) ~ 'v1\.x\.y')::text);
select pg_temp.igual('ni en la auditoría', '0', (select count(*)::text from settings_audit_events where workspace_id = pg_temp.u(10) and concat(before_data, after_data) ~ 'v1\.x\.y|clave_cifrada'));

select pg_temp.como(2, $$select ia_guardar_conexion(pg_temp.u(10), pg_temp.c('r'), '{"nombre":"Servicio","sin_retencion":true,"proveedores":[]}')$$);
select pg_temp.igual('cambiar el nombre conserva la autorización', 'true', (select autorizada::text from ia_conexiones where id = pg_temp.c('r')));
select pg_temp.como(2, $$select ia_guardar_conexion(pg_temp.u(10), pg_temp.c('r'), '{"nombre":"Servicio","sin_retencion":false,"proveedores":[]}')$$);
select pg_temp.igual('rebajar la privacidad la retira', 'false', (select autorizada::text from ia_conexiones where id = pg_temp.c('r')));
select pg_temp.igual('y la vuelve a dar quien administra', '', pg_temp.como(1, $$select ia_cambiar_conexion(pg_temp.c('r'), true, true)$$));
-- Una conexión del servicio con un proveedor que no publica precios: los anota quien la lleva, sin ser administrador.
select set_config('ia.s', pg_temp.como(2, $$select ia_guardar_conexion(pg_temp.u(10), null, '{"tipo":"openai","gestion":"operador","nombre":"Directa"}')$$), true);
select ia_catalogo_guardar(pg_temp.c('s'), '[{"modelo":"directo"}]');
select pg_temp.igual('quien presta el servicio anota sus precios', '', pg_temp.como(2, format('select ia_cambiar_modelo(%L, false, ''{"entrada":1,"salida":2,"contexto":1000,"capacidades":["texto"]}'')', (select id from ia_modelos where modelo = 'directo'))));
select pg_temp.igual('quien administra no', 'denegado', pg_temp.como(1, format('select ia_cambiar_modelo(%L, false, ''{"entrada":1}'')', (select id from ia_modelos where modelo = 'directo'))));

-- Catálogo
select ia_catalogo_guardar(pg_temp.c('r'), '[{"modelo":"libre","capacidades":["texto"],"contexto":100000,"precio_entrada":0,"precio_salida":0},{"modelo":"pago","capacidades":["texto"],"contexto":100000,"precio_entrada":0.000001,"precio_salida":0.000002},{"modelo":"caro","capacidades":["texto"],"contexto":100000,"precio_entrada":0.001,"precio_salida":0.002}]');
select ia_catalogo_guardar(pg_temp.c('o'), '[{"modelo":"propio"}]');
create function pg_temp.m(x text) returns uuid language sql security definer as $$ select id from public.ia_modelos where modelo = x $$;
grant execute on function pg_temp.m(text) to authenticated;
select pg_temp.igual('el precio publicado no se cambia a mano', 'rechazado', pg_temp.como(1, $$select ia_cambiar_modelo(pg_temp.m('pago'), true, '{"entrada":1}')$$));
select pg_temp.igual('habilitar modelos', '', pg_temp.como(1, format('select ia_cambiar_modelo(pg_temp.m(%L), true)', x))) from unnest('{libre,pago,caro}'::text[]) x;
select pg_temp.igual('anotar precio y capacidades', '', pg_temp.como(1, $$select ia_cambiar_modelo(pg_temp.m('propio'), true, '{"entrada":2,"salida":4,"contexto":100000,"capacidades":["texto"]}')$$));
select pg_temp.igual('quien presta el servicio no elige modelos', 'denegado', pg_temp.como(2, $$select ia_cambiar_modelo(pg_temp.m('pago'), false)$$));
select ia_catalogo_guardar(pg_temp.c('o'), '[{"modelo":"propio"}]');
select pg_temp.igual('el catálogo conserva lo anotado', '0.000002|{texto}', (select trim_scale(precio_entrada) || '|' || capacidades::text from ia_modelos where modelo = 'propio'));

-- Orden, permisos de pago y límites
create function pg_temp.f(extra jsonb) returns jsonb language sql as $$ select jsonb_build_object('activa', true, 'gratuitos_primero', true, 'permite_pago', false, 'max_entrada', 30000, 'max_salida', 1000, 'max_segundos', 60,
  'modelos', jsonb_build_array(pg_temp.m('pago'), pg_temp.m('libre'), pg_temp.m('propio'))) || extra $$;
grant execute on function pg_temp.f(jsonb) to authenticated;
create function pg_temp.motivos() returns text language sql as $$ select string_agg(m.modelo || ':' || coalesce(left(x.motivo, 12), 'sí'), ' ' order by x.orden) from ia_candidatas(pg_temp.u(10), 'consulta') x join ia_modelos m on m.id = x.modelo_id $$;
select pg_temp.igual('un técnico no configura', 'denegado', pg_temp.como(3, $$select ia_guardar_funcion(pg_temp.u(10), 'consulta', '{}')$$));
select pg_temp.igual('configurar la función', '', pg_temp.como(1, $$select ia_guardar_funcion(pg_temp.u(10), 'consulta', pg_temp.f('{}'))$$));
select pg_temp.igual('primero el gratuito; de pago ninguno', 'libre:sí pago:La función n propio:La función n', pg_temp.motivos());
select pg_temp.igual('la función queda disponible', '{consulta}', pg_temp.como(3, $$select ia_disponibles(pg_temp.u(10))$$));
select pg_temp.como(1, $$select ia_guardar_funcion(pg_temp.u(10), 'consulta', pg_temp.f('{"permite_pago":true,"max_coste":0.05}'))$$);
select pg_temp.igual('sin presupuesto no se paga', 'libre:sí pago:Falta el pre propio:Falta el pre', pg_temp.motivos());
select pg_temp.como(1, $$select ia_guardar_presupuesto(pg_temp.u(10), 0.02, '{50,100}')$$);
select pg_temp.igual('sin tarifa no se usa el servicio de pago', 'libre:sí pago:Falta la tar propio:sí', pg_temp.motivos());
select pg_temp.igual('quien administra no ve ni cambia la tarifa', 'denegado', pg_temp.como(1, $$select ia_fijar_tarifa(pg_temp.u(10), 1, null)$$));
select pg_temp.igual('ni la economía', 'denegado', pg_temp.como(1, $$select ia_economia(pg_temp.u(10), hoy(), hoy())$$));
select pg_temp.igual('ni el coste por operación', 'denegado', pg_temp.como(1, $$select count(*) from ia_detalle(pg_temp.u(10), hoy(), hoy(), true)$$));
select pg_temp.igual('ni las tablas', 'denegado', pg_temp.como(1, format('select count(*) from %I', t))) from unnest('{ia_operaciones,ia_tarifas,ia_operadores,ia_conexiones,ia_modelos}'::text[]) t;
select pg_temp.como(2, $$select ia_fijar_tarifa(pg_temp.u(10), 3, 'inicial')$$);
select pg_temp.igual('con tarifa sí', 'libre:sí pago:sí propio:sí', pg_temp.motivos());

-- Reserva: (1000 × 0,000001 + 1000 × 0,000002) $ × 0,5 € × 3 = 0,0045 €
select pg_temp.reserva(101, 'pago');
select pg_temp.igual('reserva guardada', '0.0045', trim_scale(pg_temp.op(101, 'computo')::numeric)::text);
select pg_temp.igual('no se repite mientras está en curso', 'La petición ya está en curso', pg_temp.reserva(101, 'pago')->>'no');
select ia_liquidar(pg_temp.op(101, 'id')::uuid, 'correcta', '{"modelo":"pago-2026","proveedor":"P","id":"gen-1","entrada":900,"salida":100,"coste":0.0012345678901}');
select pg_temp.igual('importe exacto con decimales', '0.00185185183515', trim_scale(pg_temp.op(101, 'importe')::numeric)::text);
select pg_temp.igual('coste en euros aparte', '0.00061728394505|3|0.5|pago-2026', concat_ws('|', trim_scale(pg_temp.op(101, 'coste_euros')::numeric), pg_temp.op(101, 'multiplicador'), pg_temp.op(101, 'cambio'), pg_temp.op(101, 'modelo')));
select ia_liquidar(pg_temp.op(101, 'id')::uuid, 'correcta', '{"coste":9}');
select ia_conciliar(pg_temp.op(101, 'id')::uuid, 9, 'USD', 'consulta');
select pg_temp.igual('lo completado no se vuelve a pagar', 'Esa petición ya se ha completado. Haz una nueva', pg_temp.reserva(101, 'pago')->>'no');
select pg_temp.igual('repetir la liquidación no duplica', '0.00185185183515', trim_scale(pg_temp.op(101, 'importe')::numeric)::text);

-- La tarifa nueva no toca lo anterior ni lo reservado
select pg_temp.reserva(102, 'pago');
select pg_temp.como(2, $$select ia_fijar_tarifa(pg_temp.u(10), 5, null)$$);
select ia_liquidar(pg_temp.op(102, 'id')::uuid, 'correcta', '{"id":"gen-2","entrada":10,"salida":10}');
select pg_temp.igual('sin coste comunicado queda pendiente y sin importe', 'pendiente||0.0045', concat_ws('|', pg_temp.op(102, 'coste_estado'), coalesce(pg_temp.op(102, 'importe'), ''), trim_scale(pg_temp.op(102, 'computo')::numeric)));
select pg_temp.igual('el servidor sabe cuál consultar', '1', (select count(*)::text from ia_pendientes()));
select ia_conciliar(pg_temp.op(102, 'id')::uuid, 0.001, 'USD', 'consulta');
select pg_temp.igual('se concilia con su tarifa', '0.0015|definitivo', trim_scale(pg_temp.op(102, 'importe')::numeric) || '|' || pg_temp.op(102, 'coste_estado'));

-- Gratis, rechazada, dudosa y con clave propia
select pg_temp.reserva(103, 'libre'); select ia_liquidar(pg_temp.op(103, 'id')::uuid, 'correcta', '{"coste":0,"entrada":5,"salida":5}');
select pg_temp.igual('gratis: importe cero definitivo', '0|definitivo', trim_scale(pg_temp.op(103, 'importe')::numeric) || '|' || pg_temp.op(103, 'coste_estado'));
select pg_temp.reserva(104, 'pago'); select ia_liquidar(pg_temp.op(104, 'id')::uuid, 'fallida', '{"error":"saturado"}');
select pg_temp.igual('rechazada: sin cargo', '0|sin_cargo|0', trim_scale(pg_temp.op(104, 'importe')::numeric) || '|' || pg_temp.op(104, 'coste_estado') || '|' || trim_scale(pg_temp.op(104, 'computo')::numeric));
select pg_temp.igual('segundo intento de la misma petición', '2', (select (pg_temp.reserva(104, 'propio') is not null)::int * 2)::text);
select ia_liquidar(pg_temp.op(104, 'id')::uuid, 'correcta', '{"entrada":1000,"salida":500}');
select pg_temp.igual('con clave propia no se factura; se estima para el límite', '2|proveedor|0|0.002|', concat_ws('|', pg_temp.op(104, 'intento'), pg_temp.op(104, 'coste_estado'), pg_temp.op(104, 'importe'), trim_scale(pg_temp.op(104, 'computo')::numeric), coalesce(pg_temp.op(104, 'coste'), '')));
select pg_temp.reserva(105, 'pago'); select ia_liquidar(pg_temp.op(105, 'id')::uuid, 'dudosa', '{"error":"tardó"}');
select pg_temp.igual('dudosa: pendiente con su reserva', 'fallida|pendiente|0.0075', concat_ws('|', pg_temp.op(105, 'estado'), pg_temp.op(105, 'coste_estado'), trim_scale(pg_temp.op(105, 'computo')::numeric)));
select pg_temp.igual('quien administra no concilia', 'denegado', pg_temp.como(1, format('select ia_conciliar_a_mano(%L, 0, ''USD'')', pg_temp.op(105, 'id'))));

-- Gastado: 0,00185… + 0,0015 + 0,002 + 0,0075 = 0,01285… de 0,02 €
select pg_temp.igual('el presupuesto corta antes de gastar', 'El presupuesto del mes no alcanza para esta petición', pg_temp.reserva(106, 'pago')->>'no');
select pg_temp.igual('lo gratuito sigue', 'true', (pg_temp.reserva(106, 'libre') ? 'operacion')::text);
select pg_temp.igual('aviso del 50 % una sola vez a quien administra', '1', (select count(*)::text from notifications where type = 'ia_presupuesto' and user_id = pg_temp.u(1)));
select pg_temp.como(1, $$select ia_guardar_presupuesto(pg_temp.u(10), 100, '{50,100}')$$);
select pg_temp.como(1, $$select ia_guardar_funcion(pg_temp.u(10), 'consulta', pg_temp.f(jsonb_build_object('permite_pago', true, 'max_coste', 0.05, 'modelos', jsonb_build_array(pg_temp.m('caro')))))$$);
select pg_temp.igual('coste máximo por petición', 'La petición puede superar el coste máximo de esta función', pg_temp.reserva(107, 'caro')->>'no');
select pg_temp.igual('límite de entrada', 'La petición supera el límite de entrada de esta función', pg_temp.reserva(107, 'caro', 'consulta', 40000)->>'no');
select pg_temp.igual('una función sin configurar está desactivada', 'Esta función de inteligencia artificial está desactivada', pg_temp.reserva(107, 'caro', 'informes')->>'no');
select pg_temp.igual('un modelo no asignado no se usa', 'Modelo no asignado a esta función', pg_temp.reserva(107, 'pago')->>'no');
update ia_conexiones set autorizada = false where id = pg_temp.c('r');
select pg_temp.igual('sin autorización no recibe datos', 'La conexión no está autorizada para recibir información de la red', pg_temp.reserva(107, 'caro')->>'no');

-- Consumo e informe
select pg_temp.igual('un técnico no ve el consumo', 'denegado', pg_temp.como(3, $$select ia_consumo(pg_temp.u(10), hoy(), hoy())$$));
select pg_temp.igual('total del día', '7', pg_temp.como(1, $$select ia_consumo(pg_temp.u(10), hoy(), hoy())->'total'->0->>'operaciones'$$));
select pg_temp.igual('nada de lo que ve quien administra enseña el margen', 'false', (concat(pg_temp.como(1, $$select ia_consumo(pg_temp.u(10), hoy(), hoy())$$), pg_temp.como(1, $$select ia_informe(pg_temp.u(10), hoy())$$), pg_temp.como(1, $$select ia_panel(pg_temp.u(10))$$),
  pg_temp.como(1, $$select jsonb_agg(x) from ia_detalle(pg_temp.u(10), hoy(), hoy()) x$$)) ~ 'multiplicador|coste_euros|coste_fuente|"coste"|"cambio"|tarifas')::text);
select pg_temp.igual('informe del mes: solo lo facturable y con pendientes', '0.00|2|false', pg_temp.como(1, $$select concat_ws('|', x->>'total', x->>'pendientes', x->>'definitivo') from ia_informe(pg_temp.u(10), hoy()) x$$));
select pg_temp.igual('quien presta el servicio ve coste e importe', '0.00111728394505|0.00335185183515|5', pg_temp.como(2, $$select concat_ws('|', trim_scale((x->>'coste')::numeric), trim_scale((x->>'importe')::numeric), x->>'multiplicador') from ia_economia(pg_temp.u(10), hoy(), hoy()) x$$));
select pg_temp.igual('y concilia a mano', '', pg_temp.como(2, format('select ia_conciliar_a_mano(%L, 0.004, ''EUR'')', pg_temp.op(105, 'id'))));
select pg_temp.igual('con la tarifa de la operación', '0.02', trim_scale(pg_temp.op(105, 'importe')::numeric)::text);

-- Agente: contexto, respuesta única, documento y búsqueda por significado
insert into conocimientos(id, workspace_id, clase, titulo, respuesta, global, restringido, responsable_id) select pg_temp.u(200 + n), pg_temp.u(10), 'pregunta', t, r, true, n = 2, pg_temp.u(1)
  from (values (1, 'Atenuación en empalme', 'El valor está en la ficha'), (2, 'Empalme reservado', 'Dato interno')) v(n, t, r);
select pg_temp.como(1, format('select conocimiento_pasar(%L, %L)', pg_temp.u(200 + n), e)) from generate_series(1, 2) n cross join (values (1, 'revision'), (2, 'publicada')) v(o, e) order by n, o;
select set_config('ia.q', pg_temp.como(1, $$select agente_consultar(pg_temp.u(10), 'empalme')$$), true);
select pg_temp.igual('quien administra encuentra las dos', '2', jsonb_array_length(current_setting('ia.q')::jsonb->'fuentes')::text);
create function pg_temp.ctx(n int) returns jsonb language sql as $$ select agente_contexto((current_setting('ia.q')::jsonb->>'id')::uuid, pg_temp.u(n)) $$;
select pg_temp.igual('lo restringido no se envía', 'Atenuación en empalme|true', (pg_temp.ctx(1)->'fuentes'->0->>'titulo') || '|' || (pg_temp.ctx(1)->>'restringidas'));
select pg_temp.igual('solo una fuente', '1', jsonb_array_length(pg_temp.ctx(1)->'fuentes')::text);
select pg_temp.igual('la consulta de otra persona no', '', coalesce(pg_temp.ctx(3)::text, ''));
select pg_temp.igual('el contexto no se pide desde la aplicación', 'denegado', pg_temp.como(1, format('select agente_contexto(%L, %L)', current_setting('ia.q')::jsonb->>'id', pg_temp.u(1))));
select agente_responder((current_setting('ia.q')::jsonb->>'id')::uuid, 'consulta', null, 'm', t, '{1}') from (values ('Primera [1]'), ('Segunda')) v(t);
select pg_temp.igual('la respuesta guardada no se sustituye', 'Primera [1]', pg_temp.ctx(1)->>'respuesta');
select pg_temp.igual('preguntar a un documento', '1', pg_temp.como(3, $$select jsonb_array_length(agente_consultar(pg_temp.u(10), 'lo que sea', null, null, null, null, pg_temp.u(201))->'fuentes')$$));
select pg_temp.igual('pero no a uno restringido', '0', pg_temp.como(3, $$select jsonb_array_length(agente_consultar(pg_temp.u(10), 'lo que sea', null, null, null, null, pg_temp.u(202))->'fuentes')$$));
select ia_catalogo_guardar(pg_temp.c('o'), '[{"modelo":"propio"},{"modelo":"vec","capacidades":["vectores"],"precio_entrada":0,"precio_salida":0}]');
select pg_temp.como(1, $$select ia_cambiar_modelo(pg_temp.m('vec'), true)$$);
select pg_temp.como(1, $$select ia_guardar_funcion(pg_temp.u(10), 'busqueda', pg_temp.f(jsonb_build_object('modelos', jsonb_build_array(pg_temp.m('vec')), 'max_salida', 0)))$$);
select pg_temp.igual('por vectorizar: solo lo no restringido', '1', (select count(*)::text from ia_por_vectorizar() where workspace_id = pg_temp.u(10)));
select ia_vectorizar(pg_temp.m('vec'), (select jsonb_agg(jsonb_build_object('id', fragmento_id, 'vector', '[1,0,0]')) from ia_por_vectorizar() where workspace_id = pg_temp.u(10)));
select pg_temp.igual('ya no queda nada', '0', (select count(*)::text from ia_por_vectorizar() where workspace_id = pg_temp.u(10)));
select pg_temp.igual('otras palabras, mismo significado', '1', pg_temp.como(3, $$select jsonb_array_length(agente_consultar(pg_temp.u(10), 'pérdida de señal', null, null, pg_temp.m('vec'), '[0.9,0.1,0]')->'fuentes')$$));
select pg_temp.igual('lo que no se parece no aparece', '0', pg_temp.como(3, $$select jsonb_array_length(agente_consultar(pg_temp.u(10), 'pérdida de señal', null, null, pg_temp.m('vec'), '[0,1,0]')->'fuentes')$$));
insert into incidencias(id, workspace_id, titulo) values (pg_temp.u(300), pg_temp.u(10), 'Corte');
select pg_temp.igual('datos para el informe', 'Corte', pg_temp.como(1, $$select ia_datos_incidencia(pg_temp.u(300))->>'titulo'$$));
\echo 'ia: correcto'
rollback;
