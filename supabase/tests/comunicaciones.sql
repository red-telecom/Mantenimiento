-- MR-063: identidad por código, bandeja y permisos, relevo entre agente y persona, colas sin duplicados y consumo por canal. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('dddddddd-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 es técnico; 3 no pertenece a la empresa; 4 coordina; 5 solo consulta.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'com' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 5) n;
insert into public.users(id, email) select pg_temp.u(n), 'com' || n || '@example.com' from generate_series(1, 5) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1)), (pg_temp.u(11), 'B', pg_temp.u(3));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'field_technician', 'Técnico'), (4, 'project_manager', 'Coordinación'), (5, 'project_manager', 'Auditor')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;
create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated; execute orden into r; reset role; perform set_config('request.jwt.claims', '', true); return r;
exception when insufficient_privilege then reset role; perform set_config('request.jwt.claims', '', true); return 'denegado';
  when check_violation then reset role; perform set_config('request.jwt.claims', '', true); return 'rechazado';
end $$;
create function pg_temp.llega(canal text, de text, id text, texto text, mas jsonb default '{}') returns uuid language sql as $$ select (com_recibir(canal, jsonb_build_object('externo', de, 'id', id, 'texto', texto) || mas)->>'conversacion')::uuid $$;
create function pg_temp.estado(c uuid) returns text language sql as $$ select atencion || ' ' || pendiente || ' ' || coalesce(right(responsable_id::text, 1), '-') from com_conversaciones where id = c $$;
grant execute on all functions in schema pg_temp to authenticated;

-- Canales
delete from com_canales;
select pg_temp.igual('sin conectar no llega nada', null, pg_temp.llega('whatsapp', '9@lid', '0', 'hola')::text);
select pg_temp.igual('quien administra configura', '', pg_temp.como(1, 'select com_exigir_canales(pg_temp.u(10))'));
select pg_temp.igual('quien coordina, no', 'denegado', pg_temp.como(4, 'select com_exigir_canales(pg_temp.u(10))'));
select pg_temp.igual('ni desde otra empresa', 'denegado', pg_temp.como(3, 'select com_guardar_canal(pg_temp.u(10), ''whatsapp'', ''{"activo": true}'')'));
select pg_temp.igual('no se activa un canal sin conectar', 'rechazado', pg_temp.como(1, 'select com_guardar_canal(pg_temp.u(10), ''whatsapp'', ''{"activo": true}'')'));
insert into com_canales(workspace_id, tipo, estado, cuenta, clave_cifrada) values (pg_temp.u(10), 'whatsapp', 'conectado', '+34600000000', null), (pg_temp.u(10), 'telegram', 'conectado', '@ensayo', 'cifrada');
select pg_temp.igual('conectado pero apagado tampoco recibe', null, pg_temp.llega('whatsapp', '9@lid', '0', 'hola')::text);
select pg_temp.como(1, format('select com_guardar_canal(pg_temp.u(10), %L, ''{"activo": true, "agente": true, "funciones": ["consulta", "transcripcion"]}'')', t)) from unnest(array['whatsapp', 'telegram']) t;
select pg_temp.igual('el cambio queda en la auditoría y sin la clave', '2 false', (select count(*) || ' ' || bool_or(after_data ? 'clave_cifrada') from settings_audit_events where target_type = 'com_canales' and workspace_id = pg_temp.u(10)));
select pg_temp.igual('el panel no enseña la clave', 'false', pg_temp.como(1, $$select (com_canales_panel(pg_temp.u(10))::text like '%cifrada%')::text$$));

-- Desconocidos
select pg_temp.llega('whatsapp', '9@lid', '1', 'Soy Com2, ¿dónde están las llaves?', '{"alias": "com2@example.com", "telefono": "+34611111111"}') d \gset
select pg_temp.igual('un desconocido va a revisión, con aviso y sin agente', 'revision true - no 1', pg_temp.estado(:'d') || ' ' || (select agente from com_mensajes where conversacion_id = :'d' and direccion = 'entrante') || ' ' || (select count(*) from com_mensajes where conversacion_id = :'d' and autor = 'sistema'));
select pg_temp.igual('decir un nombre no identifica', null, (select user_id::text from com_contactos c join com_conversaciones v on v.contacto_id = c.id where v.id = :'d'));
select pg_temp.igual('el mismo mensaje no se guarda dos veces', null, pg_temp.llega('whatsapp', '9@lid', '1', 'otra vez')::text);
select pg_temp.llega('whatsapp', '9@lid', '2', '¿Hola?');
select pg_temp.igual('desvincularse sin estar vinculado no estrena contacto', 'false', com_olvidar('whatsapp', '9@lid')::text);
select pg_temp.llega('whatsapp', '6@lid', 'v1', 'x', '{"orden": true}') o \gset
select pg_temp.igual('un código malo queda en revisión, sin otro aviso', '1', (select count(*)::text from com_mensajes where conversacion_id = :'o'));
delete from com_contactos where id in (select contacto_id from com_identidades where externo = '6@lid');
select pg_temp.igual('el aviso automático es uno al día', '1', (select count(*)::text from com_mensajes where conversacion_id = :'d' and autor = 'sistema'));

-- Vinculación
select pg_temp.igual('alguien ajeno no obtiene código', 'denegado', pg_temp.como(3, 'select com_codigo(pg_temp.u(10), ''whatsapp'')'));
select set_config('mr.c', pg_temp.como(2, 'select com_codigo(pg_temp.u(10), ''whatsapp'')'), true) \gset x
select pg_temp.igual('el código no se guarda', 'false', (select (to_jsonb(k)::text like '%' || current_setting('mr.c') || '%')::text from com_codigos k where user_id = pg_temp.u(2)));
select pg_temp.igual('nadie se vincula sin escribir desde el canal', 'denegado', pg_temp.como(2, $$select com_verificar('whatsapp', current_setting('mr.c'), '{"externo": "9@lid"}')$$));
select pg_temp.igual('el código de un canal no vale en otro', null, com_verificar('telegram', current_setting('mr.c'), '{"externo": "77"}'));
update com_codigos set caduca = now() - interval '1 second';
select pg_temp.igual('caducado no vale', null, com_verificar('whatsapp', current_setting('mr.c'), '{"externo": "9@lid"}'));
update com_codigos set caduca = now() + interval '1 minute';
select pg_temp.igual('vincula y dice a nombre de quién', 'com2@example.com (A)', com_verificar('whatsapp', current_setting('mr.c'), '{"externo": "9@lid"}'));
select pg_temp.igual('una sola vez', null, com_verificar('whatsapp', current_setting('mr.c'), '{"externo": "8@lid"}'));
select pg_temp.igual('lo escrito antes sigue en su conversación', '2', (select right(c.user_id::text, 1) from com_contactos c join com_conversaciones v on v.contacto_id = c.id where v.id = :'d'));
select set_config('mr.c', pg_temp.como(2, 'select com_codigo(pg_temp.u(10), ''telegram'')'), true) \gset x
select com_verificar('telegram', current_setting('mr.c'), '{"externo": "77"}') \gset x
select pg_temp.igual('los dos canales de una persona son una conversación', '1 2', (select count(distinct v.id) || ' ' || count(i.id) from com_conversaciones v join com_contactos c on c.id = v.contacto_id join com_identidades i on i.contacto_id = c.id where c.user_id = pg_temp.u(2) and i.activa));

-- Bandeja y permisos
select pg_temp.igual('quien coordina ve la bandeja', '1', pg_temp.como(4, $$select jsonb_array_length(com_bandeja(pg_temp.u(10))->'conversaciones')$$));
select pg_temp.igual('un técnico no tiene la bandeja', 'denegado', pg_temp.como(2, 'select com_bandeja(pg_temp.u(10))'));
select pg_temp.igual('otra empresa, tampoco', 'denegado', pg_temp.como(3, 'select com_bandeja(pg_temp.u(10))'));
select pg_temp.igual('ni leyendo el hilo directamente', 'denegado', pg_temp.como(3, format('select com_hilo(%L)', :'d')));
select pg_temp.igual('las tablas no se leen', 'denegado', pg_temp.como(1, 'select count(*) from com_mensajes'));
select pg_temp.igual('quien solo consulta no escribe', 'denegado', pg_temp.como(5, format('select com_escribir(%L, gen_random_uuid(), ''x'', ''whatsapp'')', :'d')));
select pg_temp.igual('contadores y filtros', '1 1 1 0 0', pg_temp.como(4, $$select concat_ws(' ', b->'contadores'->>'todas', b->'contadores'->>'sin_leer', b->'contadores'->>'pendientes',
  jsonb_array_length(com_bandeja(pg_temp.u(10), '{"vista": "resueltas"}')->'conversaciones'), jsonb_array_length(com_bandeja(pg_temp.u(10), '{"q": "no está"}')->'conversaciones')) from com_bandeja(pg_temp.u(10)) b$$));
select pg_temp.igual('busca en los mensajes', '1', pg_temp.como(4, $$select com_bandeja(pg_temp.u(10), '{"q": "LLAVES", "canal": "whatsapp", "vista": "sin_leer"}')->'contadores'->>'total'$$));
select pg_temp.como(4, format('select com_leer(%L)', :'d'));
select pg_temp.igual('leer es de cada persona', '0 1', pg_temp.como(4, $$select com_bandeja(pg_temp.u(10), '{"vista": "sin_leer"}')->'contadores'->>'total'$$) || ' ' || pg_temp.como(1, $$select com_bandeja(pg_temp.u(10), '{"vista": "sin_leer"}')->'contadores'->>'total'$$));
select pg_temp.igual('la ficha se lee entera', 'com2@example.com Técnico', pg_temp.como(4, format($$select (f->>'nombre') || ' ' || (f->>'rol') from com_conversacion(%L) f$$, :'d')));

-- El agente entra solo cuando toca
select pg_temp.llega('whatsapp', '9@lid', '3', 'limpieza de conectores') = :'d' misma \gset
select pg_temp.igual('en revisión sigue en manos de una persona', 'true revision true -', :'misma'::boolean || ' ' || pg_temp.estado(:'d'));
select pg_temp.igual('se devuelve al agente', '', pg_temp.como(4, format('select com_atender(%L, ''devolver'')', :'d')));
select pg_temp.llega('whatsapp', '9@lid', '4', 'limpieza de conectores');
select pg_temp.igual('ahora le toca', 'agente false -', pg_temp.estado(:'d'));
select r->>'mensaje' m, r r from com_agente_reservar() r \gset
select pg_temp.igual('la persona y lo permitido salen de la base', pg_temp.u(2)::text || ' []', (:'r'::jsonb->>'usuario') || ' ' || (:'r'::jsonb->>'ia'));
select pg_temp.igual('un turno no se da dos veces', null, com_agente_reservar()::text);
insert into conocimientos(id, workspace_id, clase, titulo, respuesta, global, autor_id) values
  (pg_temp.u(30), pg_temp.u(10), 'pregunta', 'Limpieza de conectores ópticos', 'Limpiar en seco e inspeccionar.', true, pg_temp.u(1)), (pg_temp.u(31), pg_temp.u(10), 'pregunta', 'Llaves de la cabecera secreta', 'Armario reservado.', true, pg_temp.u(1));
update conocimientos set restringido = true where id = pg_temp.u(31);
do $$ declare e text; begin foreach e in array array['revision', 'publicada'] loop perform pg_temp.como(1, format('select conocimiento_pasar(%L, %L)', pg_temp.u(n), e)) from unnest(array[30, 31]) n; end loop; end $$;
select com_consultar(:'m', 'limpieza de conectores') q \gset
select pg_temp.igual('responde con la fuente publicada', 'Limpieza de conectores ópticos', :'q'::jsonb#>>'{fuentes,0,titulo}');
select pg_temp.igual('no devuelve reglas ni instrucciones', 'false', (:'q'::jsonb ?| array['reglas', 'instrucciones'])::text);
select pg_temp.igual('la consulta queda a nombre de la persona y con su canal', 'true whatsapp true', (select (autor_id = pg_temp.u(2)) || ' ' || canal || ' ' || (conversacion_id = :'d') from agente_consultas where workspace_id = pg_temp.u(10)));
select pg_temp.igual('lo restringido ni se nombra a quien no puede verlo', '0 false', (select jsonb_array_length(r->'fuentes') || ' ' || (r->>'restringidas') from com_consultar(:'m', 'llaves de la cabecera secreta') r));
select com_agente_responder(:'m', array['Limpia en seco [1].']);
select com_agente_responder(:'m', array['repetida']);
select pg_temp.igual('la respuesta entra una vez en la cola', '1', (select count(*)::text from com_mensajes where conversacion_id = :'d' and autor = 'agente'));

select set_config('mr.c', pg_temp.como(1, 'select com_codigo(pg_temp.u(10), ''telegram'')'), true) \gset x
select com_verificar('telegram', current_setting('mr.c'), '{"externo": "79"}') \gset x
select pg_temp.llega('telegram', '79', 'a1', 'llaves') a \gset
select pg_temp.igual('y a quien puede verlo se le remite a la aplicación', '0 true', (select jsonb_array_length(r->'fuentes') || ' ' || (r->>'restringidas') from com_consultar((select id from com_mensajes where conversacion_id = :'a'), 'llaves de la cabecera secreta') r));
delete from com_contactos where user_id = pg_temp.u(1);

-- Salida
update com_mensajes set creado_en = now() - interval '1 hour' where conversacion_id = :'d' and autor = 'sistema';
select com_salida_reservar('whatsapp') s \gset
select pg_temp.igual('sale primero lo primero', '9@lid Este', (:'s'::jsonb->>'externo') || ' ' || left(:'s'::jsonb->>'texto', 4));
select pg_temp.igual('nada adelanta en la misma conversación', null, com_salida_reservar('whatsapp')::text);
select com_salida_resultado((:'s'::jsonb->>'id')::uuid, 'enviado', 'X1');
select com_acuse('whatsapp', 'X1', 'leido'); select com_acuse('whatsapp', 'X1', 'entregado');
select pg_temp.igual('un acuse atrasado no retrocede', 'leido', (select estado from com_mensajes where externo_id = 'X1'));
select com_salida_reservar('whatsapp') s \gset
select pg_temp.igual('después, lo del agente', 'Limpia en seco [1].', :'s'::jsonb->>'texto');
update com_mensajes set reservado_en = now() - interval '6 minutes' where id = (:'s'::jsonb->>'id')::uuid;
select com_salida_reservar('whatsapp') \gset x
select pg_temp.igual('un envío a medias no se repite solo', 'desconocido', (select estado from com_mensajes where id = (:'s'::jsonb->>'id')::uuid));

-- Una persona y el agente no contestan a la vez
select pg_temp.llega('whatsapp', '9@lid', '4b', 'otra');
select com_agente_responder((com_agente_reservar()->>'mensaje')::uuid, array['A medias']);
select com_salida_reservar('whatsapp')->>'id' s \gset
select pg_temp.como(4, format('select com_atender(%L, ''asumir'')', :'d'));
select com_salida_resultado(:'s', 'pendiente');
select pg_temp.igual('lo del agente no se reintenta si ya hay una persona', 'cancelado', (select estado from com_mensajes where id = :'s'));
select pg_temp.como(4, format('select com_atender(%L, ''devolver'')', :'d'));
select pg_temp.llega('whatsapp', '9@lid', '5', '¿y la potencia?');
select com_agente_reservar()->>'mensaje' m \gset
select pg_temp.u(40) id \gset
select pg_temp.igual('escribir es asumir', '', pg_temp.como(4, format('select com_escribir(%L, %L, ''Voy yo'', ''whatsapp'')', :'d', :'id')));
select pg_temp.como(4, format('select com_escribir(%L, %L, ''Voy yo'', ''whatsapp'')', :'d', :'id'));
select pg_temp.igual('repetir el envío no duplica', '1 asignada false 4', (select count(*)::text from com_mensajes where texto = 'Voy yo') || ' ' || pg_temp.estado(:'d'));
select com_agente_responder(:'m', array['Llego tarde']);
select pg_temp.igual('lo que tenía a medias queda como nota', 'nota null', (select direccion || ' ' || coalesce(canal, 'null') from com_mensajes where autor = 'agente' and texto like '%Llego tarde'));
select pg_temp.llega('whatsapp', '9@lid', '6', 'gracias');
select pg_temp.igual('lo siguiente ya no va al agente', 'asignada true 4 0', pg_temp.estado(:'d') || ' ' || (select count(*) from com_mensajes where agente = 'pendiente'));
select pg_temp.como(4, format('select com_escribir(%L, %L, ''nota interna'')', :'d', pg_temp.u(41)));
select pg_temp.igual('una nota no tiene canal ni estado de envío', 'nota null null', (select direccion || ' ' || coalesce(canal, 'null') || ' ' || coalesce(estado, 'null') from com_mensajes where id = pg_temp.u(41)));
select pg_temp.como(4, format('select com_atender(%L, ''solo_persona'')', :'d'));
select pg_temp.como(4, format('select com_atender(%L, ''resolver'')', :'d'));
select pg_temp.igual('resuelta', 'resuelta false', left(pg_temp.estado(:'d'), 14));
select pg_temp.llega('telegram', '77', 't1', 'otra cosa');
select pg_temp.igual('«solo persona» se conserva al volver a escribir', 'persona true -', pg_temp.estado(:'d'));
select pg_temp.igual('se asigna a quien puede atender', '', pg_temp.como(1, format('select com_atender(%L, ''asignar'', pg_temp.u(4))', :'d')));
select pg_temp.igual('y se le avisa', '1', (select count(*)::text from notifications where user_id = pg_temp.u(4) and type = 'com_asignada'));
select pg_temp.igual('a un técnico sin bandeja, no', 'rechazado', pg_temp.como(1, format('select com_atender(%L, ''asignar'', pg_temp.u(2))', :'d')));

-- Vínculos e historial: el mismo hilo desde la ficha
insert into projects(id, workspace_id, name) values (pg_temp.u(50), pg_temp.u(10), 'Red');
insert into work_orders(id, workspace_id, project_id, number, title, assigned_to) values (pg_temp.u(51), pg_temp.u(10), pg_temp.u(50), 'OT-7', 'Reparar', pg_temp.u(2));
select pg_temp.como(4, format('select com_vincular(%L, ''orden'', pg_temp.u(51))', :'d'));
select pg_temp.igual('desde la orden y desde la persona', '1 1 0', pg_temp.como(4, $$select jsonb_array_length(com_historial(pg_temp.u(10), 'orden', pg_temp.u(51))) || ' ' || jsonb_array_length(com_historial(pg_temp.u(10), 'persona', pg_temp.u(2))) || ' ' || jsonb_array_length(com_historial(pg_temp.u(10), 'persona', pg_temp.u(4)))$$));
select pg_temp.igual('otra empresa no ve el historial', '0', pg_temp.como(3, $$select jsonb_array_length(com_historial(pg_temp.u(10), 'persona', pg_temp.u(2)))$$));
select pg_temp.igual('no se enlaza lo que no es de la empresa', 'denegado', pg_temp.como(4, format('select com_vincular(%L, ''orden'', gen_random_uuid())', :'d')));
select pg_temp.igual('la ficha enseña el enlace y el trabajo abierto', 'OT-7 OT-7', pg_temp.como(4, format($$select (f#>>'{vinculos,0,numero}') || ' ' || (f#>>'{trabajos,0,numero}') from com_conversacion(%L) f$$, :'d')));
select pg_temp.como(4, 'select com_guardar_plantilla(pg_temp.u(10), null, ''Recibido'', ''Lo miramos.'')');
select pg_temp.igual('plantillas', '1 denegado', pg_temp.como(5, 'select jsonb_array_length(com_plantillas(pg_temp.u(10)))') || ' ' || pg_temp.como(5, 'select com_guardar_plantilla(pg_temp.u(10), null, ''x'', ''x'')'));

-- Ficheros
insert into com_adjuntos(mensaje_id, nombre, mime, ruta, estado) values (pg_temp.u(40), 'a', 'image/jpeg', pg_temp.u(10) || '/' || :'d' || '/a.jpg', 'listo');
insert into storage.objects(bucket_id, name) values ('comunicaciones', pg_temp.u(10) || '/' || :'d' || '/a.jpg');
select pg_temp.igual('el fichero lo ve quien ve la conversación', '1 0 0', pg_temp.como(4, 'select count(*) from storage.objects where bucket_id = ''comunicaciones''') || ' ' || pg_temp.como(2, 'select count(*) from storage.objects where bucket_id = ''comunicaciones''') || ' ' || pg_temp.como(3, 'select count(*) from storage.objects where bucket_id = ''comunicaciones'''));
insert into com_adjuntos(mensaje_id, nombre, mime, referencia) values (pg_temp.u(40), 'b', 'image/jpeg', '{}');
select count(*) from com_adjuntos_pendientes() \gset x
select pg_temp.igual('una descarga en marcha no se reparte dos veces', '1 0', :'xcount' || ' ' || (select count(*) from com_adjuntos_pendientes()));
delete from com_adjuntos where nombre = 'b';
select pg_temp.igual('no se envía un fichero de otra conversación', 'rechazado', pg_temp.como(4, format('select com_escribir(%L, gen_random_uuid(), '''', ''whatsapp'', ''{"ruta": "otra/ruta/a.jpg", "nombre": "a"}'')', :'d')));

-- Consumo por canal
insert into ia_operaciones(workspace_id, usuario_id, peticion, intento, funcion, gestion, tipo, modelo, computo, gratuito)
  select pg_temp.u(10), pg_temp.u(2), id, 1, 'consulta', 'propia', 'compatible', 'm', 0, true from agente_consultas where conversacion_id = :'d' limit 1;
select pg_temp.igual('cada operación lleva su canal y su conversación', 'whatsapp true', (select canal || ' ' || (conversacion_id = :'d') from ia_operaciones where workspace_id = pg_temp.u(10)));

-- Revocar corta en el acto, también lo que estaba en cola
select pg_temp.como(4, format('select com_escribir(%L, %L, ''pendiente'', ''telegram'')', :'d', pg_temp.u(42)));
select pg_temp.como(4, format('select com_revocar(%L)', (select id from com_identidades where canal = 'telegram' and activa)));
select pg_temp.igual('lo que estaba en cola se cancela', 'cancelado', (select estado from com_mensajes where id = pg_temp.u(42)));
select pg_temp.igual('y ese chat vuelve a ser un desconocido', 'true', (pg_temp.llega('telegram', '77', 't2', 'hola') <> :'d')::text);
select pg_temp.como(4, format('select com_atender(%L, ''devolver'')', :'d'));
delete from workspace_members where workspace_id = pg_temp.u(10) and user_id = pg_temp.u(2);
select pg_temp.llega('whatsapp', '9@lid', '7', 'limpieza');
select pg_temp.igual('al salir de la empresa el agente deja de contestar', 'revision true -', pg_temp.estado(:'d'));

-- Límites y salud del canal
update com_mensajes set estado = 'cancelado' where estado = 'pendiente';
select pg_temp.como(4, format('select com_escribir(%L, %L, ''uno'', ''whatsapp'')', :'d', pg_temp.u(43)));
update com_canales set por_minuto = 1 where tipo = 'whatsapp';
select pg_temp.igual('no pasa del límite por minuto', null, com_salida_reservar('whatsapp')::text);
update com_canales set por_minuto = 60 where tipo = 'whatsapp';
select com_estado_canal('whatsapp', 'error', null, 'x') || ' ' || com_estado_canal('whatsapp', 'error', null, 'x') toca \gset
select pg_temp.igual('una caída avisa y se reintenta con espera', 'true false 1', :'toca' || ' ' || (select count(*) from notifications where type = 'com_canal' and user_id = pg_temp.u(1)));
select pg_temp.igual('caído no envía', null, com_salida_reservar('whatsapp')::text);
select com_estado_canal('whatsapp', 'conectado');
select pg_temp.igual('y al volver sale lo pendiente', 'uno', com_salida_reservar('whatsapp')->>'texto');
select com_estado_canal('whatsapp', 'esperando_qr') qr \gset
select pg_temp.igual('esperando el QR no se reinicia', 'false', case when :'qr'::boolean then 'true' else 'false' end);
select com_estado_canal('whatsapp', 'conectado'); select com_estado_canal('whatsapp', 'arrancando'); select com_estado_canal('whatsapp', 'parado'); select com_estado_canal('whatsapp', 'error');
select pg_temp.igual('una caída que pasa por «arrancando» también avisa, una vez', '3', (select count(*)::text from notifications where type = 'com_canal' and user_id = pg_temp.u(1)));
update workspace_members set role = 'admin', role_template_id = null, module_permissions = null where workspace_id = pg_temp.u(10) and user_id = pg_temp.u(5);
select pg_temp.igual('quien administra atiende aunque su plantilla no lo diga', 'true false', com_puede_atender(pg_temp.u(10), pg_temp.u(5)) || ' ' || com_puede_atender(pg_temp.u(10), pg_temp.u(3)));
select pg_temp.como(1, 'select com_guardar_canal(pg_temp.u(10), ''whatsapp'', ''{"activo": false}'')');
select pg_temp.igual('apagado deja de recibir', null, pg_temp.llega('whatsapp', '9@lid', '8', 'x')::text);

-- Correo: el remitente se puede falsificar, así que no identifica, no recibe respuestas solas y no lo atiende el agente
insert into com_canales(workspace_id, tipo, estado, cuenta) values (pg_temp.u(10), 'correo', 'conectado', 'avisos@example.com');
select pg_temp.igual('el agente no se puede activar en el correo', 'rechazado', pg_temp.como(1, 'select com_guardar_canal(pg_temp.u(10), ''correo'', ''{"agente": true}'')'));
select pg_temp.como(1, 'select com_guardar_canal(pg_temp.u(10), ''correo'', ''{"activo": true}'')') \gset x
select pg_temp.llega('correo', 'com4@example.com', '<a@x>|com4@example.com', 'Sin luz', '{"alias": "Com4 <com4@example.com>", "correo": {"asunto": "Avería", "mensaje_id": "<a@x>"}}') e \gset
select pg_temp.igual('la dirección de un empleado no lo identifica ni se le contesta solo', 'revision true - - 1 no', pg_temp.estado(:'e') || ' ' || coalesce((select user_id::text from com_contactos c join com_conversaciones v on v.contacto_id = c.id where v.id = :'e'), '-') || ' ' || (select count(*) || ' ' || min(agente) from com_mensajes where conversacion_id = :'e'));
select pg_temp.igual('el mismo correo no entra dos veces', null, pg_temp.llega('correo', 'com4@example.com', '<a@x>|com4@example.com', 'Sin luz')::text);
select pg_temp.igual('no hay código para vincular el correo', 'rechazado', pg_temp.como(4, 'select com_codigo(pg_temp.u(10), ''correo'')'));
do $$ begin update com_identidades set verificada_en = now() where canal = 'correo'; raise exception 'FALLO: una dirección de correo ha quedado verificada'; exception when check_violation then raise notice 'bien: la base no admite una dirección verificada'; end $$;
select pg_temp.igual('no sale en «Mis canales»', 'false', pg_temp.como(1, $$select (com_mis_canales(pg_temp.u(10))::text like '%correo%')::text$$));
select pg_temp.igual('el panel enseña los tres canales', 'whatsapp telegram correo', pg_temp.como(1, $$select string_agg(c->>'tipo', ' ') from jsonb_array_elements(com_canales_panel(pg_temp.u(10))->'canales') c$$));
select pg_temp.como(4, format('select com_escribir(%L, %L, ''Vamos'', ''correo'')', :'e', pg_temp.u(60)));
select com_salida_reservar('correo') s \gset
select pg_temp.igual('la respuesta sigue el hilo', 'com4@example.com Re: Avería <a@x> <a@x>', concat_ws(' ', :'s'::jsonb->>'externo', :'s'::jsonb#>>'{correo,asunto}', :'s'::jsonb#>>'{correo,responde_a}', :'s'::jsonb#>>'{correo,referencias}'));
select com_salida_resultado(pg_temp.u(60), 'enviado', '<mr.60@example.com>');
select com_acuse('correo', '<mr.60@example.com>', 'fallido');
select pg_temp.igual('una devolución deja el envío como no entregado', 'fallido', (select estado from com_mensajes where id = pg_temp.u(60)));
select pg_temp.igual('el hilo trae el asunto', 'Avería', pg_temp.como(4, format($$select com_hilo(%L)#>>'{0,correo,asunto}'$$, :'e')));

-- El buzón se mira como mucho una vez por minuto y la posición no retrocede
select com_buzon() b \gset
select pg_temp.igual('primera lectura, con la fecha de conexión', '1 true', (:'b'::jsonb->>'desde') || ' ' || ((:'b'::jsonb->>'conectado') is not null));
select pg_temp.igual('no se entra otra vez enseguida', null, com_buzon()::text);
select com_buzon_avanzar(7, 5); select com_buzon_avanzar(7, 3);
select pg_temp.igual('no retrocede', '5', (select ultimo::text from com_canales where tipo = 'correo'));
select com_buzon_avanzar(8, 2);
select pg_temp.igual('salvo que el buzón renumere', '2 8', (select ultimo || ' ' || validez from com_canales where tipo = 'correo'));
select pg_temp.igual('nadie con sesión toca la lectura del buzón', 'denegado denegado', pg_temp.como(1, 'select com_buzon()') || ' ' || pg_temp.como(1, 'select com_buzon_avanzar(1, 1)'));

-- Un fichero que no se descargó se puede volver a pedir
insert into com_adjuntos(id, mensaje_id, nombre, mime, referencia, estado, intentos) select pg_temp.u(61), id, 'f', 'image/png', '{}', 'fallido', 5 from com_mensajes where conversacion_id = :'e' and direccion = 'entrante';
select pg_temp.igual('quien no está en la empresa, no', 'denegado', pg_temp.como(3, 'select com_reintentar_adjunto(pg_temp.u(61))'));
select pg_temp.como(4, 'select com_reintentar_adjunto(pg_temp.u(61))') \gset x
select pg_temp.igual('vuelve a la cola de descargas', 'pendiente 0', (select estado || ' ' || intentos from com_adjuntos where id = pg_temp.u(61)));

-- Tickets
insert into tickets(id, workspace_id, origen, id_externo, asunto) values (pg_temp.u(62), pg_temp.u(10), 'Operador', 'T-9', 'Corte');
insert into incidencias(id, workspace_id, numero, ticket_id, titulo) values (pg_temp.u(63), pg_temp.u(10), 900, pg_temp.u(62), 'Corte');
select pg_temp.como(4, format('select com_vincular(%L, ''ticket'', pg_temp.u(62))', :'e')) \gset x
select pg_temp.igual('la ficha enseña el ticket', 'ticket T-9', pg_temp.como(4, format($$select (f#>>'{vinculos,0,tipo}') || ' ' || (f#>>'{vinculos,0,numero}') from com_conversacion(%L) f$$, :'e')));
select pg_temp.igual('se ve desde el ticket y desde su incidencia', '1 1 0', pg_temp.como(4, $$select jsonb_array_length(com_historial(pg_temp.u(10), 'ticket', pg_temp.u(62))) || ' ' || jsonb_array_length(com_historial(pg_temp.u(10), 'incidencia', pg_temp.u(63)))$$) || ' ' || pg_temp.como(3, $$select jsonb_array_length(com_historial(pg_temp.u(10), 'ticket', pg_temp.u(62)))$$));
select pg_temp.igual('otra empresa no enlaza', 'denegado', pg_temp.como(3, format('select com_vincular(%L, ''ticket'', pg_temp.u(62))', :'e')));
select pg_temp.igual('un tipo inventado, tampoco', 'denegado', pg_temp.como(4, format('select com_vincular(%L, ''otro'', pg_temp.u(62))', :'e')));
select pg_temp.como(4, format('select com_vincular(%L, ''ticket'', pg_temp.u(62), true)', :'e')) \gset x
select pg_temp.igual('se quita el vínculo', '0', (select count(*)::text from com_vinculos where conversacion_id = :'e'));
-- Crear el ticket desde la conversación: el alta de MR-024 y el vínculo. Repetirlo no duplica nada.
do $$ begin for n in 1..2 loop
  perform pg_temp.como(4, format('select com_vincular(%L, ''ticket'', (select ticket_id from aviso_registrar(pg_temp.u(10), ''operador.example'', null, ''Sin luz'', %L, ''manual'', ''{"message_id": "com:1"}'')))',
    (select id from com_conversaciones where workspace_id = pg_temp.u(10) order by creado_en limit 1), 'texto ' || n));
end loop; end $$;
select pg_temp.igual('un ticket y un vínculo aunque se repita', '1 1', (select count(*) from tickets where asunto = 'Sin luz') || ' ' || (select count(*) from com_vinculos x join tickets t on t.id = x.ticket_id where t.asunto = 'Sin luz'));

\echo 'comunicaciones: correcto'
rollback;
