-- MR-042. Datos y umbrales inventados. Todo se deshace al terminar.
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
-- Un plazo de 60 minutos continuo desde el inicio de cada incidencia.
insert into calendarios(id, workspace_id, nombre, continuo) values (pg_temp.u(50), pg_temp.u(10), 'C', true);
insert into sla_politicas(id, workspace_id, nombre) values (pg_temp.u(51), pg_temp.u(10), 'S');
insert into sla_versiones(id, workspace_id, politica_id, numero, calendario_id, vigente_desde) values (pg_temp.u(52), pg_temp.u(10), pg_temp.u(51), 1, pg_temp.u(50), '2026-01-01');
insert into sla_objetivos(workspace_id, version_id, objetivo, minutos) values (pg_temp.u(10), pg_temp.u(52), 'respuesta', 60), (pg_temp.u(10), pg_temp.u(52), 'restablecimiento', 240);
update sla_versiones set publicada_en = now() where id = pg_temp.u(52);
insert into sla_asignaciones(workspace_id, politica_id, vigente_desde) values (pg_temp.u(10), pg_temp.u(51), '2026-01-01');
insert into zonas(id, workspace_id, nivel, nombre) values (pg_temp.u(60), pg_temp.u(10), 'comunidad', 'Z');
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values (pg_temp.u(61), pg_temp.u(10), 'provincia', pg_temp.u(60), 'P');
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde, responsable_id) select pg_temp.u(10), pg_temp.u(60), id, '2026-01-01', pg_temp.u(3) from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'FTTH';
create function pg_temp.pasa(minutos int) returns text language sql as $$ select sla_avisar(now() + make_interval(mins => minutos))::text $$;

select pg_temp.igual('sin permiso de ajustes no se configuran', 'denegado', pg_temp.como(2, $$insert into sla_avisos(workspace_id, minutos) values (pg_temp.u(10), 15)$$));
select pg_temp.igual('se configura', '1', pg_temp.como(1, $$insert into sla_avisos(id, workspace_id, objetivo, minutos) values (pg_temp.u(70), pg_temp.u(10), 'respuesta', 15)$$));
select pg_temp.igual('no se repite', 'rechazado', pg_temp.como(1, $$insert into sla_avisos(workspace_id, objetivo, minutos) values (pg_temp.u(10), 'respuesta', 15)$$));
select pg_temp.igual('nadie lanza los avisos a mano', 'denegado', pg_temp.como(1, 'select sla_avisar()'));
insert into incidencias(id, workspace_id, titulo, responsable_id) values (pg_temp.u(80), pg_temp.u(10), 'Corte', pg_temp.u(2));
select pg_temp.igual('todavía no toca', '0', pg_temp.pasa(44));
select pg_temp.igual('avisa a falta de 15 minutos', '1', pg_temp.pasa(46));
select pg_temp.igual('a quien responde', '1', pg_temp.avisos(2, 'sla_aviso'));
select pg_temp.igual('no repite', '0', pg_temp.pasa(47));
select pg_temp.igual('queda en la incidencia', '1', (select count(*)::text from incidencia_eventos where incidencia_id = pg_temp.u(80) and suceso = 'aviso'));
-- Escalado al rol de administración diez minutos después de vencer
insert into sla_avisos(id, workspace_id, objetivo, minutos, rol_id) select pg_temp.u(71), pg_temp.u(10), 'respuesta', -10, id from workspace_role_templates where workspace_id = pg_temp.u(10) and name = 'Administrador';
select pg_temp.igual('no escala antes', '0', pg_temp.pasa(65));
select pg_temp.igual('escala', '1', pg_temp.pasa(71));
select pg_temp.igual('al rol elegido', '1', pg_temp.avisos(1, 'sla_aviso'));
select pg_temp.igual('dice que está fuera de plazo', '1', (select count(*)::text from notifications where user_id = pg_temp.u(1) and type = 'sla_aviso' and title like '%respuesta fuera de plazo'));
-- Un aviso previo que llega tarde no se manda; lo cumplido y lo pausado tampoco
insert into incidencias(id, workspace_id, titulo, zona_id, tipo_id) select pg_temp.u(81), pg_temp.u(10), 'Otra', pg_temp.u(61), id from tipos_infraestructura where workspace_id = pg_temp.u(10) and nombre = 'FTTH';
update sla_avisos set activo = false where id = pg_temp.u(71);
select pg_temp.igual('un aviso previo ya vencido no sirve', '0', pg_temp.pasa(61));
select pg_temp.como(1, $$select incidencia_cambiar_estado(pg_temp.u(81), 'en_pausa', 'espera')$$) \g /dev/null
select pg_temp.igual('en pausa no avisa', '0', pg_temp.pasa(50));
select pg_temp.como(1, $$select incidencia_cambiar_estado(pg_temp.u(81), 'en_curso')$$) \g /dev/null
select pg_temp.igual('al reanudar vuelve a contar', '1', pg_temp.pasa(50));
select pg_temp.igual('sin responsable propio, el de la zona superior', '1', pg_temp.avisos(3, 'sla_aviso'));
insert into sla_avisos(id, workspace_id, objetivo, minutos) values (pg_temp.u(72), pg_temp.u(10), 'restablecimiento', 60);
select pg_temp.como(1, $$select incidencia_cumplir(pg_temp.u(81), 'restablecimiento')$$) \g /dev/null
select pg_temp.igual('lo cumplido no avisa', '1', pg_temp.pasa(200));
-- Un fallo no arrastra a los demás y se reintenta
create function pg_temp.averia() returns trigger language plpgsql as $$ begin if new.user_id = pg_temp.u(2) then raise exception 'avería simulada'; end if; return new; end $$;
create trigger averia before insert on notifications for each row execute function pg_temp.averia();
insert into sla_avisos(workspace_id, objetivo, minutos, persona_id) values (pg_temp.u(10), 'restablecimiento', 30, pg_temp.u(2)), (pg_temp.u(10), 'restablecimiento', 30, pg_temp.u(1));
select pg_temp.igual('uno falla y el otro sale', '1', pg_temp.pasa(215));
drop trigger averia on notifications;
select pg_temp.igual('el que falló se reintenta', '1', pg_temp.pasa(216));
select pg_temp.igual('un técnico ajeno no ve los avisos de otra incidencia', '0', pg_temp.como(3, 'select 1 from sla_avisos_enviados'));
select pg_temp.igual('cada aviso queda pendiente de correo', (select count(*)::text from notifications where type = 'sla_aviso'), (select count(*)::text from correos_pendientes()));
update public.users set notification_preferences = notification_preferences || '{"taskAssignmentsEmail": false}' where id = pg_temp.u(3);
insert into notifications(user_id, workspace_id, type, title, body, metadata) values (pg_temp.u(3), pg_temp.u(10), 'sla_aviso', 'Sin correo', '', '{}');
select pg_temp.igual('quien lo desactiva no recibe correo', '0', (select count(*)::text from email_notification_queue where subject = 'Sin correo'));
select mark_digest_emails_delivered(array(select id from correos_pendientes())) \g /dev/null
select pg_temp.igual('lo enviado no se repite', '0', (select count(*)::text from correos_pendientes()));
select pg_temp.igual('nadie lee los correos pendientes', 'denegado', pg_temp.como(1, 'select * from correos_pendientes()'));
select pg_temp.igual('la tarea está programada', '1', (select count(*)::text from cron.job where jobname = 'sla_avisos' and active));
rollback;
\echo avisos: correcto
