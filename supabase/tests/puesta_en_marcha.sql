-- MR-047: centro de puesta en marcha. Solo administración, estados reales y nada manual dado por cumplido. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('abababab-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 técnico; 3 coordinación; 4 administra otra empresa.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'marcha' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 4) n;
insert into public.users(id, email) select pg_temp.u(n), 'marcha' || n || '@example.com' from generate_series(1, 4) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1)), (pg_temp.u(20), 'B', pg_temp.u(4));
insert into workspace_members(workspace_id, user_id, role) values (pg_temp.u(10), pg_temp.u(1), 'admin'), (pg_temp.u(20), pg_temp.u(4), 'admin') on conflict do nothing;
delete from operacion_hitos;

create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  execute orden into r;
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
end $$;
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.estado(c text) returns text language sql as $$
  select pg_temp.como(1, format('select estado from puesta_en_marcha(%L) where clave = %L', pg_temp.u(10), c)) $$;
create function pg_temp.lista(n int) returns text language sql as $$
  select pg_temp.como(n, format('select count(*) from puesta_en_marcha(%L)', pg_temp.u(10))) $$;

select pg_temp.igual('sin configurar, nada de la configuración consta como cumplido', '0', pg_temp.como(1, format(
  $q$select count(*) from puesta_en_marcha(%L) where estado = 'cumplido' and clave <> 'tareas'$q$, pg_temp.u(10))));
select pg_temp.igual('sin segunda persona', 'pendiente', pg_temp.estado('aprobadores'));

insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (2, 'field_technician', 'Técnico'), (3, 'project_manager', 'Coordinación')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p;
select pg_temp.igual('dos personas', 'cumplido', pg_temp.estado('personas'));
select pg_temp.igual('coordinación es la segunda persona que aprueba', 'cumplido', pg_temp.estado('aprobadores'));
select pg_temp.igual('hay técnico', 'cumplido', pg_temp.estado('tecnicos'));

select pg_temp.igual('el técnico no la ve', 'denegado', pg_temp.lista(2));
select pg_temp.igual('coordinación no la ve', 'denegado', pg_temp.lista(3));
select pg_temp.igual('quien administra otra empresa no la ve', 'denegado', pg_temp.lista(4));
select pg_temp.igual('las anotaciones del servidor no se leen', 'denegado', pg_temp.como(1, 'select count(*) from operacion_hitos'));
select pg_temp.igual('ni se escriben', 'denegado', pg_temp.como(1, $q$insert into operacion_hitos(clave) values ('copia') returning clave$q$));
select pg_temp.igual('anónimo sin permiso', 'false', has_function_privilege('anon', 'public.puesta_en_marcha(uuid)', 'execute')::text);

insert into almacenes(workspace_id, nombre) values (pg_temp.u(10), 'Central');
insert into fichas_tecnicas(workspace_id, nombre, uso, campos) values (pg_temp.u(10), 'Parte sintético', 'parte', '[{"clave":"h","texto":"Trabajo","clase":"texto","obligatorio":true}]');
insert into cuadrillas(id, workspace_id, nombre) values (pg_temp.u(30), pg_temp.u(10), 'Norte');
select pg_temp.igual('una cuadrilla vacía no cuenta', 'pendiente', pg_temp.estado('cuadrillas'));
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(30), pg_temp.u(2));
select pg_temp.igual('con almacén, parte y cuadrilla', 'cumplido cumplido cumplido', pg_temp.estado('almacenes') || ' ' || pg_temp.estado('parte') || ' ' || pg_temp.estado('cuadrillas'));

select pg_temp.igual('sin copia anotada', 'pendiente', pg_temp.estado('copia'));
insert into operacion_hitos(clave, momento) values ('copia', now() - interval '3 days'), ('correo_prueba', now());
select pg_temp.igual('una copia antigua no vale', 'pendiente', pg_temp.estado('copia'));
update operacion_hitos set momento = now() where clave = 'copia';
select pg_temp.igual('copia y prueba de correo', 'cumplido cumplido', pg_temp.estado('copia') || ' ' || pg_temp.estado('correo'));
select pg_temp.igual('lo manual nunca se da por cumplido', '6 0', pg_temp.como(1, format(
  $q$select count(*) filter (where estado = 'manual') || ' ' || count(*) filter (where estado <> 'manual') from puesta_en_marcha(%L) where grupo = 'A comprobar a mano'$q$, pg_temp.u(10))));
select cron.schedule('prueba_sin_ejecutar', '0 0 1 1 *', 'select 1');
select pg_temp.igual('una tarea que nunca ha ejecutado no consta como correcta', 'pendiente', pg_temp.estado('tareas'));
rollback;
