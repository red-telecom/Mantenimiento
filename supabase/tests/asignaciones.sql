-- MR-027. Datos inventados. Todo se deshace al terminar.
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

select pg_temp.igual('se crean cuadrillas', '2', pg_temp.como(1, $$insert into cuadrillas(id, workspace_id, nombre, vendor_id) values (pg_temp.u(20), pg_temp.u(10), 'Propia', null), (pg_temp.u(21), pg_temp.u(10), 'De A', pg_temp.u(12))$$));
select pg_temp.igual('no se repite el nombre', 'rechazado', pg_temp.como(1, $$insert into cuadrillas(workspace_id, nombre) values (pg_temp.u(10), ' propia ')$$));
select pg_temp.igual('un técnico no las crea', 'denegado', pg_temp.como(2, $$insert into cuadrillas(workspace_id, nombre) values (pg_temp.u(10), 'Otra')$$));
select pg_temp.igual('se añade a una persona', '1', pg_temp.como(1, $$insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(20), pg_temp.u(3))$$));

-- Asignar, ver y avisar
select pg_temp.igual('orden en borrador', '1', pg_temp.como(1, $$insert into work_orders(id, workspace_id, project_id, title, assigned_to) values (pg_temp.u(30), pg_temp.u(10), pg_temp.u(11), 'Empalme', pg_temp.u(2))$$));
select pg_temp.igual('el borrador no avisa', '0', pg_temp.avisos(2, 'orden_asignada'));
select pg_temp.igual('no se responde a un borrador', 'rechazado', pg_temp.como(2, 'select orden_responder(pg_temp.u(30), true)'));
select pg_temp.igual('emitir', '1', pg_temp.como(1, $$update work_orders set status = 'issued' where id = pg_temp.u(30)$$));
select pg_temp.igual('emitir avisa', '1', pg_temp.avisos(2, 'orden_asignada'));
select pg_temp.igual('quien la tiene la ve', '1', pg_temp.como(2, 'select 1 from work_orders'));
select pg_temp.igual('otro técnico no la ve', '0', pg_temp.como(3, 'select 1 from work_orders'));
select pg_temp.igual('ni su asignación', '0', pg_temp.como(3, 'select 1 from orden_asignaciones'));
select pg_temp.igual('otro técnico no la acepta', 'denegado', pg_temp.como(3, 'select orden_responder(pg_temp.u(30), true)'));
select pg_temp.igual('un técnico no se la pasa a otro', 'denegado', pg_temp.como(2, 'update work_orders set assigned_to = pg_temp.u(3) where id = pg_temp.u(30)'));
select pg_temp.igual('ni se la quita sin rechazarla', 'denegado', pg_temp.como(2, 'update work_orders set assigned_to = null where id = pg_temp.u(30)'));

-- Rechazar y reasignar
select pg_temp.igual('rechazar exige motivo', 'rechazado', pg_temp.como(2, 'select orden_responder(pg_temp.u(30), false, '' '')'));
select pg_temp.igual('rechazar', '1', pg_temp.como(2, 'select orden_responder(pg_temp.u(30), false, ''Sin fusionadora'')'));
select pg_temp.igual('queda sin asignar', 'true', (select (assigned_to is null)::text from work_orders where id = pg_temp.u(30)));
select pg_temp.igual('quien asignó recibe el rechazo', '1', pg_temp.avisos(1, 'orden_rechazada'));
select pg_temp.igual('quien rechaza deja de verla', '0', pg_temp.como(2, 'select 1 from work_orders'));
select pg_temp.igual('se reasigna a la cuadrilla', '1', pg_temp.como(1, 'update work_orders set cuadrilla_id = pg_temp.u(20) where id = pg_temp.u(30)'));
select pg_temp.igual('la cuadrilla la ve', '1', pg_temp.como(3, 'select 1 from work_orders'));
select pg_temp.igual('y recibe el aviso', '1', pg_temp.avisos(3, 'orden_asignada'));
select pg_temp.igual('empezar es aceptar', '1', pg_temp.como(3, $$update work_orders set status = 'in_progress' where id = pg_temp.u(30)$$));
select pg_temp.igual('un técnico no cancela', 'denegado', pg_temp.como(3, $$update work_orders set status = 'cancelled' where id = pg_temp.u(30)$$));
select pg_temp.igual('histórico con autor', 'rechazada,aceptada 2', pg_temp.hist(30) || ' ' || (select count(*) from orden_asignaciones where work_order_id = pg_temp.u(30) and asignada_por = pg_temp.u(1)));
select pg_temp.igual('editar otra cosa no crea asignación', '1', pg_temp.como(1, $$update work_orders set title = 'Empalme 2' where id = pg_temp.u(30)$$));
select pg_temp.igual('siguen siendo dos', 'rechazada,aceptada', pg_temp.hist(30));
select pg_temp.igual('nadie reescribe el histórico', 'denegado', pg_temp.como(1, 'update orden_asignaciones set motivo = null'));

-- Contratas
select pg_temp.igual('orden para la cuadrilla de A', '1', pg_temp.como(1, $$insert into work_orders(id, workspace_id, project_id, title, cuadrilla_id, status) values (pg_temp.u(31), pg_temp.u(10), pg_temp.u(11), 'Zanja', pg_temp.u(21), 'issued')$$));
select pg_temp.igual('hereda la contrata', pg_temp.u(12)::text, (select vendor_id::text from work_orders where id = pg_temp.u(31)));
select pg_temp.igual('no se mezclan contratas', 'rechazado', pg_temp.como(1, 'update work_orders set vendor_id = pg_temp.u(13) where id = pg_temp.u(31)'));
select pg_temp.igual('la oficina anota su respuesta', '1', pg_temp.como(1, 'select orden_responder(pg_temp.u(31), true)'));
select pg_temp.igual('orden para B', '1', pg_temp.como(1, $$insert into work_orders(id, workspace_id, project_id, title, vendor_id, status) values (pg_temp.u(32), pg_temp.u(10), pg_temp.u(11), 'Poste', pg_temp.u(13), 'issued')$$));
select pg_temp.igual('la contrata A solo ve lo suyo', '1/0', pg_temp.como(4, 'select 1 from portal_vendor_get_work_orders() where vendor_id = pg_temp.u(12)') || '/' || pg_temp.como(4, 'select 1 from portal_vendor_get_work_orders() where vendor_id <> pg_temp.u(12)'));
select pg_temp.igual('y no entra en las tablas', '0/0/0', pg_temp.como(4, 'select 1 from work_orders') || '/' || pg_temp.como(4, 'select 1 from orden_asignaciones') || '/' || pg_temp.como(4, 'select 1 from cuadrillas'));
select pg_temp.igual('ni responde por su cuenta', 'denegado', pg_temp.como(4, 'select orden_responder(pg_temp.u(31), false, ''x'')'));
select pg_temp.igual('cancelar', '1', pg_temp.como(1, $$update work_orders set status = 'cancelled' where id = pg_temp.u(32)$$));
select pg_temp.igual('una terminada no se reasigna', 'rechazado', pg_temp.como(1, 'update work_orders set vendor_id = pg_temp.u(12) where id = pg_temp.u(32)'));
rollback;
\echo asignaciones: correcto
