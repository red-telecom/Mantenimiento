-- Datos sintéticos del recorrido. Solo CI.
\set e '''dddddddd-0000-4000-8000-000000000001'''
insert into public.users(id, email, display_name) values (:'admin', 'recorrido@example.com', 'Persona de prueba'), (:'tecnico', 'tecnico@example.com', 'Técnico de prueba')
  on conflict (id) do update set display_name = excluded.display_name;
insert into workspaces(id, name, owner_id, onboarding_completed) values (:e, 'Operador sintético', :'admin', true);
insert into workspace_members(workspace_id, user_id, role) values (:e, :'admin', 'admin'), (:e, :'tecnico', 'field_technician') on conflict do nothing;
update workspace_members set role_template_id = (select id from workspace_role_templates where workspace_id = :e and name = 'Técnico') where user_id = :'tecnico';
update public.users set active_workspace_id = :e where id in (:'admin', :'tecnico');
insert into customers(id, workspace_id, company_name) values ('dddddddd-0000-4000-8000-000000000002', :e, 'Operador mayorista de prueba');
insert into projects(id, workspace_id, name, client_id, address) values ('dddddddd-0000-4000-8000-000000000003', :e, 'Mantenimiento anillo norte', 'dddddddd-0000-4000-8000-000000000002', 'Calle Ficticia, 1');
insert into tasks(id, workspace_id, project_id, title, assigned_to, due_date) values
  ('dddddddd-0000-4000-8000-000000000004', :e, 'dddddddd-0000-4000-8000-000000000003', 'Revisar arqueta 12', :'tecnico', now() + interval '2 days'),
  ('dddddddd-0000-4000-8000-000000000005', :e, 'dddddddd-0000-4000-8000-000000000003', 'Medir atenuación del tramo A', :'admin', now() - interval '1 day');
insert into vendors(id, workspace_id, company_name) values ('dddddddd-0000-4000-8000-000000000006', :e, 'Contrata de prueba');
insert into fichas_tecnicas(id, workspace_id, nombre, campos) values ('dddddddd-0000-4000-8000-000000000301', :e, 'Comprobación sintética', '[{"clave":"pot","texto":"Potencia recibida","clase":"numero","unidad":"dBm","minimo":-27,"maximo":-8,"obligatorio":true},{"clave":"con","texto":"Conector","clase":"opcion","opciones":["SC/APC","LC/PC"],"obligatorio":false},{"clave":"limpio","texto":"Zona limpia","clase":"si_no","obligatorio":true},{"clave":"foto","texto":"Etiqueta","clase":"foto","obligatorio":false}]');
insert into work_orders(id, workspace_id, project_id, number, title, assigned_to) values ('dddddddd-0000-4000-8000-000000000007', :e, 'dddddddd-0000-4000-8000-000000000003', 'OT-1', 'Reparar corte de fibra', :'tecnico');
insert into cuadrillas(id, workspace_id, nombre) values ('dddddddd-0000-4000-8000-000000000014', :e, 'Cuadrilla norte');
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (:e, 'dddddddd-0000-4000-8000-000000000014', :'tecnico');
update work_orders set status = 'issued' where id = 'dddddddd-0000-4000-8000-000000000007';
insert into inventory_items(id, workspace_id, name, unit_of_measure) values ('dddddddd-0000-4000-8000-000000000008', :e, 'Cable de fibra de 48 hilos', 'meter');
insert into inventory_items(id, workspace_id, name, con_serie) values ('dddddddd-0000-4000-8000-000000000018', :e, 'ONT de prueba', true);
insert into almacenes(id, workspace_id, nombre, clase, cuadrilla_id) values ('dddddddd-0000-4000-8000-000000000401', :e, 'Almacén central', 'almacen', null), ('dddddddd-0000-4000-8000-000000000402', :e, 'Furgoneta 1', 'furgoneta', 'dddddddd-0000-4000-8000-000000000014');
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, almacen_id, almacen_destino_id, referencia, clave) values
  (:e, 'dddddddd-0000-4000-8000-000000000008', 'receive', 800, 'dddddddd-0000-4000-8000-000000000401', null, 'ALB-0', gen_random_uuid()),
  (:e, 'dddddddd-0000-4000-8000-000000000018', 'receive', 2, 'dddddddd-0000-4000-8000-000000000401', null, 'ALB-0', gen_random_uuid()),
  (:e, 'dddddddd-0000-4000-8000-000000000008', 'traslado', 150, 'dddddddd-0000-4000-8000-000000000401', 'dddddddd-0000-4000-8000-000000000402', null, gen_random_uuid());
insert into material_series(workspace_id, inventory_item_id, numero, almacen_id) select :e, 'dddddddd-0000-4000-8000-000000000018', n, 'dddddddd-0000-4000-8000-000000000401' from unnest(array['PRUEBA-0001', 'PRUEBA-0002']) n;
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, cuadrilla_id, work_order_id, referencia, clave) values
  (:e, 'dddddddd-0000-4000-8000-000000000008', 'receive', 500, null, null, null, null),
  (:e, 'dddddddd-0000-4000-8000-000000000008', 'entrega', 120.5, 'dddddddd-0000-4000-8000-000000000014', 'dddddddd-0000-4000-8000-000000000007', 'ALB-1', gen_random_uuid());
insert into assets(id, workspace_id, name) values ('dddddddd-0000-4000-8000-000000000009', :e, 'Fusionadora 1');
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values
  ('dddddddd-0000-4000-8000-000000000101', :e, 'comunidad', null, 'Comunidad de prueba'),
  ('dddddddd-0000-4000-8000-000000000102', :e, 'provincia', 'dddddddd-0000-4000-8000-000000000101', 'Provincia de prueba'),
  ('dddddddd-0000-4000-8000-000000000104', :e, 'operativa', null, 'Anillo norte');
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id) select :e, 'dddddddd-0000-4000-8000-000000000102', id from tipos_infraestructura where workspace_id = :e;
-- Sin regla a propósito: así se ve el aviso de cobertura de SLA.
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id) select :e, 'dddddddd-0000-4000-8000-000000000104', id from tipos_infraestructura where workspace_id = :e and nombre = 'FTTH';
insert into calendarios(id, workspace_id, nombre, continuo) values ('dddddddd-0000-4000-8000-000000000201', :e, 'Continuo de prueba', true);
insert into sla_politicas(id, workspace_id, nombre) values ('dddddddd-0000-4000-8000-000000000202', :e, 'Política de prueba');
insert into sla_versiones(id, workspace_id, politica_id, numero, calendario_id, vigente_desde) values ('dddddddd-0000-4000-8000-000000000203', :e, 'dddddddd-0000-4000-8000-000000000202', 1, 'dddddddd-0000-4000-8000-000000000201', now());
insert into sla_objetivos(workspace_id, version_id, objetivo, minutos) values (:e, 'dddddddd-0000-4000-8000-000000000203', 'respuesta', 90);
update sla_versiones set publicada_en = now() where workspace_id = :e;
insert into sla_asignaciones(workspace_id, politica_id, zona_id) values (:e, 'dddddddd-0000-4000-8000-000000000202', 'dddddddd-0000-4000-8000-000000000102');
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id, zona_id) select 'dddddddd-0000-4000-8000-000000000010', :e, 'ND-01', 'Nodo de prueba', 'nodo', id, 'dddddddd-0000-4000-8000-000000000102' from tipos_infraestructura where workspace_id = :e limit 1;
insert into tickets(id, workspace_id, origen, id_externo, asunto) values ('dddddddd-0000-4000-8000-000000000012', :e, 'Operador de prueba', 'TK-1', 'Corte de fibra'), ('dddddddd-0000-4000-8000-000000000013', :e, 'Operador de prueba', 'TK-2', 'Potencia baja');
insert into ticket_versiones(workspace_id, ticket_id, numero, asunto, contenido) select workspace_id, id, 1, asunto, 'Aviso sintético del recorrido.' from tickets where workspace_id = :e;
insert into incidencias(id, workspace_id, ticket_id, project_id, titulo, zona_id, prioridad, inicio_en) values ('dddddddd-0000-4000-8000-000000000011', :e, 'dddddddd-0000-4000-8000-000000000012', 'dddddddd-0000-4000-8000-000000000003', 'Corte de fibra en el anillo norte', 'dddddddd-0000-4000-8000-000000000102', 'high', now());
insert into incidencia_activos(workspace_id, incidencia_id, activo_id) values (:e, 'dddddddd-0000-4000-8000-000000000011', 'dddddddd-0000-4000-8000-000000000010');
update work_orders set incidencia_id = 'dddddddd-0000-4000-8000-000000000011' where id = 'dddddddd-0000-4000-8000-000000000007';
-- Preventivo: el plan queda para el futuro y la visita se pone a mano, con un identificador conocido.
insert into planes_preventivos(id, workspace_id, nombre, project_id, activo_id, cuadrilla_id, cada, unidad, primera, puntos) values ('dddddddd-0000-4000-8000-000000000015', :e, 'Revisión de nodos', 'dddddddd-0000-4000-8000-000000000003',
  'dddddddd-0000-4000-8000-000000000010', 'dddddddd-0000-4000-8000-000000000014', 3, 'mes', current_date + 60, '[{"texto":"Medir la potencia óptica","obligatorio":true},{"texto":"Fotografiar el armario","obligatorio":false}]');
insert into work_orders(id, workspace_id, project_id, number, title, status, cuadrilla_id, zona_id, scheduled_start, scheduled_end) values ('dddddddd-0000-4000-8000-000000000016', :e, 'dddddddd-0000-4000-8000-000000000003', 'OT-2', 'Preventivo: Revisión de nodos', 'issued',
  'dddddddd-0000-4000-8000-000000000014', 'dddddddd-0000-4000-8000-000000000102', current_date + time '08:00', current_date + time '10:00');
insert into visitas_preventivas(id, workspace_id, plan_id, periodo, fecha, work_order_id) values ('dddddddd-0000-4000-8000-000000000017', :e, 'dddddddd-0000-4000-8000-000000000015', current_date - 1, current_date, 'dddddddd-0000-4000-8000-000000000016');
insert into visita_aplazamientos(workspace_id, visita_id, antes, despues, motivo) values (:e, 'dddddddd-0000-4000-8000-000000000017', current_date - 1, current_date, 'Acceso cerrado');
insert into visita_puntos(workspace_id, visita_id, orden, texto, obligatorio, resultado, observacion) values (:e, 'dddddddd-0000-4000-8000-000000000017', 1, 'Medir la potencia óptica', true, 'bien', '-18,2 dBm'), (:e, 'dddddddd-0000-4000-8000-000000000017', 2, 'Fotografiar el armario', false, null, null);
insert into sla_avisos(workspace_id, objetivo, minutos) values (:e, 'respuesta', 30);
-- Red con posición y planificación: coordenadas inventadas.
update activos_red set latitud = 40.42, longitud = -3.70, cabecera = true where id = 'dddddddd-0000-4000-8000-000000000010';
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id, zona_id, latitud, longitud, estado) select 'dddddddd-0000-4000-8000-000000000018', :e, 'ND-02', 'Nodo sur de prueba', 'nodo', id, 'dddddddd-0000-4000-8000-000000000102', 40.40, -3.68, 'en_servicio' from tipos_infraestructura where workspace_id = :e and nombre = 'FTTH';
insert into activos_red(workspace_id, codigo, nombre, clase, tipo_id, origen_id, destino_id, trazado) select :e, 'TR-01', 'Tramo de prueba', 'tramo', id, 'dddddddd-0000-4000-8000-000000000010', 'dddddddd-0000-4000-8000-000000000018', '[[40.42,-3.70],[40.412,-3.70],[40.405,-3.685],[40.40,-3.68]]' from tipos_infraestructura where workspace_id = :e and nombre = 'FTTH';
insert into cuadrilla_disponibilidad(workspace_id, cuadrilla_id, tipo, desde, hasta, notas) values (:e, 'dddddddd-0000-4000-8000-000000000014', 'guardia', current_date + time '18:00', current_date + time '23:00', 'Guardia de prueba');
insert into skills(id, workspace_id, name) values ('dddddddd-0000-4000-8000-000000000019', :e, 'Fusión de fibra');
insert into cuadrilla_habilidades(workspace_id, cuadrilla_id, skill_id) values (:e, 'dddddddd-0000-4000-8000-000000000014', 'dddddddd-0000-4000-8000-000000000019');
-- Conocimiento técnico inventado.
insert into conocimientos(id, workspace_id, serie, clase, titulo, variantes, respuesta, global, estado, autor_id, publicado_por, publicado_en) values ('dddddddd-0000-4000-8000-000000000020', :e, 'dddddddd-0000-4000-8000-000000000021', 'pregunta',
  '¿Qué se comprueba al cerrar una arqueta de prueba?', '{cierre de arqueta}', 'Que la tapa queda nivelada y sin holgura. Respuesta sintética.', true, 'publicada', :'admin', :'admin', now());
insert into conocimiento_fragmentos(workspace_id, conocimiento_id, orden, texto, busca) select :e, id, 1, respuesta, vector_texto(titulo || ' ' || respuesta) from conocimientos where id = 'dddddddd-0000-4000-8000-000000000020';
insert into agente_instrucciones(workspace_id, numero, estado, texto, autor_id, publicado_por, publicado_en) values (:e, 1, 'publicada', 'Responde con pasos numerados.', :'admin', :'admin', now());
insert into agente_casos(workspace_id, pregunta, serie) values (:e, 'cierre de una arqueta', 'dddddddd-0000-4000-8000-000000000021');
-- Partidas inventadas.
insert into partida_catalogos(id, workspace_id, nombre, lado) values ('dddddddd-0000-4000-8000-000000000030', :e, 'Contrata de prueba', 'origen'), ('dddddddd-0000-4000-8000-000000000031', :e, 'Entrega de prueba', 'destino');
insert into partida_versiones(id, workspace_id, catalogo_id, numero, vigente_desde) values ('dddddddd-0000-4000-8000-000000000032', :e, 'dddddddd-0000-4000-8000-000000000030', 1, current_date), ('dddddddd-0000-4000-8000-000000000033', :e, 'dddddddd-0000-4000-8000-000000000031', 1, current_date);
insert into partidas(workspace_id, version_id, codigo, descripcion, unidad, precio) values (:e, 'dddddddd-0000-4000-8000-000000000032', 'PR-1', 'Tendido de prueba', 'm', null), (:e, 'dddddddd-0000-4000-8000-000000000033', 'EN-1', 'Entrega de tendido de prueba', 'km', 1.5);
update partida_versiones set publicada_en = now() where workspace_id = :e;
insert into equivalencias(id, workspace_id, origen_id, destino_id, numero, vigente_desde) values ('dddddddd-0000-4000-8000-000000000034', :e, 'dddddddd-0000-4000-8000-000000000030', 'dddddddd-0000-4000-8000-000000000031', 1, current_date);
insert into equivalencia_reglas(workspace_id, equivalencia_id, orden, origen, destino, nota) values (:e, 'dddddddd-0000-4000-8000-000000000034', 1, '[{"codigo":"PR-1","cantidad":1000}]', '[{"codigo":"EN-1","cantidad":1}]', 'Metros a kilómetros');
-- Una ficha entregada con una medida fuera de límites; la de la orden preventiva se rellena en el recorrido.
update orden_fichas set respuestas = '{"pot":-31.5,"con":"SC/APC","limpio":true}', estado = 'entregada', guardada_en = now() where work_order_id = 'dddddddd-0000-4000-8000-000000000007';
insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, momento) select workspace_id, id, estado, respuestas, now() from orden_fichas where estado = 'entregada';
-- Una orden ya terminada, para la cola de revisión de oficina.
insert into work_orders(id, workspace_id, project_id, number, title, status) values ('dddddddd-0000-4000-8000-000000000071', :e, 'dddddddd-0000-4000-8000-000000000003', 'OT-3', 'Revisión de empalmes', 'issued');
update orden_fichas set respuestas = '{"pot":-18,"limpio":true}', estado = 'entregada', guardada_en = now() where work_order_id = 'dddddddd-0000-4000-8000-000000000071';
update work_orders set status = 'in_progress' where id = 'dddddddd-0000-4000-8000-000000000071';
update work_orders set status = 'completed', completed_at = now() where id = 'dddddddd-0000-4000-8000-000000000071';
-- Todos los símbolos que puede llevar una nota, con emojis: ninguno debe salir en blanco ni pedirse a Google.
insert into orden_notas(id, workspace_id, work_order_id, texto, momento, autor_id) values ('dddddddd-0000-4000-8000-000000000040', :e, 'dddddddd-0000-4000-8000-000000000007',
  'áéíóú ÁÉÍÓÚ ü ñ Ñ ç ¿Qué? ¡Sí! «cita» “doble” … – — • − × ± ≤ ≥ ≠ ° º ª µ Ω λ € ² ³ ½ № → ✓ ✗ ★ 👍 ❤ 📎', now(), :'admin');
-- Comunicaciones: una persona identificada que habla con el agente y alguien que no se ha identificado. Todo inventado; el canal no tiene clave, así que nada sale.
insert into com_canales(workspace_id, tipo, activo, agente, cuenta, estado) values (:e, 'telegram', true, true, 'red_prueba_bot', 'conectado');
insert into com_contactos(id, workspace_id, user_id, nombre) values ('dddddddd-0000-4000-8000-000000000050', :e, :'tecnico', null), ('dddddddd-0000-4000-8000-000000000051', :e, null, 'Aviso de la calle');
insert into com_identidades(id, contacto_id, canal, externo, telefono, alias, verificada_en) values ('dddddddd-0000-4000-8000-000000000054', 'dddddddd-0000-4000-8000-000000000050', 'telegram', '900001', null, 'Técnico de prueba', now()),
  ('dddddddd-0000-4000-8000-000000000055', 'dddddddd-0000-4000-8000-000000000051', 'whatsapp', '34600000000@c.us', '+34600000000', 'Vecino', null);
insert into com_conversaciones(id, workspace_id, contacto_id, atencion, pendiente) values ('dddddddd-0000-4000-8000-000000000052', :e, 'dddddddd-0000-4000-8000-000000000050', 'agente', false), ('dddddddd-0000-4000-8000-000000000053', :e, 'dddddddd-0000-4000-8000-000000000051', 'revision', true);
insert into com_mensajes(conversacion_id, direccion, canal, identidad_id, autor, autor_id, texto, estado, error, creado_en) values
  ('dddddddd-0000-4000-8000-000000000052', 'entrante', 'telegram', 'dddddddd-0000-4000-8000-000000000054', 'contacto', null, '¿Qué se comprueba al cerrar una arqueta?', null, null, now() - interval '26 hours'),
  ('dddddddd-0000-4000-8000-000000000052', 'saliente', 'telegram', 'dddddddd-0000-4000-8000-000000000054', 'agente', null, 'Que la tapa queda nivelada y sin holgura.', 'leido', null, now() - interval '25 hours'),
  ('dddddddd-0000-4000-8000-000000000052', 'nota', null, null, 'persona', :'admin', 'Revisar con la contrata.', null, null, now() - interval '2 hours'),
  ('dddddddd-0000-4000-8000-000000000052', 'saliente', 'telegram', 'dddddddd-0000-4000-8000-000000000054', 'persona', :'admin', 'Mensaje que no ha salido.', 'fallido', 'El canal no respondió', now() - interval '1 hour'),
  ('dddddddd-0000-4000-8000-000000000052', 'entrante', 'telegram', 'dddddddd-0000-4000-8000-000000000054', 'contacto', null, 'Recibido, gracias.', null, null, now() - interval '5 minutes'),
  ('dddddddd-0000-4000-8000-000000000053', 'entrante', 'whatsapp', 'dddddddd-0000-4000-8000-000000000055', 'contacto', null, 'Hay un cable caído en la acera.', null, null, now() - interval '10 minutes');
insert into com_adjuntos(mensaje_id, nombre, mime, estado, transcripcion) select id, 'nota-de-voz.ogg', 'audio/ogg', 'fallido', 'Transcripción sintética.' from com_mensajes where texto = 'Recibido, gracias.';
insert into com_vinculos(conversacion_id, incidencia_id, creado_por) values ('dddddddd-0000-4000-8000-000000000052', 'dddddddd-0000-4000-8000-000000000011', :'admin');
insert into com_eventos(conversacion_id, autor_id, suceso, detalle) values ('dddddddd-0000-4000-8000-000000000052', :'admin', 'vincular', 'INC-1');
insert into com_plantillas(workspace_id, nombre, texto) values (:e, 'Recibido', 'Recibido. Lo revisamos y te contestamos.');
-- Dos meses de averías inventadas para que el panel de mando tenga evolución y periodo anterior. Las cinco últimas siguen abiertas, con un plazo de cada clase.
insert into incidencias(id, workspace_id, titulo, zona_id, prioridad, inicio_en)
  select ('dddddddd-0000-4000-8000-' || lpad((5000 + n)::text, 12, '0'))::uuid, :e, 'Avería sintética ' || n, ('dddddddd-0000-4000-8000-000000000' || case when n % 3 = 0 then '104' else '102' end)::uuid,
    (array['normal', 'high', 'low', 'urgent'])[1 + n % 4], now() - make_interval(hours => case when n > 85 then (91 - n) * 7 else (86 - n) * 17 + (n * 7) % 11 end) from generate_series(1, 90) n;
update incidencias set sla_estado = 'ok' where workspace_id = :e and titulo like 'Avería sintética%' and titulo <> 'Avería sintética 90';
delete from incidencia_plazos where incidencia_id in (select id from incidencias where workspace_id = :e and titulo like 'Avería sintética%');
insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, minutos, vence_en, cumplido_en)
  select i.workspace_id, i.id, o.objetivo, o.minutos, i.inicio_en + make_interval(mins => o.minutos), i.inicio_en + make_interval(mins => o.minutos * (30 + (i.numero * 37) % 90) / 100)
  from incidencias i cross join (values ('respuesta', 90), ('restablecimiento', 480)) o(objetivo, minutos)
  where i.workspace_id = :e and i.titulo like 'Avería sintética%' and i.inicio_en < now() - interval '36 hours';
insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, minutos, vence_en)
  select :e, ('dddddddd-0000-4000-8000-' || lpad((5000 + n)::text, 12, '0'))::uuid, 'restablecimiento', 480, now() + v from (values (86, interval '-2 hours'), (87, interval '40 minutes'), (88, interval '3 hours'), (89, interval '20 hours')) x(n, v);
update incidencias set estado = 'cerrada' where workspace_id = :e and titulo like 'Avería sintética%' and inicio_en < now() - interval '36 hours';
