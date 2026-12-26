-- MR-018, MR-023 y MR-025. Datos y plazos inventados. Todo se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.rechaza(que text, orden text) returns void language plpgsql as $$
begin
  begin execute orden; exception when integrity_constraint_violation or check_violation or foreign_key_violation or unique_violation then
    raise notice 'bien: se rechaza %', que; return;
  end;
  raise exception 'FALLO: se admite %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('eeeeeeee-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id, email, aud, role) values (pg_temp.u(1), 'incidencias@example.com', 'authenticated', 'authenticated');
insert into public.users(id, email) values (pg_temp.u(1), 'incidencias@example.com') on conflict do nothing;
insert into workspaces(id, name, owner_id, timezone) values (pg_temp.u(2), 'A', pg_temp.u(1), 'Europe/Madrid');
insert into workspace_members(workspace_id, user_id, role) values (pg_temp.u(2), pg_temp.u(1), 'admin') on conflict do nothing;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true) \g /dev/null
insert into projects(id, workspace_id, name) values (pg_temp.u(3), pg_temp.u(2), 'Mantenimiento');
insert into zonas(id, workspace_id, nivel, nombre) values (pg_temp.u(4), pg_temp.u(2), 'operativa', 'Norte');
create function pg_temp.tipo(n text) returns uuid language sql as $$ select id from tipos_infraestructura where workspace_id = pg_temp.u(2) and nombre = n $$;

-- Activos
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id, zona_id, origen_id, destino_id) values
  (pg_temp.u(10), pg_temp.u(2), 'N-1', 'Nodo 1', 'nodo', pg_temp.tipo('Backhaul'), pg_temp.u(4), null, null),
  (pg_temp.u(11), pg_temp.u(2), 'N-2', 'Nodo 2', 'nodo', pg_temp.tipo('Backhaul'), pg_temp.u(4), null, null);
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id, zona_id, origen_id, destino_id) values (pg_temp.u(12), pg_temp.u(2), 'T-1', 'Tramo 1-2', 'tramo', pg_temp.tipo('Backhaul'), pg_temp.u(4), pg_temp.u(10), pg_temp.u(11));
select pg_temp.rechaza('un código repetido', $$insert into activos_red(workspace_id, codigo, nombre, clase, tipo_id) values (pg_temp.u(2), ' n-1 ', 'x', 'nodo', pg_temp.tipo('FTTH'))$$);
select pg_temp.rechaza('un tramo que acaba en un tramo', $$insert into activos_red(workspace_id, codigo, nombre, clase, tipo_id, origen_id) values (pg_temp.u(2), 'T-2', 'x', 'tramo', pg_temp.tipo('FTTH'), pg_temp.u(12))$$);
select pg_temp.rechaza('un nodo con extremos', $$update activos_red set origen_id = pg_temp.u(11) where codigo = 'N-1'$$);

-- Tickets
create function pg_temp.t(ext text, contenido text) returns text language sql as $$ select resultado from ticket_registrar(pg_temp.u(2), 'Operador', ext, 'Corte', contenido) $$;
select pg_temp.igual('ticket nuevo', 'nuevo', pg_temp.t('ABC-1', 'texto'));
select pg_temp.igual('el mismo correo dos veces no se duplica', 'repetido', pg_temp.t(' abc-1 ', 'texto'));
select pg_temp.igual('un reenvío distinto conserva el original', 'reenvio', pg_temp.t('ABC-1', 'texto corregido'));
select pg_temp.igual('hay un ticket con dos versiones', '1/2', (select count(distinct ticket_id) || '/' || count(*) from ticket_versiones where workspace_id = pg_temp.u(2)));
select pg_temp.igual('sin identificador va a revisión', 'nuevo', pg_temp.t('  ', 'otro'));
select pg_temp.igual('y se dice por qué', 'Falta el identificador del operador', (select motivo from tickets where workspace_id = pg_temp.u(2) and id_externo is null));
select pg_temp.rechaza('completar con el identificador de otro ticket', $$update tickets set id_externo = 'abc-1' where id_externo is null and workspace_id = pg_temp.u(2)$$);

-- Incidencias sin SLA: se registran y se ve que falta
create function pg_temp.inc(n int) returns incidencias language sql as $$ select * from incidencias where id = pg_temp.u(n) $$;
insert into incidencias(id, workspace_id, ticket_id, titulo, zona_id, tipo_id, inicio_en) select pg_temp.u(20), pg_temp.u(2), id, 'Corte', pg_temp.u(4), pg_temp.tipo('Backhaul'), now() - interval '3 hours' from tickets where id_externo = 'ABC-1' and workspace_id = pg_temp.u(2);
select pg_temp.igual('sin regla se registra y se avisa', '1 sin_regla 0', (pg_temp.inc(20)).numero || ' ' || (pg_temp.inc(20)).sla_estado || ' ' || (select count(*) from incidencia_plazos where incidencia_id = pg_temp.u(20)));
select pg_temp.igual('el ticket queda revisado', 'revisado', (select estado from tickets where id_externo = 'ABC-1' and workspace_id = pg_temp.u(2)));
select pg_temp.rechaza('otra incidencia del mismo ticket', $$insert into incidencias(workspace_id, ticket_id, titulo) select workspace_id, ticket_id, 'x' from incidencias where id = pg_temp.u(20)$$);
insert into incidencia_activos values (pg_temp.u(2), pg_temp.u(20), pg_temp.u(10)), (pg_temp.u(2), pg_temp.u(20), pg_temp.u(12));
select pg_temp.rechaza('borrar un activo afectado', 'delete from activos_red where id = pg_temp.u(12)');

-- Se configura el SLA y se aplica con la hora original
insert into calendarios(id, workspace_id, nombre, continuo) values (pg_temp.u(30), pg_temp.u(2), '24x7', true);
insert into sla_politicas(id, workspace_id, nombre) values (pg_temp.u(31), pg_temp.u(2), 'P');
select sla_guardar_borrador(pg_temp.u(2), pg_temp.u(31), null, pg_temp.u(30), now() - interval '1 day', '{"respuesta":60,"restablecimiento":240}') \g /dev/null
update sla_versiones set publicada_en = now() where politica_id = pg_temp.u(31);
insert into sla_asignaciones(workspace_id, politica_id, zona_id, vigente_desde) values (pg_temp.u(2), pg_temp.u(31), pg_temp.u(4), current_date - 2);
create function pg_temp.vence(n int, o text) returns text language sql as $$ select coalesce(round(extract(epoch from vence_en - now()) / 60)::text, 'nulo') from incidencia_plazos where incidencia_id = pg_temp.u(n) and objetivo = o $$;
select pg_temp.igual('se aplica después', 'ok', incidencia_aplicar_sla(pg_temp.u(20)));
select pg_temp.igual('cuenta desde el aviso: quedan 60 minutos', '60', pg_temp.vence(20, 'restablecimiento'));
select pg_temp.igual('la respuesta ya venció', '-120', pg_temp.vence(20, 'respuesta'));
select pg_temp.rechaza('aplicarlo dos veces', 'select incidencia_aplicar_sla(pg_temp.u(20))');
-- Una versión posterior no cambia lo aplicado
select sla_guardar_borrador(pg_temp.u(2), pg_temp.u(31), null, pg_temp.u(30), now() - interval '1 hour', '{"restablecimiento":5}') \g /dev/null
update sla_versiones set publicada_en = now() where politica_id = pg_temp.u(31) and publicada_en is null;
update incidencias set prioridad = 'urgent' where id = pg_temp.u(20);
select pg_temp.igual('la incidencia abierta conserva su plazo', '60', pg_temp.vence(20, 'restablecimiento'));
insert into incidencias(id, workspace_id, titulo, zona_id) values (pg_temp.u(21), pg_temp.u(2), 'Nueva', pg_temp.u(4));
select pg_temp.igual('la nueva usa la versión vigente', '2 5', (pg_temp.inc(21)).numero || ' ' || pg_temp.vence(21, 'restablecimiento'));

-- Pausa, objetivos y estados
select pg_temp.rechaza('pausar sin motivo', $$select incidencia_cambiar_estado(pg_temp.u(20), 'en_pausa')$$);
select incidencia_cambiar_estado(pg_temp.u(20), 'en_pausa', 'Sin acceso') \g /dev/null
select pg_temp.igual('en pausa no hay vencimiento', 'nulo', pg_temp.vence(20, 'restablecimiento'));
select pg_temp.igual('la pausa no salva lo ya vencido', '-120', pg_temp.vence(20, 'respuesta'));
update incidencia_pausas set desde = now() - interval '30 minutes' where incidencia_id = pg_temp.u(20);
select incidencia_cambiar_estado(pg_temp.u(20), 'en_curso') \g /dev/null
select pg_temp.igual('al reanudar se descuenta la pausa', '90', pg_temp.vence(20, 'restablecimiento'));
select incidencia_cumplir(pg_temp.u(20), 'respuesta', now() - interval '1 hour'), incidencia_cumplir(pg_temp.u(20), 'en_sitio') \g /dev/null
select pg_temp.igual('se anota un objetivo aunque no tenga plazo', 'nulo', pg_temp.vence(20, 'en_sitio'));
select pg_temp.rechaza('anotar dos veces', $$select incidencia_cumplir(pg_temp.u(20), 'respuesta')$$);
select pg_temp.rechaza('anotar antes del inicio', $$select incidencia_cumplir(pg_temp.u(20), 'definitivo', now() - interval '1 day')$$);
insert into work_orders(id, workspace_id, project_id, incidencia_id, number, title) values (pg_temp.u(40), pg_temp.u(2), pg_temp.u(3), pg_temp.u(20), 'OT-1', 'a'), (pg_temp.u(41), pg_temp.u(2), pg_temp.u(3), pg_temp.u(20), 'OT-2', 'b');
insert into work_orders(id, workspace_id, project_id, title, number) values (pg_temp.u(42), pg_temp.u(2), pg_temp.u(3), 'sin número', '');
select pg_temp.igual('la base de datos numera las órdenes', 'OT-00003', (select number from work_orders where id = pg_temp.u(42)));
select pg_temp.rechaza('número de orden repetido', $$insert into work_orders(workspace_id, project_id, number, title) values (pg_temp.u(2), pg_temp.u(3), 'OT-00003', 'x')$$);
update work_orders set status = 'cancelled' where id = pg_temp.u(40);
select pg_temp.igual('terminar una orden no cambia la incidencia', 'en_curso 90', (pg_temp.inc(20)).estado || ' ' || pg_temp.vence(20, 'restablecimiento'));
select pg_temp.rechaza('cerrar sin restablecer', $$select incidencia_cambiar_estado(pg_temp.u(20), 'cerrada')$$);
select incidencia_cambiar_estado(pg_temp.u(20), 'restablecida') \g /dev/null
select pg_temp.rechaza('cerrar con órdenes pendientes', $$select incidencia_cambiar_estado(pg_temp.u(20), 'cerrada')$$);
select pg_temp.rechaza('reabrir sin motivo', $$select incidencia_cambiar_estado(pg_temp.u(20), 'en_curso')$$);
select incidencia_cambiar_estado(pg_temp.u(20), 'en_curso', 'Vuelve a fallar') \g /dev/null
select pg_temp.igual('reabrir no reinicia el reloj', '90', pg_temp.vence(20, 'restablecimiento'));
update work_orders set status = 'cancelled' where id = pg_temp.u(41);
insert into work_orders(id, workspace_id, project_id, incidencia_id, number, title, status) values (pg_temp.u(43), pg_temp.u(2), pg_temp.u(3), pg_temp.u(20), 'OT-4', 'd', 'completed');
select incidencia_cambiar_estado(pg_temp.u(20), 'restablecida') \g /dev/null
select pg_temp.rechaza('cerrar con un parte sin aprobar', $$select incidencia_cambiar_estado(pg_temp.u(20), 'cerrada')$$);
select pg_temp.rechaza('sacar de la incidencia una orden sin aprobar', $$update work_orders set incidencia_id = null where id = pg_temp.u(43)$$);
update orden_revisiones set estado = 'aprobada' where work_order_id = pg_temp.u(43);
select incidencia_cambiar_estado(pg_temp.u(20), 'cerrada') \g /dev/null
select pg_temp.rechaza('reabrir la revisión con la incidencia cerrada', $$select revision_reabrir(pg_temp.u(43), 'x')$$);
select pg_temp.rechaza('una orden nueva en una incidencia cerrada', $$insert into work_orders(workspace_id, project_id, incidencia_id, number, title) values (pg_temp.u(2), pg_temp.u(3), pg_temp.u(20), 'OT-3', 'c')$$);
select pg_temp.igual('queda el historial con autor', '6 0', count(*) filter (where suceso = 'estado') || ' ' || count(*) filter (where autor_id is null)) from incidencia_eventos where incidencia_id = pg_temp.u(20);
select set_config('request.jwt.claims', '', true) \g /dev/null
delete from workspaces where id = pg_temp.u(2);
rollback;
\echo 'Incidencias: correcto'
