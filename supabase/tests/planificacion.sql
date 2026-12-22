-- MR-040: disponibilidad, zonas, habilidades, capacidad y planificación en bloque. Se deshace al terminar.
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

create function pg_temp.planifica(n int, cambios jsonb, aceptar boolean default false) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  select coalesce(string_agg(clase || ':' || detalle, ' | ' order by clase, detalle), 'bien') into r from ordenes_planificar(cambios, aceptar);
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation then reset role; return sqlerrm;
end $$;
create function pg_temp.cambio(o int, c int, desde text, hasta text) returns jsonb language sql as $$
  select jsonb_build_object('orden', id, 'cuadrilla', pg_temp.u(c), 'inicio', desde, 'fin', hasta, 'visto', updated_at) from work_orders where id = pg_temp.u(o) $$;
create function pg_temp.plan(o int) returns text language sql as $$
  select coalesce((select nombre from cuadrillas where id = cuadrilla_id), '-') || ' ' || coalesce(to_char(scheduled_start at time zone 'UTC', 'DD HH24:MI'), '-') from work_orders where id = pg_temp.u(o) $$;
insert into zonas(id, workspace_id, nombre, nivel) values (pg_temp.u(19), pg_temp.u(10), 'Com', 'comunidad');
insert into zonas(id, workspace_id, nombre, nivel, superior_id) values (pg_temp.u(20), pg_temp.u(10), 'Norte', 'provincia', pg_temp.u(19)), (pg_temp.u(22), pg_temp.u(10), 'Sur', 'provincia', pg_temp.u(19));
insert into zonas(id, workspace_id, nombre, nivel, superior_id) values (pg_temp.u(21), pg_temp.u(10), 'Centro', 'localidad', pg_temp.u(20));
insert into cuadrillas(id, workspace_id, nombre, horas_dia) values (pg_temp.u(30), pg_temp.u(10), 'C1', 8), (pg_temp.u(31), pg_temp.u(10), 'C2', 8);
insert into cuadrillas(id, workspace_id, nombre, vendor_id) values (pg_temp.u(32), pg_temp.u(10), 'CA', pg_temp.u(12));
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(30), pg_temp.u(2));
insert into skills(id, workspace_id, name) values (pg_temp.u(40), pg_temp.u(10), 'Fusión');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
insert into work_orders(id, workspace_id, project_id, title, status, zona_id, estimated_hours)
  select pg_temp.u(n), pg_temp.u(10), pg_temp.u(11), 'O' || n, 'issued', case when n < 53 then pg_temp.u(21) end, case when n = 53 then 6 end from generate_series(50, 53) n;

select pg_temp.igual('un técnico no planifica', 'denegado', pg_temp.planifica(2, jsonb_build_array(pg_temp.cambio(50, 30, '2027-01-11 08:00Z', '2027-01-11 10:00Z'))));
select pg_temp.igual('planificar sin conflictos', 'bien', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(50, 30, '2027-01-11 08:00Z', '2027-01-11 10:00Z'))));
select pg_temp.igual('queda en su sitio', 'C1 11 08:00', pg_temp.plan(50));
select pg_temp.igual('el solape se avisa', 'solape:' || (select number from work_orders where id = pg_temp.u(50)) || ' · O50', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(51, 30, '2027-01-11 09:00Z', '2027-01-11 11:00Z'))));
select pg_temp.igual('y no cambia nada sin aceptarlo', '- -', pg_temp.plan(51));
select pg_temp.igual('acabar cuando empieza otra no es solape', 'bien', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(51, 30, '2027-01-11 10:00Z', '2027-01-11 11:00Z'))));
insert into cuadrilla_zonas(workspace_id, cuadrilla_id, zona_id) values (pg_temp.u(10), pg_temp.u(31), pg_temp.u(22));
insert into orden_habilidades(workspace_id, work_order_id, skill_id) values (pg_temp.u(10), pg_temp.u(52), pg_temp.u(40));
insert into cuadrilla_disponibilidad(workspace_id, cuadrilla_id, tipo, desde, hasta, notas) values (pg_temp.u(10), pg_temp.u(31), 'no_disponible', '2027-01-12 00:00Z', '2027-01-13 00:00Z', 'Formación');
select pg_temp.igual('zona, habilidad y ausencia', 'habilidad:Fusión | no_disponible:Formación | zona:Centro', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(52, 31, '2027-01-12 08:00Z', '2027-01-12 09:00Z'))));
insert into cuadrilla_zonas(workspace_id, cuadrilla_id, zona_id) values (pg_temp.u(10), pg_temp.u(31), pg_temp.u(20));
insert into cuadrilla_habilidades(workspace_id, cuadrilla_id, skill_id) values (pg_temp.u(10), pg_temp.u(31), pg_temp.u(40));
select pg_temp.igual('la zona superior incluye la localidad', 'bien', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(52, 31, '2027-01-13 08:00Z', '2027-01-13 09:00Z'))));
select pg_temp.igual('más horas de las que tiene la jornada', 'capacidad:9,0 h previstas de 8', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(53, 30, '2027-01-11 12:00Z', '2027-01-11 13:00Z'))));
select pg_temp.igual('en bloque, dos órdenes chocan entre sí', 'solape solape', regexp_replace(pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(51, 30, '2027-01-14 08:00Z', '2027-01-14 09:00Z'), pg_temp.cambio(53, 30, '2027-01-14 08:00Z', '2027-01-14 09:00Z'))), '^(solape):.* \| (solape):.*$', '\1 \2'));
select pg_temp.igual('y ninguna se mueve', 'C1 11 10:00 - -', pg_temp.plan(51) || ' ' || pg_temp.plan(53));
select pg_temp.igual('aceptar los conflictos los conserva a la vista', 'capacidad', left(pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(53, 30, '2027-01-11 12:00Z', '2027-01-11 13:00Z')), true), 9));
select pg_temp.igual('y esta vez sí se mueve', 'C1 11 12:00', pg_temp.plan(53));
select pg_temp.igual('una versión antigua se rechaza', 'true', (pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(50, 31, '2027-01-15 08:00Z', '2027-01-15 09:00Z') || '{"visto":"2020-01-01T00:00:00Z"}')) like 'Otra persona ha cambiado%')::text);
select pg_temp.igual('la cuadrilla de una contrata lleva su contrata', 'bien', pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(50, 32, '2027-01-15 08:00Z', '2027-01-15 09:00Z'))));
select pg_temp.igual('contrata puesta', pg_temp.u(12)::text, (select vendor_id::text from work_orders where id = pg_temp.u(50)));
update work_orders set status = 'cancelled' where id = pg_temp.u(50);
select pg_temp.igual('una orden terminada no se planifica', 'true', (pg_temp.planifica(1, jsonb_build_array(pg_temp.cambio(50, 30, '2027-01-15 08:00Z', '2027-01-15 09:00Z'))) like '%terminada')::text);
select pg_temp.igual('un técnico no cambia la disponibilidad', 'denegado', pg_temp.como(2, format('insert into cuadrilla_disponibilidad(workspace_id, cuadrilla_id, tipo, desde, hasta) values (%L, %L, ''guardia'', now(), now() + interval ''1 day'')', pg_temp.u(10), pg_temp.u(30))));
\echo 'planificacion: correcto'
rollback;
