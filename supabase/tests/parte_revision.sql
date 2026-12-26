-- MR-029 y MR-034: parte versionado, cola de revisión, devolución, corrección, aprobación e historial. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('ffffffff-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 es el técnico asignado; 3 otro técnico; 4 gestiona las órdenes sin ser administrador.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'parte' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 4) n;
insert into public.users(id, email) select pg_temp.u(n), 'parte' || n || '@example.com' from generate_series(1, 4) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'field_technician', 'Técnico'), (3, 'field_technician', 'Técnico'), (4, 'project_manager', 'Administrador')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;
insert into projects(id, workspace_id, name) values (pg_temp.u(11), pg_temp.u(10), 'P');

create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  if orden ~* '^select count' then execute orden into r; else execute orden; get diagnostics r = row_count; end if;
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation then reset role; return sqlerrm;
end $$;
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.parte(n int, clave int, valor text, visto timestamptz default null) returns text language sql as $$
  select pg_temp.como(n, format('select campo_aplicar(%L, %L, ''ficha'', %L, now())', pg_temp.u(clave), pg_temp.u(50),
    jsonb_build_object('ficha', (select id from orden_fichas where work_order_id = pg_temp.u(50)), 'respuestas', jsonb_build_object('h', valor), 'entregar', true,
      'visto', coalesce(visto, (select guardada_en from orden_fichas where work_order_id = pg_temp.u(50)))))) $$;
create function pg_temp.revision() returns text language sql as $$ select estado from orden_revisiones where work_order_id = pg_temp.u(50) $$;
create function pg_temp.marca() returns timestamptz language sql as $$ select actualizada_en from orden_revisiones where work_order_id = pg_temp.u(50) $$;
create function pg_temp.ficha() returns uuid language sql as $$ select id from orden_fichas where work_order_id = pg_temp.u(50) $$;

select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
insert into fichas_tecnicas(id, workspace_id, nombre, uso, campos) values (pg_temp.u(30), pg_temp.u(10), 'Parte sintético', 'parte', '[{"clave":"h","texto":"Trabajo hecho","clase":"texto","obligatorio":true}]');
insert into work_orders(id, workspace_id, project_id, number, title, status, assigned_to) values (pg_temp.u(50), pg_temp.u(10), pg_temp.u(11), 'O-1', 'O1', 'issued', pg_temp.u(2));
update fichas_tecnicas set campos = '[{"clave":"h","texto":"Trabajo realizado","clase":"texto","obligatorio":true}]' where id = pg_temp.u(30);
select pg_temp.igual('cambiar la plantilla crea otra versión', '2 2', (select version || ' ' || (select count(*) from ficha_versiones where ficha_id = pg_temp.u(30)) from fichas_tecnicas where id = pg_temp.u(30)));
select pg_temp.igual('la orden conserva la suya', 'parte 1 Trabajo hecho', (select uso || ' ' || version || ' ' || (campos->0->>'texto') from orden_fichas where work_order_id = pg_temp.u(50)));
update fichas_tecnicas set activa = false where id = pg_temp.u(30);
select pg_temp.igual('desactivar no es otra versión', '2', (select version::text from fichas_tecnicas where id = pg_temp.u(30)));

select pg_temp.igual('el técnico entrega', '1', pg_temp.parte(2, 100, 'Empalme'));
update work_orders set status = 'in_progress' where id = pg_temp.u(50);
update work_orders set status = 'completed' where id = pg_temp.u(50);
select pg_temp.igual('al terminar entra en la cola', 'pendiente', pg_temp.revision());
select pg_temp.igual('el técnico no aprueba', 'denegado', pg_temp.como(2, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
select pg_temp.igual('ni devuelve', 'denegado', pg_temp.como(2, format('select revision_devolver(%L, array[%L]::uuid[], ''x'')', pg_temp.u(50), pg_temp.ficha())));
select pg_temp.igual('ni corrige', 'denegado', pg_temp.como(2, format('select revision_corregir(%L, ''{"h":"x"}'', ''x'')', pg_temp.ficha())));
select pg_temp.igual('ni toca el estado', 'denegado', pg_temp.como(1, 'update orden_revisiones set estado = ''aprobada'''));
select pg_temp.igual('el historial no se borra', 'denegado', pg_temp.como(1, 'delete from orden_revision_historial'));
select pg_temp.igual('devolver pide motivo', 'Indica el motivo', pg_temp.como(1, format('select revision_devolver(%L, array[%L]::uuid[], '' '')', pg_temp.u(50), pg_temp.ficha())));
select pg_temp.igual('se devuelve la orden terminada', '1', pg_temp.como(1, format('select revision_devolver(%L, array[%L]::uuid[], ''Falta detalle'')', pg_temp.u(50), pg_temp.ficha())));
select pg_temp.igual('queda devuelta', 'devuelta', pg_temp.revision());
select pg_temp.igual('no se aprueba lo devuelto', 'Solo se aprueba una orden pendiente de revisión', pg_temp.como(1, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
select pg_temp.igual('otro técnico no corrige', 'denegado', pg_temp.parte(3, 101, 'ajeno'));
select pg_temp.igual('el asignado corrige con la orden terminada', '1', pg_temp.parte(2, 102, 'Empalme en la caja 3'));
select pg_temp.igual('vuelve a la cola', 'pendiente', pg_temp.revision());
select pg_temp.igual('reentregada ya no se cambia', 'La orden ya no admite cambios en sus fichas', pg_temp.parte(2, 103, 'otra'));
select pg_temp.igual('una corrección atrasada no pisa', 'La ficha «Parte sintético» ha cambiado mientras tanto', pg_temp.como(1, format('select revision_corregir(%L, ''{"h":"z"}'', ''ortografía'', now() - interval ''1 day'')', pg_temp.ficha())));
create temp table visto as select pg_temp.marca() as en;
select pg_temp.igual('la oficina corrige', '1', pg_temp.como(1, format('select revision_corregir(%L, ''{"h":"Empalme en caja 3"}'', ''ortografía'', %L)', pg_temp.ficha(), (select guardada_en from orden_fichas where work_order_id = pg_temp.u(50)))));
select pg_temp.igual('se conservan las versiones', 'Empalme|Empalme en la caja 3|Empalme en caja 3',
  (select string_agg(respuestas->>'h', '|' order by id) from orden_ficha_historial where orden_ficha_id = pg_temp.ficha() and accion in ('entregada', 'corregida') and (accion = 'corregida' or autor_id = pg_temp.u(2))));
select pg_temp.igual('la orden sigue terminada', 'completed', (select status from work_orders where id = pg_temp.u(50)));
select pg_temp.igual('no se aprueba lo que ha cambiado desde que se leyó', 'La orden ha cambiado desde que la leíste. Actualiza y revísala de nuevo', pg_temp.como(1, format('select revision_aprobar(%L, %L)', pg_temp.u(50), (select en from visto))));
update visto set en = pg_temp.marca();
insert into orden_notas(id, workspace_id, work_order_id, texto, momento, autor_id) values (pg_temp.u(60), pg_temp.u(10), pg_temp.u(50), 'Nota que llega tarde', now(), pg_temp.u(2));
select pg_temp.igual('ni si ha llegado una nota', 'La orden ha cambiado desde que la leíste. Actualiza y revísala de nuevo', pg_temp.como(1, format('select revision_aprobar(%L, %L)', pg_temp.u(50), (select en from visto))));
-- Cambiar el asignado de una orden terminada no se permite: aquí se fuerza solo para probar la regla.
alter table work_orders disable trigger asignacion_valida;
update work_orders set assigned_to = pg_temp.u(4) where id = pg_temp.u(50);
select pg_temp.igual('quien ejecuta no aprueba', 'Has participado en este trabajo: tiene que aprobarlo otra persona', pg_temp.como(4, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
update work_orders set assigned_to = pg_temp.u(1) where id = pg_temp.u(50);
select pg_temp.igual('un administrador aprueba aunque sea quien ejecuta', '1', pg_temp.como(1, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
select pg_temp.igual('aprobada no se devuelve', 'La orden ya está aprobada. Reábrela primero', pg_temp.como(1, format('select revision_devolver(%L, array[%L]::uuid[], ''x'')', pg_temp.u(50), pg_temp.ficha())));
select pg_temp.igual('ni la devuelve la ficha suelta', 'Solo se devuelve una ficha entregada de una orden abierta', pg_temp.como(1, format('select ficha_devolver(%L, ''x'')', pg_temp.ficha())));
update work_orders set assigned_to = pg_temp.u(2) where id = pg_temp.u(50);
alter table work_orders enable trigger asignacion_valida;
select pg_temp.igual('se reabre con motivo', '1', pg_temp.como(1, format('select revision_reabrir(%L, ''Reclamación'')', pg_temp.u(50))));
select pg_temp.igual('historial completo', 'recibida,devuelta,entregada,corregida,aprobada,reabierta', (select string_agg(accion, ',' order by id) from orden_revision_historial where work_order_id = pg_temp.u(50)));
select pg_temp.igual('se vuelve a aprobar', '1', pg_temp.como(1, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
select pg_temp.igual('hoy una orden terminada no se reabre', 'Invalid work order status transition: completed -> in_progress', pg_temp.como(1, format('update work_orders set status = ''in_progress'' where id = %L', pg_temp.u(50))));
-- Si algún día se permite, la aprobación no puede sobrevivir: se comprueba sin la regla de estados (se deshace al terminar).
alter table work_orders disable trigger work_orders_status_transition;
update work_orders set status = 'in_progress' where id = pg_temp.u(50);
select pg_temp.igual('reabrir la orden quita la aprobación', 'pendiente', pg_temp.revision());
select pg_temp.igual('sin terminar no se aprueba', 'La orden no está terminada', pg_temp.como(1, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(4), 'role', 'authenticated')::text, true) \g /dev/null
update work_orders set status = 'completed' where id = pg_temp.u(50);
select pg_temp.igual('terminada otra vez, pendiente', 'pendiente', pg_temp.revision());
alter table work_orders enable trigger work_orders_status_transition;
select pg_temp.igual('quien la dio por terminada no la aprueba', 'Has participado en este trabajo: tiene que aprobarlo otra persona', pg_temp.como(4, format('select revision_aprobar(%L, %L)', pg_temp.u(50), pg_temp.marca())));
select pg_temp.igual('y el historial sigue', 'recibida,devuelta,entregada,corregida,aprobada,reabierta,aprobada,reabierta,recibida', (select string_agg(accion, ',' order by id) from orden_revision_historial where work_order_id = pg_temp.u(50)));
do $$ begin
  delete from work_orders where id = pg_temp.u(50);
  raise exception 'FALLO se ha borrado una orden con historial de revisión';
exception when foreign_key_violation then raise notice 'bien: una orden con historial de revisión no se borra';
end $$;
select pg_temp.igual('el técnico ve la revisión de su orden', '1', pg_temp.como(2, 'select count(*) from orden_revisiones'));
select pg_temp.igual('otro técnico no', '0', pg_temp.como(3, 'select count(*) from orden_revisiones'));
delete from workspaces where id = pg_temp.u(10);
select pg_temp.igual('borrar la empresa sigue limpiando', '0', (select count(*)::text from orden_revision_historial where workspace_id = pg_temp.u(10)));
\echo 'parte y revisión: correcto'
rollback;
