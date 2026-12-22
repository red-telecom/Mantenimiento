-- Datos sintéticos del recorrido. Solo CI.
\set e '''dddddddd-0000-4000-8000-000000000001'''
insert into public.users(id, email, display_name) values (:'admin', 'recorrido@example.com', 'Persona de prueba'), (:'tecnico', 'tecnico@example.com', 'Técnico de prueba')
  on conflict (id) do update set display_name = excluded.display_name;
insert into workspaces(id, name, owner_id, onboarding_completed) values (:e, 'Operador sintético', :'admin', true);
insert into workspace_members(workspace_id, user_id, role) values (:e, :'admin', 'admin'), (:e, :'tecnico', 'field_technician') on conflict do nothing;
update public.users set active_workspace_id = :e where id in (:'admin', :'tecnico');
insert into customers(id, workspace_id, company_name) values ('dddddddd-0000-4000-8000-000000000002', :e, 'Operador mayorista de prueba');
insert into projects(id, workspace_id, name, client_id, address) values ('dddddddd-0000-4000-8000-000000000003', :e, 'Mantenimiento anillo norte', 'dddddddd-0000-4000-8000-000000000002', 'Calle Ficticia, 1');
insert into tasks(id, workspace_id, project_id, title, assigned_to, due_date) values
  ('dddddddd-0000-4000-8000-000000000004', :e, 'dddddddd-0000-4000-8000-000000000003', 'Revisar arqueta 12', :'tecnico', now() + interval '2 days'),
  ('dddddddd-0000-4000-8000-000000000005', :e, 'dddddddd-0000-4000-8000-000000000003', 'Medir atenuación del tramo A', :'admin', now() - interval '1 day');
insert into vendors(id, workspace_id, company_name) values ('dddddddd-0000-4000-8000-000000000006', :e, 'Contrata de prueba');
insert into work_orders(id, workspace_id, project_id, number, title, assigned_to) values ('dddddddd-0000-4000-8000-000000000007', :e, 'dddddddd-0000-4000-8000-000000000003', 'OT-1', 'Reparar corte de fibra', :'tecnico');
insert into inventory_items(id, workspace_id, name) values ('dddddddd-0000-4000-8000-000000000008', :e, 'Bobina de fibra de 48 hilos');
insert into assets(id, workspace_id, name) values ('dddddddd-0000-4000-8000-000000000009', :e, 'Fusionadora 1');
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values
  ('dddddddd-0000-4000-8000-000000000101', :e, 'comunidad', null, 'Comunidad de prueba'),
  ('dddddddd-0000-4000-8000-000000000102', :e, 'provincia', 'dddddddd-0000-4000-8000-000000000101', 'Provincia de prueba'),
  ('dddddddd-0000-4000-8000-000000000104', :e, 'operativa', null, 'Anillo norte');
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id) select :e, 'dddddddd-0000-4000-8000-000000000102', id from tipos_infraestructura where workspace_id = :e;
insert into calendarios(id, workspace_id, nombre, continuo) values ('dddddddd-0000-4000-8000-000000000201', :e, 'Continuo de prueba', true);
insert into sla_politicas(id, workspace_id, nombre) values ('dddddddd-0000-4000-8000-000000000202', :e, 'Política de prueba');
insert into sla_versiones(id, workspace_id, politica_id, numero, calendario_id, vigente_desde) values ('dddddddd-0000-4000-8000-000000000203', :e, 'dddddddd-0000-4000-8000-000000000202', 1, 'dddddddd-0000-4000-8000-000000000201', now());
insert into sla_objetivos(workspace_id, version_id, objetivo, minutos) values (:e, 'dddddddd-0000-4000-8000-000000000203', 'respuesta', 90);
update sla_versiones set publicada_en = now() where workspace_id = :e;
insert into sla_asignaciones(workspace_id, politica_id, zona_id) values (:e, 'dddddddd-0000-4000-8000-000000000202', 'dddddddd-0000-4000-8000-000000000102');
