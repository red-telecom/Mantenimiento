-- Matriz de roles y pruebas negativas (MR-009). Datos sintéticos dentro de una transacción que siempre se revierte.
-- Uso: psql -v ON_ERROR_STOP=1 -U postgres -d postgres < supabase/tests/permisos.sql
\set ON_ERROR_STOP 1
begin;
create temp table persona (rol text primary key, id uuid default gen_random_uuid(), base workspace_member_role, plantilla text);
insert into persona(rol, base, plantilla) values
  ('admin','admin','Administrador'), ('coordinacion','project_manager','Coordinación'), ('oficina','project_manager','Oficina'),
  ('almacen','project_manager','Almacén'), ('tecnico','field_technician','Técnico'), ('contrata','vendor','Contrata'),
  ('cliente','client','Cliente'), ('auditor','project_manager','Auditor'),
  ('ajeno', null, null),         -- cuenta sin ningún espacio
  ('otro_admin', null, null);    -- administra otro espacio
insert into auth.users(id, email, aud, role) select id, rol || '@permisos.example.com', 'authenticated', 'authenticated' from persona;
insert into public.users(id, email) select id, rol || '@permisos.example.com' from persona on conflict (id) do nothing;
insert into workspaces(id, name, owner_id) values
  ('aaaaaaaa-0000-4000-8000-000000000001', 'Operador sintético', (select id from persona where rol = 'admin')),
  ('bbbbbbbb-0000-4000-8000-000000000001', 'Otro espacio', (select id from persona where rol = 'otro_admin'));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select 'aaaaaaaa-0000-4000-8000-000000000001', p.id, p.base, t.id from persona p
  join workspace_role_templates t on t.workspace_id = 'aaaaaaaa-0000-4000-8000-000000000001' and t.name = p.plantilla;
insert into workspace_members(workspace_id, user_id, role) values ('bbbbbbbb-0000-4000-8000-000000000001', (select id from persona where rol = 'otro_admin'), 'admin');

\set a '''aaaaaaaa-0000-4000-8000-000000000001'''
insert into projects(id, workspace_id, name) values ('aaaaaaaa-0000-4000-8000-000000000002', :a, 'Anillo');
insert into tasks(id, workspace_id, project_id, title, assigned_to) values
  ('aaaaaaaa-0000-4000-8000-000000000003', :a, 'aaaaaaaa-0000-4000-8000-000000000002', 'Asignada al técnico', (select id from persona where rol = 'tecnico')),
  ('aaaaaaaa-0000-4000-8000-000000000004', :a, 'aaaaaaaa-0000-4000-8000-000000000002', 'De otra persona', null);
insert into work_orders(id, workspace_id, project_id, number, title, assigned_to) values
  ('aaaaaaaa-0000-4000-8000-000000000005', :a, 'aaaaaaaa-0000-4000-8000-000000000002', 'OT-1', 'Asignada', (select id from persona where rol = 'tecnico')),
  ('aaaaaaaa-0000-4000-8000-000000000006', :a, 'aaaaaaaa-0000-4000-8000-000000000002', 'OT-2', 'De otra persona', null);
insert into inventory_items(id, workspace_id, name) values ('aaaaaaaa-0000-4000-8000-000000000007', :a, 'Bobina');
insert into project_inspections(id, workspace_id, project_id, name) values ('aaaaaaaa-0000-4000-8000-000000000008', :a, 'aaaaaaaa-0000-4000-8000-000000000002', 'Revisión');
insert into vendors(id, workspace_id, company_name) values ('aaaaaaaa-0000-4000-8000-000000000009', :a, 'Contrata sintética'), ('aaaaaaaa-0000-4000-8000-00000000000a', :a, 'Competidora');
insert into vendor_contacts(vendor_id, name, email, user_id) values ('aaaaaaaa-0000-4000-8000-000000000009', 'Contacto', 'contrata@permisos.example.com', (select id from persona where rol = 'contrata'));
insert into subcontracts(workspace_id, project_id, vendor_id, number, title) values (:a, 'aaaaaaaa-0000-4000-8000-000000000002', 'aaaaaaaa-0000-4000-8000-000000000009', 'SC-1', 'Zanja');
insert into assets(workspace_id, name) values (:a, 'Fusionadora');
insert into budget_items(workspace_id, project_id, name) values (:a, 'aaaaaaaa-0000-4000-8000-000000000002', 'Partida');
insert into file_attachments(workspace_id, project_id, file_name, file_url, file_size) values (:a, 'aaaaaaaa-0000-4000-8000-000000000002', 'plano.pdf', 'x', 1);
insert into time_entries(workspace_id, worker_id, project_id, date) select :a, id, 'aaaaaaaa-0000-4000-8000-000000000002', '2026-01-02' from persona where rol in ('tecnico', 'almacen');
insert into storage.objects(bucket_id, name) values ('project-files', 'aaaaaaaa-0000-4000-8000-000000000001/plano.pdf');
insert into storage.objects(bucket_id, name) values ('project-files', 'aaaaaaaa-0000-4000-8000-000000000001/restringido.jpg'), ('project-files', 'aaaaaaaa-0000-4000-8000-000000000001/thumbs/restringido.jpg');
insert into file_attachments(id, workspace_id, project_id, file_name, file_url, file_size, bucket, storage_path) values ('aaaaaaaa-0000-4000-8000-00000000000b', :a, 'aaaaaaaa-0000-4000-8000-000000000002', 'restringido.jpg', 'x', 1, 'project-files', 'aaaaaaaa-0000-4000-8000-000000000001/restringido.jpg');
insert into file_tags(id, workspace_id, name, visible_to_roles) values ('aaaaaaaa-0000-4000-8000-00000000000c', :a, 'Solo administración', '{*}');
insert into file_attachment_tags(file_attachment_id, file_tag_id) values ('aaaaaaaa-0000-4000-8000-00000000000b', 'aaaaaaaa-0000-4000-8000-00000000000c');

insert into zonas(id, workspace_id, nivel, superior_id, nombre) values
  ('aaaaaaaa-0000-4000-8000-000000000101', :a, 'comunidad', null, 'Comunidad sintética'),
  ('aaaaaaaa-0000-4000-8000-000000000102', :a, 'provincia', 'aaaaaaaa-0000-4000-8000-000000000101', 'Provincia sintética'),
  ('aaaaaaaa-0000-4000-8000-000000000103', :a, 'localidad', 'aaaaaaaa-0000-4000-8000-000000000102', 'Localidad sintética'),
  ('aaaaaaaa-0000-4000-8000-000000000104', :a, 'operativa', null, 'Anillo norte');
insert into zona_agrupaciones(workspace_id, operativa_id, zona_id) values (:a, 'aaaaaaaa-0000-4000-8000-000000000104', 'aaaaaaaa-0000-4000-8000-000000000103');
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde, vigente_hasta)
  select :a, 'aaaaaaaa-0000-4000-8000-000000000103', id, '2026-01-01', '2026-06-30' from tipos_infraestructura where workspace_id = :a;
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id) select :a, 'aaaaaaaa-0000-4000-8000-000000000101', id from tipos_infraestructura where workspace_id = :a and nombre = 'FTTH';

insert into sla_politicas(workspace_id, nombre) values (:a, 'Política sintética');
insert into sla_avisos(workspace_id, minutos) values (:a, 30);
insert into cuadrillas(id, workspace_id, nombre) values ('aaaaaaaa-0000-4000-8000-000000000301', :a, 'Cuadrilla sintética');
insert into cuadrilla_zonas(workspace_id, cuadrilla_id, zona_id) values (:a, 'aaaaaaaa-0000-4000-8000-000000000301', 'aaaaaaaa-0000-4000-8000-000000000101');
insert into orden_notas(id, workspace_id, work_order_id, texto, momento, autor_id) select v.id::uuid, :a, v.o::uuid, 'Nota sintética', now(), p.id from persona p,
  (values ('aaaaaaaa-0000-4000-8000-000000000501', 'aaaaaaaa-0000-4000-8000-000000000005'), ('aaaaaaaa-0000-4000-8000-000000000502', 'aaaaaaaa-0000-4000-8000-000000000006')) v(id, o) where p.rol = 'tecnico';
insert into fichas_tecnicas(workspace_id, nombre, campos) values (:a, 'Ficha sintética', '[{"clave":"a","texto":"A","clase":"texto","obligatorio":true}]');
insert into orden_fichas(workspace_id, work_order_id, ficha_id, nombre, obligatoria, campos) select n.workspace_id, n.work_order_id, f.id, f.nombre, true, f.campos from orden_notas n join fichas_tecnicas f using (workspace_id) on conflict do nothing;
insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, momento) select workspace_id, id, 'borrador', '{}', now() from orden_fichas;
insert into planes_preventivos(workspace_id, nombre, project_id, zona_id, cada, unidad, primera) select :a, 'Plan sintético', id, 'aaaaaaaa-0000-4000-8000-000000000101', 1, 'anio', '2090-01-01' from projects where workspace_id = :a limit 1;

insert into incidencias(id, workspace_id, titulo) values ('aaaaaaaa-0000-4000-8000-000000000201', :a, 'Con orden del técnico'), ('aaaaaaaa-0000-4000-8000-000000000202', :a, 'De otra persona');
update work_orders set incidencia_id = 'aaaaaaaa-0000-4000-8000-000000000201' where number = 'OT-1' and workspace_id = :a;
insert into tickets(id, workspace_id, origen, id_externo, asunto) values ('aaaaaaaa-0000-4000-8000-000000000211', :a, 'Operador', 'T-1', 'Corte');
insert into storage.objects(bucket_id, name) values ('tickets', 'aaaaaaaa-0000-4000-8000-000000000001/aaaaaaaa-0000-4000-8000-000000000211/1-aviso.eml');
insert into ticket_versiones(workspace_id, ticket_id, numero, asunto, contenido) values (:a, 'aaaaaaaa-0000-4000-8000-000000000211', 1, 'Corte', 'Original');
insert into activos_red(workspace_id, codigo, nombre, clase, tipo_id) select :a, 'N-1', 'Nodo', 'nodo', id from tipos_infraestructura where workspace_id = :a and nombre = 'FTTH';

insert into customers(id, workspace_id, company_name) values ('aaaaaaaa-0000-4000-8000-000000000301', :a, 'Cliente con nota');
insert into notes(workspace_id, entity_type, entity_id, content, author_id, author_name) select :a, t, e::uuid, 'Nota', id, 'x' from persona,
  (values ('project', 'aaaaaaaa-0000-4000-8000-000000000002'), ('customer', 'aaaaaaaa-0000-4000-8000-000000000301'), ('vendor', 'aaaaaaaa-0000-4000-8000-000000000009')) v(t, e) where rol = 'admin';

create temp table resultado (caso text, rol text, esperado text, obtenido text);
grant select on persona to authenticated;
-- Ejecuta como el rol indicado y revierte. Devuelve filas afectadas, o «denegado».
create function pg_temp.como(p_rol text, orden text) returns text language plpgsql as $$
declare n bigint; quien uuid := (select id from persona where rol = p_rol);
begin
  if p_rol = 'anon' then
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    set local role anon;
  else
    perform set_config('request.jwt.claims', json_build_object('sub', quien, 'role', 'authenticated', 'email', p_rol || '@permisos.example.com')::text, true);
    set local role authenticated;
  end if;
  if orden ~* '^select' then execute format('select count(*) from (%s) s', orden) into n;
  else execute orden; get diagnostics n = row_count; end if;
  raise exception using errcode = 'MR000', message = n;
exception
  when sqlstate 'MR000' then return sqlerrm;
  when insufficient_privilege then return 'denegado';
  -- Los disparadores de coherencia no ven el proyecto de un espacio al que no se tiene acceso.
  when raise_exception then if sqlerrm like 'Project % does not exist' or sqlerrm like 'Only workspace admins%' then return 'denegado'; end if; raise;
end $$;
create function pg_temp.caso(p_caso text, orden text, esperado jsonb) returns void language sql as $$
  insert into resultado select p_caso, key, value, pg_temp.como(key, replace(orden, '$yo', coalesce((select quote_literal(id) from persona where rol = key), 'null'))) from jsonb_each_text(esperado)
$$;

select pg_temp.caso('leer tareas', 'select 1 from tasks',
  '{"admin":"2","coordinacion":"2","oficina":"2","almacen":"2","tecnico":"1","contrata":"0","cliente":"0","auditor":"2","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('cambiar tareas', 'update tasks set title = ''x''',
  '{"admin":"2","coordinacion":"2","oficina":"2","almacen":"0","tecnico":"1","contrata":"0","cliente":"0","auditor":"0","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('borrar tareas', 'delete from tasks',
  '{"admin":"2","coordinacion":"2","almacen":"0","tecnico":"0","contrata":"0","auditor":"0","otro_admin":"0"}');
select pg_temp.caso('leer órdenes', 'select 1 from work_orders',
  '{"admin":"2","coordinacion":"2","oficina":"2","almacen":"2","tecnico":"1","contrata":"0","cliente":"0","auditor":"2","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('crear órdenes', 'insert into work_orders(workspace_id, project_id, number, title) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''aaaaaaaa-0000-4000-8000-000000000002'', ''OT-9'', ''x'')',
  '{"admin":"1","coordinacion":"1","oficina":"1","almacen":"denegado","tecnico":"denegado","contrata":"denegado","cliente":"denegado","auditor":"denegado","ajeno":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('borrar órdenes', 'delete from work_orders',
  '{"admin":"2","coordinacion":"2","oficina":"0","almacen":"0","tecnico":"0","contrata":"0","auditor":"0","otro_admin":"0"}');
select pg_temp.caso('leer almacén', 'select 1 from inventory_items',
  '{"admin":"1","coordinacion":"1","oficina":"1","almacen":"1","tecnico":"1","contrata":"0","cliente":"0","auditor":"1","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('cambiar almacén', 'update inventory_items set name = ''x''',
  '{"admin":"1","coordinacion":"0","oficina":"0","almacen":"1","tecnico":"0","contrata":"0","cliente":"0","auditor":"0","otro_admin":"0"}');
select pg_temp.caso('crear partes', 'insert into project_inspections(workspace_id, project_id, name) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''aaaaaaaa-0000-4000-8000-000000000002'', ''x'')',
  '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"1","almacen":"denegado","contrata":"denegado","cliente":"denegado","auditor":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('borrar partes', 'delete from project_inspections', '{"admin":"1","coordinacion":"1","oficina":"0","tecnico":"0","auditor":"0","contrata":"0"}');
select pg_temp.caso('leer subcontratas', 'select 1 from subcontracts', '{"admin":"1","oficina":"1","tecnico":"0","cliente":"0","auditor":"1","otro_admin":"0"}');
select pg_temp.caso('cambiar subcontratas', 'update subcontracts set title = ''x''', '{"admin":"1","coordinacion":"1","almacen":"0","tecnico":"0","contrata":"0","cliente":"0","auditor":"0"}');
select pg_temp.caso('leer contratas', 'select 1 from vendors', '{"admin":"2","coordinacion":"2","contrata":"1","tecnico":"0","cliente":"0","auditor":"2","otro_admin":"0"}');
select pg_temp.caso('leer presupuesto', 'select 1 from budget_items', '{"admin":"1","coordinacion":"1","oficina":"1","almacen":"0","tecnico":"0","contrata":"0","cliente":"0","auditor":"1","otro_admin":"0"}');
select pg_temp.caso('vista de presupuesto', 'select 1 from budget_item_labor_summary', '{"tecnico":"0","contrata":"0","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('leer equipos', 'select 1 from assets', '{"admin":"1","almacen":"1","tecnico":"1","contrata":"0","cliente":"0","auditor":"1","otro_admin":"0"}');
select pg_temp.caso('leer ficheros', 'select 1 from file_attachments', '{"admin":"2","oficina":"1","tecnico":"1","contrata":"0","cliente":"0","auditor":"1","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('leer un fichero restringido y su miniatura', 'select 1 from storage.objects where name like ''%restringido%''', '{"admin":"2","tecnico":"0","auditor":"0","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"0"}');
select pg_temp.caso('leer objetos de Storage', 'select 1 from storage.objects where name like ''%plano%''', '{"admin":"1","tecnico":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"0"}');
select pg_temp.caso('subir evidencia', 'insert into storage.objects(bucket_id, name) values (''project-files'', ''aaaaaaaa-0000-4000-8000-000000000001/foto.jpg'')',
  '{"admin":"1","oficina":"1","tecnico":"1","almacen":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('subir avatar ajeno', 'insert into storage.objects(bucket_id, name) values (''avatars'', ''users/00000000-0000-4000-8000-000000000000/a.jpg'')', '{"tecnico":"denegado","contrata":"denegado","ajeno":"denegado"}');
select pg_temp.caso('subir avatar propio', 'insert into storage.objects(bucket_id, name) values (''avatars'', ''users/'' || $yo || ''/a.jpg'')', '{"tecnico":"1","auditor":"1"}');
select pg_temp.caso('leer horas', 'select 1 from time_entries', '{"admin":"2","coordinacion":"2","tecnico":"1","almacen":"2","contrata":"0","auditor":"2","otro_admin":"0"}');
select pg_temp.caso('cambiar horas', 'update time_entries set date = ''2026-01-03''', '{"admin":"2","coordinacion":"2","tecnico":"1","almacen":"1","oficina":"0","auditor":"0","contrata":"0"}');

-- Zonas e infraestructura
select pg_temp.caso('leer zonas', 'select 1 from zonas', '{"admin":"4","coordinacion":"4","tecnico":"4","auditor":"4","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('crear zona', 'insert into zonas(workspace_id, nivel, nombre) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''operativa'', ''Nueva'')', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('desactivar zona', 'update zonas set activa = false', '{"admin":"4","coordinacion":"0","tecnico":"0","auditor":"0","contrata":"0","otro_admin":"0"}');
select pg_temp.caso('leer tipos de infraestructura', 'select 1 from tipos_infraestructura', '{"admin":"2","tecnico":"2","contrata":"0","cliente":"0","otro_admin":"2","ajeno":"0"}');
select pg_temp.caso('añadir un tercer tipo', 'insert into tipos_infraestructura(workspace_id, nombre) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''Radioenlace'')', '{"admin":"1","tecnico":"denegado","contrata":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('asignar infraestructura a una zona', 'insert into zona_infraestructuras(workspace_id, zona_id, tipo_id) select ''aaaaaaaa-0000-4000-8000-000000000001'', ''aaaaaaaa-0000-4000-8000-000000000103'', id from tipos_infraestructura where nombre = ''FTTH''', '{"admin":"1","tecnico":"denegado","contrata":"0","otro_admin":"denegado"}');

-- SLA
select pg_temp.caso('leer políticas de SLA', 'select 1 from sla_politicas', '{"admin":"1","coordinacion":"1","tecnico":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('ver la cobertura de SLA', 'select 1 from sla_cobertura(''aaaaaaaa-0000-4000-8000-000000000001'') limit 1', '{"admin":"1","coordinacion":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('leer avisos de SLA', 'select 1 from sla_avisos', '{"admin":"1","coordinacion":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('configurar avisos de SLA', 'insert into sla_avisos(workspace_id, minutos) values (''aaaaaaaa-0000-4000-8000-000000000001'', 5)', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('leer planes preventivos', 'select 1 from planes_preventivos', '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('cambiar planes preventivos', 'update planes_preventivos set nombre = ''x''', '{"admin":"1","coordinacion":"1","tecnico":"0","auditor":"0","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('leer zonas de cuadrilla', 'select 1 from cuadrilla_zonas', '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('quitar zonas de cuadrilla', 'delete from cuadrilla_zonas', '{"admin":"1","coordinacion":"1","tecnico":"0","auditor":"0","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('leer notas de campo', 'select 1 from orden_notas', '{"admin":"2","coordinacion":"2","oficina":"2","tecnico":"1","auditor":"2","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('leer orden_fichas', 'select 1 from orden_fichas', '{"admin":"2","coordinacion":"2","oficina":"2","tecnico":"1","auditor":"2","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('leer orden_ficha_historial', 'select 1 from orden_ficha_historial', '{"admin":"2","coordinacion":"2","oficina":"2","tecnico":"1","auditor":"2","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('leer fichas técnicas', 'select 1 from fichas_tecnicas', '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('cambiar fichas técnicas', 'update fichas_tecnicas set nombre = ''x''', '{"admin":"1","coordinacion":"1","tecnico":"0","auditor":"0","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('cambiar a mano la ficha de una orden', 'update orden_fichas set estado = ''entregada''', '{"admin":"denegado","coordinacion":"denegado","tecnico":"denegado","contrata":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('escribir notas sin pasar por campo', 'insert into orden_notas(id, workspace_id, work_order_id, texto, momento, autor_id) values (gen_random_uuid(), ''aaaaaaaa-0000-4000-8000-000000000001'', ''aaaaaaaa-0000-4000-8000-000000000005'', ''x'', now(), auth.uid())', '{"admin":"denegado","coordinacion":"denegado","tecnico":"denegado","contrata":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('anotar en su orden', 'select campo_aplicar(gen_random_uuid(), ''aaaaaaaa-0000-4000-8000-000000000005'', ''nota'', ''{"texto":"x"}'', now())', '{"admin":"1","coordinacion":"1","tecnico":"1","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('anotar en la orden de otra persona', 'select campo_aplicar(gen_random_uuid(), ''aaaaaaaa-0000-4000-8000-000000000006'', ''nota'', ''{"texto":"x"}'', now())', '{"admin":"1","tecnico":"denegado","contrata":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('leer operaciones de campo', 'select 1 from campo_operaciones', '{"admin":"denegado","tecnico":"denegado","anon":"denegado"}');
select pg_temp.caso('escribir conocimiento', 'insert into conocimientos(workspace_id, clase, titulo) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''pregunta'', ''x'')', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('consultar conocimiento', 'select agente_consultar(''aaaaaaaa-0000-4000-8000-000000000001'', ''empalme'')', '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"1","auditor":"1","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('guardar instrucciones del agente', 'select agente_guardar(''aaaaaaaa-0000-4000-8000-000000000001'', null, ''x'', null)', '{"admin":"1","coordinacion":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('leer instrucciones del agente', 'select 1 where agente_preparar(''aaaaaaaa-0000-4000-8000-000000000001'', ''empalme'') is not null', '{"admin":"1","coordinacion":"denegado","tecnico":"denegado","auditor":"1","contrata":"denegado","otro_admin":"denegado","anon":"denegado"}');
insert into agente_pruebas(workspace_id, autor_id, reglas, resultados, aciertos, total) select id, owner_id, 'x', '[]', 0, 0 from workspaces where id = 'aaaaaaaa-0000-4000-8000-000000000001';
select pg_temp.caso('leer las pruebas del agente', 'select 1 from agente_pruebas', '{"admin":"1","auditor":"1","coordinacion":"0","tecnico":"0","contrata":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('crear catálogos de partidas', 'insert into partida_catalogos(workspace_id, nombre, lado) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''x'', ''origen'')', '{"admin":"1","oficina":"1","coordinacion":"denegado","almacen":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('poner una guardia', 'insert into cuadrilla_disponibilidad(workspace_id, cuadrilla_id, tipo, desde, hasta) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''aaaaaaaa-0000-4000-8000-000000000301'', ''guardia'', now(), now() + interval ''1 hour'')', '{"admin":"1","coordinacion":"1","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('importar la red', 'select activos_importar(''aaaaaaaa-0000-4000-8000-000000000001'', ''[{"codigo":"N-1","nombre":"Otro"}]'', true)', '{"admin":"1","coordinacion":"1","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('ver la afectación', 'select activo_afectacion(id) from activos_red', '{"contrata":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('generar visitas a mano', 'select preventivo_generar()', '{"admin":"denegado","coordinacion":"denegado","tecnico":"denegado","anon":"denegado"}');
select pg_temp.caso('crear política de SLA', 'insert into sla_politicas(workspace_id, nombre) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''x'')', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","contrata":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('cambiar política de SLA', 'update sla_politicas set activa = false', '{"admin":"1","coordinacion":"0","tecnico":"0","auditor":"0","contrata":"0","otro_admin":"0"}');
select pg_temp.caso('calcular un vencimiento', 'select 1 where sla_vencimiento(null, now(), 1) is null', '{"tecnico":"1","anon":"denegado"}');
select pg_temp.caso('guardar un calendario', 'select calendario_guardar(''aaaaaaaa-0000-4000-8000-000000000001'', null, ''{"nombre":"x","zona_horaria":"Europe/Madrid","continuo":true,"activo":true}'')', '{"admin":"1","coordinacion":"denegado","tecnico":"denegado","contrata":"denegado","otro_admin":"denegado","anon":"denegado"}');

-- Incidencias, tickets y activos de red
select pg_temp.caso('leer incidencias', 'select 1 from incidencias', '{"admin":"2","coordinacion":"2","oficina":"2","tecnico":"1","auditor":"2","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('leer el historial de incidencias', 'select distinct incidencia_id from incidencia_eventos', '{"admin":"2","tecnico":"1","auditor":"2","contrata":"0","otro_admin":"0"}');
select pg_temp.caso('crear incidencia', 'insert into incidencias(workspace_id, titulo) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''x'')', '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('corregir incidencia', 'update incidencias set titulo = ''x''', '{"admin":"2","oficina":"2","tecnico":"0","auditor":"0","contrata":"0","cliente":"0","otro_admin":"0"}');
select pg_temp.caso('cambiar el estado a mano', 'update incidencias set estado = ''cerrada''', '{"admin":"denegado","tecnico":"denegado"}');
select pg_temp.caso('cambiar un plazo a mano', 'update incidencia_plazos set vence_en = now()', '{"admin":"denegado","tecnico":"denegado"}');
select pg_temp.caso('cambiar el estado', 'select incidencia_cambiar_estado(''aaaaaaaa-0000-4000-8000-000000000201'', ''en_curso'')', '{"admin":"1","coordinacion":"1","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('leer adjuntos de tickets', 'select 1 from storage.objects where bucket_id = ''tickets''',
  '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"0","contrata":"0","cliente":"0","auditor":"1","ajeno":"0","otro_admin":"0"}');
select pg_temp.caso('añadir adjuntos a un ticket', 'insert into storage.objects(bucket_id, name) values (''tickets'', ''aaaaaaaa-0000-4000-8000-000000000001/aaaaaaaa-0000-4000-8000-000000000211/2-foto.jpg'')',
  '{"admin":"1","coordinacion":"1","oficina":"1","tecnico":"denegado","contrata":"denegado","auditor":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('adjuntar a un ticket que no existe', 'insert into storage.objects(bucket_id, name) values (''tickets'', ''aaaaaaaa-0000-4000-8000-000000000001/suelto.jpg'')', '{"admin":"denegado"}');
select pg_temp.caso('cambiar un adjunto original', 'update storage.objects set name = ''x'' where bucket_id = ''tickets''', '{"admin":"0","oficina":"0"}');
select pg_temp.caso('vincular su orden a otra incidencia', 'update work_orders set incidencia_id = ''aaaaaaaa-0000-4000-8000-000000000202'' where number = ''OT-1''', '{"admin":"1","tecnico":"denegado"}');
select pg_temp.caso('leer tickets', 'select 1 from ticket_versiones', '{"admin":"1","oficina":"1","tecnico":"0","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('registrar un ticket', 'select * from ticket_registrar(''aaaaaaaa-0000-4000-8000-000000000001'', ''Operador'', ''T-2'', ''x'', ''y'')', '{"admin":"1","oficina":"1","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('cambiar el original de un ticket', 'update ticket_versiones set contenido = ''x''', '{"admin":"denegado","oficina":"denegado"}');
select pg_temp.caso('borrar un ticket', 'delete from tickets', '{"admin":"denegado","oficina":"denegado"}');
select pg_temp.caso('leer activos de red', 'select 1 from activos_red', '{"admin":"1","tecnico":"1","auditor":"1","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('cambiar activos de red', 'update activos_red set nombre = ''x''', '{"admin":"1","coordinacion":"1","tecnico":"0","auditor":"0","contrata":"0","cliente":"0","otro_admin":"0"}');
select pg_temp.caso('fijar el SLA por dentro', 'select incidencia_fijar_sla(''aaaaaaaa-0000-4000-8000-000000000201'')', '{"admin":"denegado","tecnico":"denegado"}');

-- Inteligencia artificial
select pg_temp.caso('leer ' || t || ' de IA', 'select 1 from ' || t, '{"admin":"denegado","tecnico":"denegado","anon":"denegado"}') from unnest(array['ia_operadores', 'ia_conexiones', 'ia_modelos', 'ia_operaciones', 'ia_tarifas', 'ia_presupuestos', 'conocimiento_vectores']) t;
select pg_temp.caso('ver el panel de IA', 'select 1 where ia_panel(''aaaaaaaa-0000-4000-8000-000000000001'') is not null', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('conectar un proveedor propio', 'select ia_guardar_conexion(''aaaaaaaa-0000-4000-8000-000000000001'', null, ''{"tipo":"openai","gestion":"propia","nombre":"x"}'')', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('conectar un proveedor del servicio sin ser quien lo presta', 'select ia_guardar_conexion(''aaaaaaaa-0000-4000-8000-000000000001'', null, ''{"tipo":"openrouter","gestion":"operador","nombre":"x"}'')', '{"admin":"denegado","tecnico":"denegado"}');
select pg_temp.caso('ver el coste de adquisición', 'select 1 where ia_economia(''aaaaaaaa-0000-4000-8000-000000000001'', ''2020-01-01'', ''2099-12-31'') is not null', '{"admin":"denegado","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('cambiar la tarifa', 'select ia_fijar_tarifa(''aaaaaaaa-0000-4000-8000-000000000001'', 1, null)', '{"admin":"denegado","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('nombrarse operador', 'insert into ia_operadores values (''aaaaaaaa-0000-4000-8000-000000000001'', $yo)', '{"admin":"denegado","tecnico":"denegado"}');
-- Comunicaciones: nada por tabla; la bandeja y los canales, según el rol.
select pg_temp.caso('leer ' || t || ' de comunicaciones', 'select 1 from ' || t, '{"admin":"denegado","coordinacion":"denegado","tecnico":"denegado","anon":"denegado"}') from unnest(array['com_canales', 'com_contactos', 'com_identidades', 'com_codigos', 'com_conversaciones', 'com_mensajes', 'com_adjuntos', 'com_eventos', 'com_vinculos', 'com_plantillas']) t;
select pg_temp.caso('ver la bandeja', 'select 1 where com_bandeja(''aaaaaaaa-0000-4000-8000-000000000001'') is not null', '{"admin":"1","coordinacion":"1","oficina":"1","auditor":"1","tecnico":"denegado","almacen":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('guardar una plantilla de mensaje', 'select com_guardar_plantilla(''aaaaaaaa-0000-4000-8000-000000000001'', null, ''x'', ''x'')', '{"admin":"1","coordinacion":"1","oficina":"1","auditor":"denegado","tecnico":"denegado","almacen":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('ver los canales', 'select 1 where com_canales_panel(''aaaaaaaa-0000-4000-8000-000000000001'') is not null', '{"admin":"1","auditor":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","almacen":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('configurar los canales', 'select 1 where com_exigir_canales(''aaaaaaaa-0000-4000-8000-000000000001'') is not null', '{"admin":"1","auditor":"denegado","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","almacen":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('vincular su propio canal', 'select 1 where com_mis_canales(''aaaaaaaa-0000-4000-8000-000000000001'') is not null', '{"admin":"1","tecnico":"1","auditor":"1","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('hacerse pasar por el servidor', 'select com_recibir(''whatsapp'', ''{}'')', '{"admin":"denegado","tecnico":"denegado","anon":"denegado"}');
select pg_temp.caso('ver el consumo de IA', 'select 1 where ia_consumo(''aaaaaaaa-0000-4000-8000-000000000001'', ''2020-01-01'', ''2099-12-31'') is not null', '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');

-- Notas
select pg_temp.caso('leer notas', 'select 1 from notes', '{"admin":"3","tecnico":"1","almacen":"2","auditor":"3","contrata":"0","cliente":"0","ajeno":"0","otro_admin":"0","anon":"denegado"}');
select pg_temp.caso('anotar en un proyecto', 'insert into notes(workspace_id, entity_type, entity_id, content, author_id, author_name) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''project'', ''aaaaaaaa-0000-4000-8000-000000000002'', ''x'', $yo, ''x'')', '{"admin":"1","tecnico":"1","almacen":"denegado","auditor":"denegado","contrata":"denegado","cliente":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('anotar en un cliente', 'insert into notes(workspace_id, entity_type, entity_id, content, author_id, author_name) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''customer'', ''aaaaaaaa-0000-4000-8000-000000000301'', ''x'', $yo, ''x'')', '{"oficina":"1","tecnico":"denegado","contrata":"denegado","cliente":"denegado"}');
select pg_temp.caso('cambiar la nota de otra persona', 'update notes set content = ''x''', '{"admin":"3","coordinacion":"0","tecnico":"0"}');

-- Escaladas de privilegios
select pg_temp.caso('nombrarse administrador de un espacio ajeno', 'insert into workspace_members(workspace_id, user_id, role) values (''aaaaaaaa-0000-4000-8000-000000000001'', $yo, ''admin'')', '{"ajeno":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('ascenderse', 'update workspace_members set role = ''admin'', role_template_id = null where user_id = $yo', '{"coordinacion":"0","tecnico":"0","almacen":"0","contrata":"0","auditor":"0"}');
select pg_temp.caso('ampliar una plantilla', 'update workspace_role_templates set is_admin = true', '{"admin":"10","coordinacion":"0","tecnico":"0","auditor":"0","contrata":"0","otro_admin":"10"}');
select pg_temp.caso('invitar', 'insert into workspace_invitations(workspace_id, email, role, token, expires_at) values (''aaaaaaaa-0000-4000-8000-000000000001'', ''x@permisos.example.com'', ''admin'', ''t'', now())',
  '{"admin":"1","coordinacion":"denegado","oficina":"denegado","tecnico":"denegado","contrata":"denegado","auditor":"denegado","otro_admin":"denegado"}');
select pg_temp.caso('crear un espacio', 'insert into workspaces(name, owner_id) values (''x'', $yo)', '{"admin":"1","coordinacion":"denegado","tecnico":"denegado","contrata":"denegado","ajeno":"denegado"}');
select pg_temp.caso('crear un espacio por RPC', 'select bootstrap_owner_workspace(''x'', ''other'', ''x'', null, ''Europe/Madrid'')', '{"tecnico":"denegado","contrata":"denegado","ajeno":"denegado"}');
select pg_temp.caso('registrar un pago', 'select record_document_payment(gen_random_uuid())', '{"admin":"denegado","tecnico":"denegado","ajeno":"denegado","anon":"denegado"}');
select pg_temp.caso('crear partida en espacio ajeno', 'select get_or_create_uncategorized_labor_item(''aaaaaaaa-0000-4000-8000-000000000002'', ''aaaaaaaa-0000-4000-8000-000000000001'')', '{"tecnico":"1","contrata":"denegado","ajeno":"denegado","otro_admin":"denegado","anon":"denegado"}');
select pg_temp.caso('clave de API', 'select create_workspace_api_key(''aaaaaaaa-0000-4000-8000-000000000001'', ''x'')', '{"ajeno":"denegado","anon":"denegado"}');

-- Revocación: al quitar la pertenencia se pierde el acceso con el mismo token.
delete from workspace_members where user_id = (select id from persona where rol = 'coordinacion');
select pg_temp.caso('tras la baja', 'select 1 from tasks', '{"coordinacion":"0"}');
-- Un cambio de plantilla se aplica al momento.
update workspace_members set role_template_id = (select id from workspace_role_templates where name = 'Auditor' and workspace_id = :a) where user_id = (select id from persona where rol = 'oficina');
select pg_temp.caso('tras pasar a auditor', 'update tasks set title = ''x''', '{"oficina":"0"}');

-- Ninguna función con privilegios queda abierta a anónimos, salvo las dos previas al acceso.
insert into resultado select 'funciones abiertas a anónimos', '-', 'get_workspace_invitation_by_token,portal_can_request_access',
  string_agg(proname, ',' order by proname) from pg_proc where pronamespace = 'public'::regnamespace and proowner = 'postgres'::regrole and has_function_privilege('anon', oid, 'execute');
insert into resultado select 'vistas que se saltan RLS', '-', 'ninguna', coalesce(string_agg(relname, ','), 'ninguna') from pg_class
  where relkind = 'v' and relnamespace = 'public'::regnamespace and not coalesce(reloptions::text like '%security_invoker=true%', false);

\pset format unaligned
\pset tuples_only on
select 'FALLO ' || caso || ' [' || rol || ']: esperado ' || esperado || ', obtenido ' || coalesce(obtenido, 'nada') from resultado where obtenido is distinct from esperado;
select count(*) || ' casos, ' || count(*) filter (where obtenido is distinct from esperado) || ' fallos' from resultado;
do $$ begin if exists (select 1 from resultado where obtenido is distinct from esperado) then raise exception 'La matriz de permisos no se cumple'; end if; end $$;
rollback;
