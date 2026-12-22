-- MR-041: envío diferido sin duplicados, conflictos, revocación y fotos. Se deshace al terminar.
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
insert into work_orders(id, workspace_id, project_id, number, title, status, assigned_to) values (pg_temp.u(50), pg_temp.u(10), pg_temp.u(11), 'O-1', 'O1', 'issued', pg_temp.u(2));
insert into work_orders(id, workspace_id, project_id, number, title, status, cuadrilla_id) values (pg_temp.u(51), pg_temp.u(10), pg_temp.u(11), 'O-2', 'O2', 'issued', pg_temp.u(30));

select pg_temp.igual('empezar sin cobertura guarda la hora real', 'hecha', pg_temp.campo(2, 100, 50, 'estado', '{"desde":"issued","hasta":"in_progress"}', now() - interval '3 hours'));
select pg_temp.igual('la hora es la del teléfono', 'true', (select (started_at = now() - interval '3 hours')::text from work_orders where id = pg_temp.u(50)));
select pg_temp.igual('reenviar no repite', 'repetida', pg_temp.campo(2, 100, 50, 'estado', '{"desde":"issued","hasta":"in_progress"}'));
select pg_temp.igual('otra persona no usa esa clave', 'denegado', pg_temp.campo(1, 100, 50, 'estado', '{"desde":"issued","hasta":"in_progress"}'));
select pg_temp.igual('una nota', 'hecha', pg_temp.campo(2, 101, 50, 'nota', '{"texto":" Medida -18 dBm "}'));
select pg_temp.igual('la nota reenviada no se duplica', 'repetida 1', pg_temp.campo(2, 101, 50, 'nota', '{"texto":"Medida -18 dBm"}') || ' ' || (select count(*) from orden_notas where work_order_id = pg_temp.u(50)));
select pg_temp.igual('quien no trabaja en la orden no escribe', 'denegado', pg_temp.campo(3, 102, 50, 'nota', '{"texto":"x"}'));
select pg_temp.igual('la contrata externa tampoco', 'denegado', pg_temp.campo(4, 103, 50, 'nota', '{"texto":"x"}'));
select pg_temp.igual('un reloj adelantado no crea horas futuras', 'hecha', pg_temp.campo(2, 104, 50, 'nota', '{"texto":"y"}', now() + interval '5 days'));
select pg_temp.igual('la hora queda en ahora', '0', (select count(*)::text from orden_notas where momento > now()));
select pg_temp.igual('coordinación la pausa', '1', pg_temp.como(1, format('update work_orders set status = ''on_hold'' where id = %L', pg_temp.u(50))));
select pg_temp.igual('terminar lo que otro pausó es un conflicto', 'La orden O-1 ha cambiado mientras tanto. Revísala y vuelve a intentarlo', pg_temp.campo(2, 105, 50, 'estado', '{"desde":"in_progress","hasta":"completed"}'));
select pg_temp.igual('y no la toca', 'on_hold', pg_temp.estado(50));
select pg_temp.igual('desde campo no se cancela', 'Desde campo no se puede pasar a ese estado', pg_temp.campo(2, 106, 50, 'estado', '{"desde":"on_hold","hasta":"cancelled"}'));
select pg_temp.igual('dos de la cuadrilla empiezan la misma orden', 'hecha hecha', pg_temp.campo(2, 107, 51, 'estado', '{"desde":"issued","hasta":"in_progress"}') || ' ' || pg_temp.campo(3, 108, 51, 'estado', '{"desde":"issued","hasta":"in_progress"}'));
select pg_temp.igual('se añade una foto', '1', pg_temp.foto(2, 50, 200));
select pg_temp.igual('la misma foto no entra dos veces', 'rechazado', pg_temp.foto(2, 50, 200));
select pg_temp.igual('una foto en una orden ajena', 'denegado', pg_temp.foto(3, 50, 201));
select pg_temp.igual('una ruta inventada', 'denegado', pg_temp.como(2, 'insert into storage.objects(bucket_id, name) values (''ordenes'', ''../x.jpg'')'));
select pg_temp.igual('la ve quien ve la orden', '1 0 0', pg_temp.como(2, 'select 1 from storage.objects where bucket_id = ''ordenes''') || ' ' || pg_temp.como(3, 'select 1 from storage.objects where bucket_id = ''ordenes''') || ' ' || pg_temp.como(4, 'select 1 from storage.objects where bucket_id = ''ordenes'''));
select pg_temp.igual('nadie borra una foto', 'denegado', pg_temp.como(1, 'delete from storage.objects where bucket_id = ''ordenes'''));
select pg_temp.igual('coordinación la reasigna', '1', pg_temp.como(1, format('update work_orders set assigned_to = %L where id = %L', pg_temp.u(3), pg_temp.u(50))));
select pg_temp.igual('lo pendiente de quien ya no la tiene se rechaza', 'denegado', pg_temp.campo(2, 109, 50, 'nota', '{"texto":"tarde"}'));
select pg_temp.igual('y deja de ver las notas', '0', pg_temp.como(2, 'select 1 from orden_notas'));
delete from workspace_members where user_id = pg_temp.u(3);
select pg_temp.igual('tras la baja no entra nada', 'denegado', pg_temp.campo(3, 110, 50, 'nota', '{"texto":"tarde"}'));
\echo 'campo: correcto'
rollback;
