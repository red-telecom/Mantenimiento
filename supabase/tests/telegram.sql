-- MR-062: autorización, vínculo de un solo uso, permisos de la persona vinculada y lo restringido. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('dddddddd-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 1 administra; 2 es técnico; 3 no pertenece a la empresa.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'tg' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 3) n;
insert into public.users(id, email) select pg_temp.u(n), 'tg' || n || '@example.com' from generate_series(1, 3) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(10), 'A', pg_temp.u(1));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(10), pg_temp.u(n), r::workspace_member_role, t.id from (values (1, 'admin', 'Administrador'), (2, 'field_technician', 'Técnico')) v(n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(10) and t.name = p on conflict do nothing;
create function pg_temp.como(n int, orden text) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated; execute orden into r; reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado';
  when check_violation then reset role; return 'rechazado';
end $$;
create function pg_temp.pregunta(chat bigint, texto text) returns jsonb language plpgsql as $$
begin return telegram_consultar(chat, texto); exception when insufficient_privilege then return '{"no": "denegado"}'; end $$;
grant execute on all functions in schema pg_temp to authenticated;

delete from telegram_bot; insert into telegram_bot(usuario) values ('ensayo_bot');
select pg_temp.igual('sin autorización no hay código', 'rechazado', pg_temp.como(2, 'select telegram_codigo(pg_temp.u(10))'));
select pg_temp.igual('un técnico no lo autoriza', 'denegado', pg_temp.como(2, 'select telegram_autorizar(pg_temp.u(10), true)'));
select pg_temp.igual('quien administra sí', '', pg_temp.como(1, 'select telegram_autorizar(pg_temp.u(10), true)'));
select pg_temp.igual('y queda en la auditoría', '1', (select count(*)::text from settings_audit_events where target_type = 'telegram_ajustes' and workspace_id = pg_temp.u(10)));
select pg_temp.igual('alguien ajeno no obtiene código', 'denegado', pg_temp.como(3, 'select telegram_codigo(pg_temp.u(10))'));
select set_config('tg.c', pg_temp.como(2, 'select telegram_codigo(pg_temp.u(10))'), true) \gset x
select pg_temp.igual('el código no se guarda', 'false', (select (to_jsonb(v)::text like '%' || current_setting('tg.c') || '%')::text from telegram_vinculos v where user_id = pg_temp.u(2)));
select pg_temp.igual('una persona no vincula por su cuenta', 'denegado', pg_temp.como(2, $$select telegram_vincular(current_setting('tg.c'), 77)$$));
select pg_temp.igual('ni consulta como otra', 'denegado', pg_temp.como(1, $$select telegram_consultar(77, 'x')$$));
update telegram_vinculos set caduca = now() - interval '1 second';
select pg_temp.igual('caducado no vale', null, telegram_vincular(current_setting('tg.c'), 77));
update telegram_vinculos set caduca = now() + interval '1 minute';
select pg_temp.igual('vincula y dice a nombre de quién', 'tg2@example.com (A)', telegram_vincular(current_setting('tg.c'), 77));
select pg_temp.igual('una sola vez', null, telegram_vincular(current_setting('tg.c'), 78));
select pg_temp.igual('otro chat no pregunta', 'denegado', pg_temp.pregunta(78, 'hola')->>'no');

insert into conocimientos(id, workspace_id, clase, titulo, respuesta, global, autor_id) values
  (pg_temp.u(30), pg_temp.u(10), 'pregunta', 'Limpieza de conectores ópticos', 'Limpiar en seco e inspeccionar.', true, pg_temp.u(1)),
  (pg_temp.u(31), pg_temp.u(10), 'pregunta', 'Llaves de la cabecera secreta', 'Armario reservado.', true, pg_temp.u(1));
update conocimientos set restringido = true where id = pg_temp.u(31);
do $$ declare e text; begin foreach e in array array['revision', 'publicada'] loop
  perform pg_temp.como(1, format('select conocimiento_pasar(%L, %L)', pg_temp.u(n), e)) from unnest(array[30, 31]) n;
end loop; end $$;
select pg_temp.igual('hay fuentes publicadas', '2', (select count(*)::text from conocimientos where workspace_id = pg_temp.u(10) and estado = 'publicada'));
select pg_temp.igual('responde con la fuente publicada', 'Limpieza de conectores ópticos', pg_temp.pregunta(77, 'limpieza de conectores')#>>'{fuentes,0,titulo}');
select pg_temp.igual('queda a nombre de la persona y con su canal', 'true telegram', (select (autor_id = pg_temp.u(2)) || ' ' || canal from agente_consultas where workspace_id = pg_temp.u(10)));
select pg_temp.como(1, 'select telegram_codigo(pg_temp.u(10))') codigo \gset
select pg_temp.igual('vincula a quien administra', 'tg1@example.com (A)', telegram_vincular(:'codigo', 79));
select pg_temp.igual('lo restringido no sale ni para quien administra', '0 true', (select jsonb_array_length(r->'fuentes') || ' ' || (r->>'restringidas') from pg_temp.pregunta(79, 'llaves de la cabecera secreta') r));
select pg_temp.igual('cada mensaje se atiende una vez', 'true false false', telegram_recibido(5) || ' ' || telegram_recibido(5) || ' ' || telegram_recibido(4));
update telegram_bot set ultimo_en = now() - interval '7 days';
select pg_temp.igual('tras una semana admite una numeración nueva', '0 true false', telegram_desde() || ' ' || telegram_recibido(3) || ' ' || telegram_recibido(3));
delete from workspace_members where workspace_id = pg_temp.u(10) and user_id = pg_temp.u(2);
select pg_temp.igual('al salir de la empresa deja de responder', 'denegado', pg_temp.pregunta(77, 'limpieza')->>'no');
select pg_temp.como(1, 'select telegram_autorizar(pg_temp.u(10), false)');
select pg_temp.igual('al retirar la autorización, tampoco', 'denegado', pg_temp.pregunta(79, 'limpieza')->>'no');
\echo 'telegram: correcto'
rollback;
