-- MR-039. Datos inventados. Todo se deshace al terminar.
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
insert into cuadrillas(id, workspace_id, nombre) values (pg_temp.u(20), pg_temp.u(10), 'Q');
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(20), pg_temp.u(2));
insert into zonas(id, workspace_id, nivel, nombre) values (pg_temp.u(60), pg_temp.u(10), 'comunidad', 'Z');
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id, zona_id) select pg_temp.u(65), pg_temp.u(10), 'N1', 'Nodo', 'nodo', id, pg_temp.u(60) from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'Backhaul';
create function pg_temp.visitas(n int) returns text language sql as $$ select count(*) || coalesce(' ' || string_agg(v.periodo || ' ' || o.status, ', ' order by v.periodo), '') from visitas_preventivas v join work_orders o on o.id = v.work_order_id where v.plan_id = pg_temp.u(n) $$;
create function pg_temp.dia(f date) returns text language sql as $$ select preventivo_generar(f + time '12:00')::text $$;

select pg_temp.igual('un técnico no crea planes', 'denegado', pg_temp.como(2, $$insert into planes_preventivos(workspace_id, nombre, project_id, zona_id, cada, unidad, primera) values (pg_temp.u(10), 'X', pg_temp.u(11), pg_temp.u(60), 1, 'mes', '2030-01-31')$$));
select pg_temp.igual('se crea el plan', '1', pg_temp.como(1, $$insert into planes_preventivos(id, workspace_id, nombre, project_id, activo_id, cuadrilla_id, cada, unidad, primera, fin, antelacion_dias, puntos)
  values (pg_temp.u(40), pg_temp.u(10), 'Revisión', pg_temp.u(11), pg_temp.u(65), pg_temp.u(20), 1, 'mes', '2030-01-31', '2030-04-30', 5, '[{"texto":"Medir potencia","obligatorio":true},{"texto":"Foto","obligatorio":false}]')$$));
select pg_temp.igual('hereda la zona del activo', 'Z', (select z.nombre from planes_preventivos p join zonas z on z.id = p.zona_id where p.id = pg_temp.u(40)));
select pg_temp.igual('todavía no toca', '0', pg_temp.dia('2030-01-25'));
select pg_temp.igual('se genera con antelación', '1', pg_temp.dia('2030-01-26'));
select pg_temp.igual('una sola por periodo', '0', pg_temp.dia('2030-01-27'));
select pg_temp.igual('orden emitida a la cuadrilla', '1 2030-01-31 issued', pg_temp.visitas(40));
select pg_temp.igual('la cuadrilla recibe el aviso', '1', pg_temp.avisos(2, 'orden_asignada'));
select pg_temp.igual('fin de mes no se desplaza', '2', pg_temp.dia('2030-04-01'));
select pg_temp.igual('fechas correctas', '3 2030-01-31 issued, 2030-02-28 issued, 2030-03-31 issued', pg_temp.visitas(40));
select pg_temp.igual('respeta la fecha final', '1', pg_temp.dia('2031-01-01'));
select pg_temp.igual('no se cambia la periodicidad en uso', 'rechazado', pg_temp.como(1, 'update planes_preventivos set cada = 2 where id = pg_temp.u(40)'));

-- Lista de comprobación
create temp table x as select v.id as visita, v.work_order_id as orden, (select id from visita_puntos where visita_id = v.id and orden = 1) as p1, (select id from visita_puntos where visita_id = v.id and orden = 2) as p2 from visitas_preventivas v where v.periodo = '2030-01-31';
grant select on x to authenticated;
select pg_temp.igual('quien no la tiene no la ve', '0/denegado', pg_temp.como(3, 'select 1 from visita_puntos') || '/' || pg_temp.como(3, $$select preventivo_responder((select p1 from x), 'bien')$$));
select pg_temp.igual('la contrata externa tampoco', '0', pg_temp.como(4, 'select 1 from planes_preventivos'));
select pg_temp.igual('empezar', '1', pg_temp.como(2, $$update work_orders set status = 'in_progress' where id = (select orden from x)$$));
select pg_temp.igual('no se termina con puntos obligatorios sin responder', 'rechazado', pg_temp.como(2, $$update work_orders set status = 'completed' where id = (select orden from x)$$));
select pg_temp.igual('una anomalía pide descripción', 'rechazado', pg_temp.como(2, $$select preventivo_responder((select p1 from x), 'anomalia')$$));
select pg_temp.igual('la anomalía abre una incidencia', '1', pg_temp.como(2, $$select preventivo_responder((select p1 from x), 'anomalia', 'Potencia baja')$$));
select pg_temp.igual('repetir no la duplica', '1', pg_temp.como(2, $$select preventivo_responder((select p1 from x), 'anomalia', 'Potencia muy baja')$$));
select pg_temp.igual('incidencia vinculada al activo', 'Anomalía en preventivo: Medir potencia/1', (select min(titulo) || '/' || count(*) from incidencias i join incidencia_activos a on a.incidencia_id = i.id and a.activo_id = pg_temp.u(65)));
select pg_temp.igual('terminar', '1', pg_temp.como(2, $$update work_orders set status = 'completed' where id = (select orden from x)$$));
select pg_temp.igual('terminada no admite cambios', 'rechazado', pg_temp.como(2, $$select preventivo_responder((select p2 from x), 'bien')$$));

-- Aplazar
create temp table y as select id as visita, work_order_id as orden from visitas_preventivas where periodo = '2030-02-28';
grant select on y to authenticated;
select pg_temp.igual('un técnico no aplaza', 'denegado', pg_temp.como(2, $$select preventivo_aplazar((select visita from y), '2030-03-10', 'lluvia')$$));
select pg_temp.igual('hace falta motivo', 'rechazado', pg_temp.como(1, $$select preventivo_aplazar((select visita from y), '2030-03-10', ' ')$$));
select pg_temp.igual('se aplaza', '1', pg_temp.como(1, $$select preventivo_aplazar((select visita from y), '2030-03-10', 'lluvia')$$));
select pg_temp.igual('con su registro y la orden movida', '2030-02-28 2030-03-10 lluvia 2030-03-10', (select a.antes || ' ' || a.despues || ' ' || a.motivo || ' ' || o.scheduled_start::date from visita_aplazamientos a join y on y.visita = a.visita_id join work_orders o on o.id = y.orden));
select pg_temp.igual('no se genera otra por aplazarla', '0', pg_temp.dia('2031-01-01'));
select pg_temp.igual('un plan sin cuadrilla deja la orden en borrador', '1', pg_temp.como(1, $$insert into planes_preventivos(id, workspace_id, nombre, project_id, zona_id, cada, unidad, primera, fin) values (pg_temp.u(41), pg_temp.u(10), 'Suelto', pg_temp.u(11), pg_temp.u(60), 1, 'anio', current_date, current_date)$$));
select pg_temp.igual('y se genera al guardarlo', '1 ' || current_date || ' draft', pg_temp.visitas(41));
select pg_temp.igual('una lista mal formada se rechaza', 'rechazado', pg_temp.como(1, $$update planes_preventivos set puntos = '[{"texto":" "}]' where id = pg_temp.u(41)$$));
rollback;
\echo preventivo: correcto
