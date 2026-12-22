-- MR-019 a MR-021. Plazos inventados solo para probar el cálculo. Todo se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.rechaza(que text, orden text) returns void language plpgsql as $$
begin
  begin execute orden; exception when integrity_constraint_violation or check_violation or foreign_key_violation or unique_violation or exclusion_violation then
    raise notice 'bien: se rechaza %', que; return;
  end;
  raise exception 'FALLO: se admite %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('eeeeeeee-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id, email, aud, role) values (pg_temp.u(1), 'sla@example.com', 'authenticated', 'authenticated');
insert into public.users(id, email) values (pg_temp.u(1), 'sla@example.com') on conflict do nothing;
insert into workspaces(id, name, owner_id, timezone) values (pg_temp.u(2), 'A', pg_temp.u(1), 'Europe/Madrid');

-- Cálculo del vencimiento
insert into calendarios(id, workspace_id, nombre, continuo) values (pg_temp.u(10), pg_temp.u(2), '24x7', true), (pg_temp.u(11), pg_temp.u(2), 'Laborable', false);
insert into calendario_tramos(workspace_id, calendario_id, dia, desde, hasta) select pg_temp.u(2), pg_temp.u(11), d, x.a, x.b from generate_series(1, 5) d, (values (time '08:00', time '14:00'), ('16:00', '18:00')) x(a, b);
insert into calendario_festivos(workspace_id, calendario_id, fecha) values (pg_temp.u(2), pg_temp.u(11), '2026-01-06');
set local timezone = 'UTC';
create function pg_temp.v(cal int, inicio text, minutos int, pausas tstzmultirange default '{}') returns text language sql as $$
  select to_char(sla_vencimiento(pg_temp.u(cal), inicio::timestamp at time zone 'Europe/Madrid', minutos, pausas) at time zone 'Europe/Madrid', 'YYYY-MM-DD HH24:MI') $$;
create function pg_temp.pausa(a text, b text) returns tstzmultirange language sql as $$
  select tstzmultirange(tstzrange(a::timestamp at time zone 'Europe/Madrid', b::timestamp at time zone 'Europe/Madrid')) $$;
select pg_temp.igual('24x7 cruza el fin de semana', '2026-01-04 02:00', pg_temp.v(10, '2026-01-02 22:00', 28 * 60));
select pg_temp.igual('laborable salta mediodía', '2026-01-07 16:30', pg_temp.v(11, '2026-01-07 13:00', 90));
select pg_temp.igual('laborable salta fin de semana y festivo', '2026-01-07 09:00', pg_temp.v(11, '2026-01-02 17:00', 60 + 480 + 60));
select pg_temp.igual('aviso fuera de horario empieza al abrir', '2026-01-08 08:30', pg_temp.v(11, '2026-01-07 23:15', 30));
select pg_temp.igual('vence justo al cierre', '2026-01-07 18:00', pg_temp.v(11, '2026-01-07 08:00', 480));
select pg_temp.igual('cambio a horario de verano: 24 horas reales', '2026-03-29 13:00', pg_temp.v(10, '2026-03-28 12:00', 24 * 60));
select pg_temp.igual('la pausa aplaza el vencimiento', '2026-01-07 11:30', pg_temp.v(11, '2026-01-07 09:00', 60, pg_temp.pausa('2026-01-07 09:30', '2026-01-07 11:00')));
select pg_temp.igual('una pausa fuera de horario no regala tiempo', '2026-01-08 08:30', pg_temp.v(11, '2026-01-07 17:30', 60, pg_temp.pausa('2026-01-07 19:00', '2026-01-08 07:00')));
select pg_temp.igual('con la pausa abierta no hay vencimiento', null, pg_temp.v(11, '2026-01-07 09:00', 60, pg_temp.pausa('2026-01-07 09:30', null)));
select pg_temp.igual('con la pausa abierta, 24x7', null, pg_temp.v(10, '2026-01-07 09:00', 60, pg_temp.pausa('2026-01-07 09:30', null)));
select pg_temp.igual('vencido antes de la pausa', '2026-01-07 09:20', pg_temp.v(10, '2026-01-07 09:00', 20, pg_temp.pausa('2026-01-07 09:30', null)));

-- Versiones: lo publicado no se cambia
insert into sla_politicas(id, workspace_id, nombre) select pg_temp.u(20 + n), pg_temp.u(2), 'P' || n from generate_series(1, 6) n;
insert into sla_versiones(id, workspace_id, politica_id, numero, calendario_id, vigente_desde) select pg_temp.u(30 + n), pg_temp.u(2), pg_temp.u(20 + n), 1, pg_temp.u(11), '2026-01-01' from generate_series(1, 6) n;
select pg_temp.rechaza('publicar sin objetivos', 'update sla_versiones set publicada_en = now()');
insert into sla_objetivos(workspace_id, version_id, objetivo, minutos) select pg_temp.u(2), pg_temp.u(30 + n), o, 60 from generate_series(1, 6) n, unnest(array['respuesta', 'restablecimiento']) o;
update sla_versiones set publicada_en = now();
select pg_temp.rechaza('cambiar un objetivo publicado', 'update sla_objetivos set minutos = 1');
select pg_temp.rechaza('añadir un objetivo a lo publicado', $$insert into sla_objetivos(workspace_id, version_id, objetivo, minutos) values (pg_temp.u(2), pg_temp.u(31), 'definitivo', 5)$$);
select pg_temp.rechaza('borrar una versión publicada', 'delete from sla_versiones');
select pg_temp.rechaza('cambiar el horario en uso', $$update calendario_tramos set hasta = '19:00' where desde = '16:00'$$);
select pg_temp.rechaza('cambiar la zona horaria en uso', $$update calendarios set zona_horaria = 'Atlantic/Canary' where nombre = 'Laborable'$$);
select pg_temp.rechaza('una zona horaria inventada', $$insert into calendarios(workspace_id, nombre, zona_horaria) values (pg_temp.u(2), 'X', 'Marte/Olimpo')$$);
insert into calendario_festivos(workspace_id, calendario_id, fecha) values (pg_temp.u(2), pg_temp.u(11), '2027-01-01');
-- Una versión nueva sustituye a la anterior desde su fecha
insert into sla_versiones(id, workspace_id, politica_id, numero, calendario_id, vigente_desde) values (pg_temp.u(40), pg_temp.u(2), pg_temp.u(21), 2, pg_temp.u(10), '2026-07-01');
insert into sla_objetivos(workspace_id, version_id, objetivo, minutos) values (pg_temp.u(2), pg_temp.u(40), 'respuesta', 30);
update sla_versiones set publicada_en = now() where id = pg_temp.u(40);

-- Guardado de una vez desde la pantalla
create function pg_temp.horario(cal uuid) returns text language sql as $$
  select string_agg(dia || ' ' || to_char(desde, 'HH24:MI') || '-' || to_char(hasta, 'HH24:MI'), ', ' order by dia, desde) from calendario_tramos where calendario_id = cal $$;
create temp table c as select calendario_guardar(pg_temp.u(2), null, '{"nombre":"Tardes","zona_horaria":"Europe/Madrid","continuo":false,"activo":true}', '[{"dia":1,"desde":"16:00","hasta":"24:00"}]') as id;
select pg_temp.igual('calendario nuevo con su horario', '1 16:00-24:00', pg_temp.horario(id)) from c;
select pg_temp.rechaza('un horario con solape', format($$select calendario_guardar(pg_temp.u(2), %L, '{"nombre":"Otro","zona_horaria":"Europe/Madrid","continuo":false,"activo":true}', '[{"dia":2,"desde":"08:00","hasta":"12:00"},{"dia":2,"desde":"11:00","hasta":"13:00"}]')$$, id)) from c;
select pg_temp.igual('el rechazo deja el horario anterior', '1 16:00-24:00', pg_temp.horario(id)) from c;
create temp table b as select sla_guardar_borrador(pg_temp.u(2), pg_temp.u(21), null, c.id, '2026-09-01', '{"respuesta":30,"definitivo":600}') as id from c;
select sla_guardar_borrador(pg_temp.u(2), pg_temp.u(21), b.id, c.id, '2026-10-01', '{"respuesta":45}') from b, c \g /dev/null
select pg_temp.igual('el borrador se numera y se reescribe entero', '3 respuesta 45', (select v.numero || ' ' || string_agg(o.objetivo || ' ' || o.minutos, ',') from sla_versiones v join sla_objetivos o on o.version_id = v.id where v.id = b.id group by v.numero)) from b;
select pg_temp.rechaza('reescribir una versión publicada', format($$select sla_guardar_borrador(pg_temp.u(2), pg_temp.u(21), pg_temp.u(31), %L, '2026-10-01', '{"respuesta":1}')$$, id)) from c;

-- Qué regla se aplica: comunidad 50 > provincia 51 > localidades 52 y 53; operativa 54 agrupa la 52
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values
  (pg_temp.u(50), pg_temp.u(2), 'comunidad', null, 'C'), (pg_temp.u(51), pg_temp.u(2), 'provincia', pg_temp.u(50), 'P'),
  (pg_temp.u(52), pg_temp.u(2), 'localidad', pg_temp.u(51), 'L1'), (pg_temp.u(53), pg_temp.u(2), 'localidad', pg_temp.u(51), 'L2'),
  (pg_temp.u(54), pg_temp.u(2), 'operativa', null, 'O');
insert into zona_agrupaciones values (pg_temp.u(2), pg_temp.u(54), pg_temp.u(52));
create temp table t as select id, nombre from tipos_infraestructura where workspace_id = pg_temp.u(2);
insert into tipos_infraestructura(id, workspace_id, nombre, superior_id) select pg_temp.u(60), pg_temp.u(2), 'Troncal', id from t where nombre = 'Backhaul';
create function pg_temp.r(zona int, tipo text, prioridad text default null, momento timestamptz default '2026-05-01') returns text language sql as $$
  select estado || coalesce(' P' || (select nombre from sla_politicas where id = politica_id)::text, '') || coalesce(' v' || (select numero from sla_versiones where id = version_id), '')
  from sla_resolver(pg_temp.u(2), pg_temp.u(zona), (select id from tipos_infraestructura where workspace_id = pg_temp.u(2) and nombre = tipo), prioridad, momento) $$;
create function pg_temp.regla(politica int, zona int, tipo text, prioridad text default null) returns void language sql as $$
  insert into sla_asignaciones(workspace_id, politica_id, zona_id, tipo_id, prioridad, vigente_desde)
  values (pg_temp.u(2), pg_temp.u(20 + politica), pg_temp.u(zona), (select id from tipos_infraestructura where workspace_id = pg_temp.u(2) and nombre = tipo), prioridad, '2026-01-01') $$;
select pg_temp.igual('sin reglas no se inventa plazo', 'sin_regla', pg_temp.r(52, 'FTTH'));
select pg_temp.regla(1, 51, 'FTTH'), pg_temp.regla(2, 51, 'Backhaul') \g /dev/null
select pg_temp.igual('la localidad hereda de la provincia', 'ok PP1 v1', pg_temp.r(52, 'FTTH'));
select pg_temp.igual('cada tipo tiene su política', 'ok PP2 v1', pg_temp.r(52, 'Backhaul'));
select pg_temp.igual('el subtipo hereda del tipo', 'ok PP2 v1', pg_temp.r(52, 'Troncal'));
select pg_temp.igual('la comunidad no hereda de su provincia', 'sin_regla', pg_temp.r(50, 'FTTH'));
select pg_temp.igual('la versión depende de la fecha del aviso', 'ok PP1 v2', pg_temp.r(52, 'FTTH', null, '2026-08-01'));
select pg_temp.regla(3, 52, 'FTTH') \g /dev/null
select pg_temp.igual('excepción municipal', 'ok PP3 v1', pg_temp.r(52, 'FTTH'));
select pg_temp.igual('la excepción no afecta a otra localidad', 'ok PP1 v1', pg_temp.r(53, 'FTTH'));
select pg_temp.regla(4, 51, 'FTTH', 'high') \g /dev/null
select pg_temp.igual('provincia con prioridad gana a provincia', 'ok PP4 v1', pg_temp.r(53, 'FTTH', 'high'));
select pg_temp.igual('una regla gana en zona y otra en prioridad: conflicto', 'conflicto', pg_temp.r(52, 'FTTH', 'high'));
select pg_temp.regla(5, 54, 'Backhaul') \g /dev/null
select pg_temp.igual('zona operativa y provincia: conflicto', 'conflicto', pg_temp.r(52, 'Backhaul'));
-- Cobertura: la infraestructura se asigna a la provincia y se detectan los problemas de sus localidades
create function pg_temp.cob() returns text language sql as $$
  select coalesce(string_agg(z.nombre || ' ' || t.nombre || ' ' || c.estado || ' ' || array_to_string(c.prioridades, '+'), ', ' order by z.nombre, t.nombre, c.estado), 'todo claro')
  from sla_cobertura(pg_temp.u(2)) c join zonas z on z.id = c.zona_id join tipos_infraestructura t on t.id = c.tipo_id $$;
select pg_temp.igual('sin infraestructura no hay avisos', 'todo claro', pg_temp.cob());
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde) select pg_temp.u(2), pg_temp.u(51), id, '2026-01-01' from t where nombre in ('FTTH', 'Backhaul');
select pg_temp.igual('conflictos de una localidad', 'L1 Backhaul conflicto urgent+high+normal+low, L1 FTTH conflicto high', pg_temp.cob());
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde) select pg_temp.u(2), pg_temp.u(50), id, '2026-01-01' from t where nombre = 'FTTH';
select pg_temp.igual('zona sin regla', 'C FTTH sin_regla urgent+high+normal+low, L1 Backhaul conflicto urgent+high+normal+low, L1 FTTH conflicto high', pg_temp.cob());
select pg_temp.regla(6, null, null) \g /dev/null
select pg_temp.igual('la regla general cubre lo que faltaba', 'L1 Backhaul conflicto urgent+high+normal+low, L1 FTTH conflicto high', pg_temp.cob());
select pg_temp.igual('regla general donde no hay otra', 'ok PP6 v1', pg_temp.r(50, 'FTTH'));
select pg_temp.igual('la general cede ante la concreta', 'ok PP1 v1', pg_temp.r(53, 'FTTH'));
select pg_temp.igual('sin versión publicada en esa fecha', 'sin_version', (select estado from sla_resolver(pg_temp.u(2), pg_temp.u(50), null, null, '2026-01-01 00:00+01'::timestamptz - interval '0 seconds')));
select pg_temp.rechaza('dos reglas idénticas a la vez', $$select pg_temp.regla(2, 51, 'FTTH')$$);
delete from workspaces where id = pg_temp.u(2);
rollback;
\echo 'Motor de SLA: correcto'
