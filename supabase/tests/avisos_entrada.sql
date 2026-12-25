-- MR-024: alta de avisos, deduplicación, original intacto y cuarentena. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('eeeeeeee-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 es técnico.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'aviso' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 2) n;
insert into public.users(id, email) select pg_temp.u(n), 'aviso' || n || '@example.com' from generate_series(1, 2) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'field_technician', 'Técnico')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;

create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  if orden ~* '^select' then execute orden into r; else execute orden; get diagnostics r = row_count; end if;
  reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation then reset role; return 'rechazado';
end $$;
grant execute on all functions in schema pg_temp to authenticated;
create function pg_temp.aviso(n int, externo text, contenido text, cabeceras text default '{}') returns text language sql as $$
  select pg_temp.como(n, format('select resultado from aviso_registrar(%L, ''operador.example'', %L, ''Corte'', %L, ''correo'', %L)', pg_temp.u(10), externo, contenido, cabeceras)) $$;

select pg_temp.igual('aviso nuevo', 'nuevo', pg_temp.aviso(1, 'ID-1', 'Texto original', '{"message_id":"<1@example.com>"}'));
select pg_temp.igual('el mismo correo no se duplica aunque cambie el texto', 'repetido', pg_temp.aviso(1, 'ID-1', 'Texto corregido a mano', '{"message_id":"<1@example.com>"}'));
select pg_temp.igual('mismo identificador y otro contenido es otra versión', 'reenvio', pg_temp.aviso(1, 'ID-1', 'Texto ampliado', '{"message_id":"<2@example.com>"}'));
select pg_temp.igual('sin identificador, la copia exacta se reconoce', 'nuevo repetido', pg_temp.aviso(1, null, 'Sin id') || ' ' || pg_temp.aviso(1, null, 'Sin id'));
select pg_temp.igual('el original no cambia', 'Texto original', (select contenido from ticket_versiones where workspace_id = pg_temp.u(10) and cabeceras->>'message_id' = '<1@example.com>'));
select pg_temp.igual('queda el canal', 'correo', (select canal from ticket_versiones where workspace_id = pg_temp.u(10) and cabeceras->>'message_id' = '<1@example.com>'));
select pg_temp.igual('un aviso sin asunto', 'rechazado', pg_temp.como(1, format('select resultado from aviso_registrar(%L, ''x'', null, '' '', ''c'')', pg_temp.u(10))));
select pg_temp.igual('el técnico no registra', 'denegado', pg_temp.aviso(2, 'ID-9', 'x'));
select pg_temp.igual('el técnico no reescribe un original', 'denegado', pg_temp.como(2, 'update ticket_versiones set contenido = ''otro'''));

select pg_temp.igual('se aparta lo que no se entiende', '1', pg_temp.como(1, format('insert into aviso_cuarentena(id, workspace_id, nombre, motivo) values (%L, %L, ''x.eml'', ''Sin cabeceras'')', pg_temp.u(20), pg_temp.u(10))));
select pg_temp.igual('se guarda su fichero', '1', pg_temp.como(1, format('insert into storage.objects(bucket_id, name) values (''cuarentena'', %L)', pg_temp.u(10) || '/' || pg_temp.u(20))));
select pg_temp.igual('el técnico no ve la cuarentena', '0 0', pg_temp.como(2, 'select count(*) from aviso_cuarentena') || ' ' || pg_temp.como(2, 'select count(*) from storage.objects where bucket_id = ''cuarentena'''));
select pg_temp.igual('ni añade', 'denegado', pg_temp.como(2, format('insert into aviso_cuarentena(id, workspace_id, nombre, motivo) values (%L, %L, ''y'', ''z'')', pg_temp.u(21), pg_temp.u(10))));
select pg_temp.igual('nadie borra', 'denegado', pg_temp.como(1, 'delete from aviso_cuarentena'));
select pg_temp.igual('un reintento fallido se cuenta', '1', pg_temp.como(1, 'update aviso_cuarentena set intentos = intentos + 1, motivo = ''Otra vez'''));
select pg_temp.igual('descartar pide motivo', 'rechazado', pg_temp.como(1, 'update aviso_cuarentena set estado = ''descartada'''));
select pg_temp.igual('se descarta con motivo', '1', pg_temp.como(1, 'update aviso_cuarentena set estado = ''descartada'', nota = ''No es un aviso'''));
select pg_temp.igual('y ya no se toca', 'rechazado', pg_temp.como(1, 'update aviso_cuarentena set estado = ''pendiente'''));
\echo 'avisos de entrada: correcto'
rollback;
