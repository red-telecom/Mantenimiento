-- Circuito sintético de mantenimiento: ningún dato es real. Recibe la variable «usuario».
begin;
insert into public.users (id, email) values (:'usuario', 'tecnica@example.com') on conflict (id) do nothing;
insert into public.workspaces (id, name) values ('11111111-1111-4111-8111-111111111111', 'Fibra Sintética Ñandú, S. L.');
insert into public.workspace_members (workspace_id, user_id) values ('11111111-1111-4111-8111-111111111111', :'usuario') on conflict do nothing;
insert into public.customers (id, workspace_id) values ('22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111');
insert into public.projects (id, workspace_id, name) values ('33333333-3333-4333-8333-333333333333', '11111111-1111-4111-8111-111111111111', 'Anillo troncal «Norte» · 48 FO');
insert into public.tasks (workspace_id, project_id, title)
  select '11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', format(E'Revisión de arqueta %s\nMedición: −21,5 dBm a 1550 nm', n) from generate_series(1, 200) n;
insert into public.work_orders (workspace_id, project_id, number, title) values
  ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', 'OT-0001', 'Corte de fibra: empalme de urgencia'),
  ('11111111-1111-4111-8111-111111111111', '33333333-3333-4333-8333-333333333333', 'OT-0002', 'Sustitución de caja ''CTO'' 1x16');
insert into public.inventory_items (workspace_id, name) values ('11111111-1111-4111-8111-111111111111', 'Bobina PKP 48 FO (m)');
insert into public.time_entries (workspace_id, worker_id, project_id, date) values ('11111111-1111-4111-8111-111111111111', :'usuario', '33333333-3333-4333-8333-333333333333', '2026-02-28');
select vault.create_secret('secreto sintético ✓', 'prueba_restauracion') as id \gset
commit;
