-- MR-036 y MR-045: partidas ejecutadas, propuesta del mapeo, rectificaciones e informe. Códigos inventados. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('cccccccc-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 es de oficina (costes: escribe); 3 coordina (costes: solo lee); 4 es técnico (sin costes).
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'concilia' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 4) n;
insert into public.users(id, email) select pg_temp.u(n), 'concilia' || n || '@example.com' from generate_series(1, 4) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'project_manager', 'Oficina'), (3, 'project_manager', 'Coordinación'), (4, 'field_technician', 'Técnico')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;
insert into projects(id, workspace_id, name) values (pg_temp.u(11), pg_temp.u(10), 'P');

-- Devuelve el valor (o las filas cambiadas), «denegado» o el motivo del rechazo.
create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  if orden ~* '^select' then execute orden into r; else execute orden; get diagnostics r = row_count; end if;
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation then reset role; return sqlerrm;
end $$;
grant execute on all functions in schema pg_temp to authenticated;

insert into partida_catalogos(id, workspace_id, nombre, lado) values (pg_temp.u(40), pg_temp.u(10), 'Contrata sintética', 'origen'), (pg_temp.u(41), pg_temp.u(10), 'Destino sintético', 'destino');
insert into partida_versiones(id, workspace_id, catalogo_id, numero, vigente_desde) values (pg_temp.u(42), pg_temp.u(10), pg_temp.u(40), 1, '2020-01-01'), (pg_temp.u(43), pg_temp.u(10), pg_temp.u(41), 1, '2020-01-01');
insert into partidas(workspace_id, version_id, codigo, descripcion, unidad) values (pg_temp.u(10), pg_temp.u(42), 'A', 'Uno', 'm'), (pg_temp.u(10), pg_temp.u(42), 'B', 'Dos', 'ud'), (pg_temp.u(10), pg_temp.u(43), 'X', 'Equis', 'km');
update partida_versiones set publicada_en = now() where id in (pg_temp.u(42), pg_temp.u(43));
insert into equivalencias(id, workspace_id, origen_id, destino_id, numero, vigente_desde) values (pg_temp.u(44), pg_temp.u(10), pg_temp.u(40), pg_temp.u(41), 1, '2020-01-01');
insert into equivalencia_reglas(workspace_id, equivalencia_id, orden, origen, destino) values (pg_temp.u(10), pg_temp.u(44), 1, '[{"codigo":"A","cantidad":1000}]', '[{"codigo":"X","cantidad":1}]');

insert into work_orders(id, workspace_id, project_id, number, title, status) select pg_temp.u(n), pg_temp.u(10), pg_temp.u(11), 'O-' || n, 'O', 'issued' from unnest(array[50, 51]) n;
update work_orders set status = 'in_progress' where id in (pg_temp.u(50), pg_temp.u(51));
update work_orders set status = 'completed' where id in (pg_temp.u(50), pg_temp.u(51));

create function pg_temp.guardar(n int, lineas text, vista int, motivo text default null, aplica boolean default true) returns text language sql as $$
  select pg_temp.como(n, format('select orden_partidas_guardar(%L, %L, %L, %s, %L, %L)::text', pg_temp.u(50), pg_temp.u(44), lineas, vista, motivo, aplica)) $$;
create function pg_temp.propuesta(n int) returns text language sql as $$
  select coalesce((select string_agg(x->>'codigo' || '=' || (x->>'cantidad'), ' ') from jsonb_array_elements(resultado->'lineas') x), '-') || ' | '
      || coalesce((select string_agg((x->>'codigo') || ':' || (x->>'motivo'), ' ' order by x->>'codigo') from jsonb_array_elements(resultado->'excepciones') x), '-')
  from orden_partidas where work_order_id = pg_temp.u(50) and numero = n $$;
\set lineas '[{"codigo":"A","cantidad":2500},{"codigo":"B","cantidad":3},{"codigo":"Q","unidad":"ud","cantidad":1}]'

select pg_temp.igual('en borrador no se usa', 'Equivalencia no disponible', pg_temp.guardar(2, :'lineas', 0));
update equivalencias set publicada_en = now() where id = pg_temp.u(44);
select pg_temp.igual('un técnico no anota', 'denegado', pg_temp.guardar(4, :'lineas', 0));
select pg_temp.igual('sin escribir en costes tampoco', 'denegado', pg_temp.guardar(3, :'lineas', 0));
select pg_temp.igual('la vista previa propone', 'X', (pg_temp.guardar(2, :'lineas', 0, null, false)::jsonb)->'resultado'->'lineas'->0->>'codigo');
select pg_temp.igual('y no guarda', '0', (select count(*)::text from orden_partidas));
create temp table visto as select actualizada_en as en from orden_revisiones where work_order_id = pg_temp.u(50);
select pg_temp.igual('se anota', '{"numero": 1}', pg_temp.guardar(2, :'lineas', 0));
select pg_temp.igual('lo que encaja y lo que no', 'X=2.5 | B:sin_regla Q:codigo_desconocido', pg_temp.propuesta(1));
select pg_temp.igual('repetir el envío no duplica', '{"numero": 1} 1', pg_temp.guardar(2, :'lineas', 0) || ' ' || (select count(*) from orden_partidas));
select pg_temp.igual('no se aprueba sin haber visto el cambio', 'La orden ha cambiado desde que la leíste. Actualiza y revísala de nuevo',
  pg_temp.como(1, format('select revision_aprobar(%L, %L)::text', pg_temp.u(50), (select en from visto))));
select pg_temp.igual('rectificar pide motivo', 'Indica el motivo', pg_temp.guardar(2, '[{"codigo":"A","cantidad":3000}]', 1));
select pg_temp.igual('una vista atrasada no pisa', 'Otra persona ha cambiado las partidas. Actualiza y repite el cambio', pg_temp.guardar(2, '[{"codigo":"A","cantidad":3000}]', 0, 'medición'));
select pg_temp.igual('se rectifica', '{"numero": 2}', pg_temp.guardar(2, '[{"codigo":"A","cantidad":3000}]', 1, 'medición'));
select pg_temp.igual('la anterior se conserva', 'X=2.5 | B:sin_regla Q:codigo_desconocido', pg_temp.propuesta(1));
select pg_temp.igual('no se edita', 'denegado', pg_temp.como(1, 'update orden_partidas set motivo = ''x'''));
select pg_temp.igual('no se borra', 'denegado', pg_temp.como(1, 'delete from orden_partidas'));
select pg_temp.igual('coordinación lo lee', '2', pg_temp.como(3, 'select count(*)::text from orden_partidas'));
select pg_temp.igual('un técnico no lo ve', '0', pg_temp.como(4, 'select count(*)::text from orden_partidas'));

select pg_temp.como(1, format('select revision_aprobar(%L, %L)::text', pg_temp.u(50), (select actualizada_en from orden_revisiones where work_order_id = pg_temp.u(50))));
select pg_temp.igual('lo aprobado no se cambia', 'La orden ya está aprobada. Reábrela primero', pg_temp.guardar(2, '[{"codigo":"A","cantidad":1}]', 2, 'x'));
select pg_temp.igual('el historial dice qué versión se aprobó, sin códigos', '2', (select datos->>'partidas' from orden_revision_historial where work_order_id = pg_temp.u(50) and accion = 'aprobada'));

create function pg_temp.informe(n int, consulta text) returns text language sql as $$
  select pg_temp.como(n, format('select (%s)::text from (select jsonb_array_elements(informe_partidas(%L, current_date - 1, current_date + 1)) f) x', consulta, pg_temp.u(10))) $$;
select pg_temp.igual('el informe compara con la versión anterior',
  'O-50 declarada A 3000 2500 500, O-50 declarada B - 3 -3, O-50 declarada Q - 1 -1, O-50 propuesta X 3 2.5 0.5, O-50 sin_correspondencia B - 3 -3, O-50 sin_correspondencia Q - 1 -1, O-51 sin_anotar - - - -',
  pg_temp.informe(3, $q$string_agg(concat_ws(' ', f->>'orden', f->>'seccion', coalesce(f->>'codigo', '-'), coalesce(f->>'cantidad', '-'), coalesce(f->>'anterior', '-'), coalesce(f->>'diferencia', '-')), ', ' order by f->>'orden', f->>'seccion', f->>'codigo')$q$));
select pg_temp.igual('un técnico no saca el informe', 'denegado', pg_temp.informe(4, 'count(*)'));
-- Reabierta y con otro día de terminación, la propuesta guardada ya no vale: se rectifica con las mismas líneas.
select pg_temp.como(1, format('select revision_reabrir(%L, ''fecha mal'')::text', pg_temp.u(50)));
update work_orders set completed_at = now() - interval '2 days' where id = pg_temp.u(50);
create function pg_temp.aprobar() returns text language sql as $$
  select pg_temp.como(1, format('select revision_aprobar(%L, %L)::text', pg_temp.u(50), (select actualizada_en from orden_revisiones where work_order_id = pg_temp.u(50)))) $$;
select pg_temp.igual('no se aprueba la propuesta antigua', 'La propuesta de partidas ha cambiado con la orden. Rectifica las partidas antes de aprobar', pg_temp.aprobar());
select pg_temp.igual('las mismas líneas crean versión', '{"numero": 3}', pg_temp.guardar(2, '[{"codigo":"A","cantidad":3000}]', 2, 'fecha'));
select pg_temp.aprobar();
select pg_temp.igual('y entonces se aprueba', 'aprobada', (select estado from orden_revisiones where work_order_id = pg_temp.u(50)));
\echo 'conciliacion: correcto'
rollback;
