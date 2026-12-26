-- MR-052 a MR-057: matriz de permisos del agente por rol, ninguna fuga entre empresas, baja de personas, citas trazables y recuperación.
-- Todo sintético y sin proveedor. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.igual(que text, esperado text, obtenido text) returns void language plpgsql as $$
begin
  if esperado is distinct from obtenido then raise exception 'FALLO %: esperado %, obtenido %', que, esperado, obtenido; end if;
  raise notice 'bien: %', que;
end $$;
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('a9a9a9a9-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.sesion(n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
-- Ejecuta como esa persona y devuelve el primer valor, «denegado» o «rechazado».
create function pg_temp.valor(n int, consulta text) returns text language plpgsql as $$
declare r text;
begin
  perform pg_temp.sesion(n);
  set local role authenticated; execute consulta into r; reset role; return r;
exception when insufficient_privilege then reset role; return 'denegado'; when check_violation or unique_violation or foreign_key_violation then reset role; return 'rechazado';
end $$;
-- Lo intenta y lo deshace: «sí» o «no».
create function pg_temp.puede(n int, orden text) returns boolean language plpgsql as $$
begin
  perform pg_temp.sesion(n);
  set local role authenticated; execute orden;
  raise exception using errcode = 'P0001', message = 'deshacer';
exception when raise_exception then return true; when insufficient_privilege or check_violation then return false;
end $$;

-- A: 1 administra, 2 ingeniería, 3 coordinación, 4 oficina, 5 almacén, 6 técnico, 7 contrata, 8 cliente, 9 auditoría. B: 10 administra. 11: técnico en A y administra B.
insert into auth.users(id, email, aud, role) select pg_temp.u(n), 'agente' || n || '@example.com', 'authenticated', 'authenticated' from generate_series(1, 11) n;
insert into public.users(id, email) select pg_temp.u(n), 'agente' || n || '@example.com' from generate_series(1, 11) n on conflict do nothing;
insert into workspaces(id, name, owner_id) values (pg_temp.u(100), 'Empresa A', pg_temp.u(1)), (pg_temp.u(200), 'Empresa B', pg_temp.u(10));
insert into workspace_members(workspace_id, user_id, role, role_template_id)
  select pg_temp.u(e), pg_temp.u(n), r::workspace_member_role, t.id from (values (100, 1, 'admin', 'Administrador'), (100, 2, 'project_manager', 'Ingeniería'), (100, 3, 'project_manager', 'Coordinación'),
    (100, 4, 'project_manager', 'Oficina'), (100, 5, 'project_manager', 'Almacén'), (100, 6, 'field_technician', 'Técnico'), (100, 7, 'vendor', 'Contrata'), (100, 8, 'client', 'Cliente'), (100, 9, 'project_manager', 'Auditor'),
    (100, 11, 'field_technician', 'Técnico'), (200, 10, 'admin', 'Administrador'), (200, 11, 'admin', 'Administrador')) v(e, n, r, p)
  join workspace_role_templates t on t.workspace_id = pg_temp.u(v.e) and t.name = v.p
  on conflict (workspace_id, user_id) do update set role = excluded.role, role_template_id = excluded.role_template_id;
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values (pg_temp.u(120), pg_temp.u(100), 'comunidad', null, 'Zona A'), (pg_temp.u(220), pg_temp.u(200), 'comunidad', null, 'Zona B');
insert into tipos_infraestructura(id, workspace_id, superior_id, nombre) values (pg_temp.u(130), pg_temp.u(100), null, 'Sintética superior'),
  (pg_temp.u(131), pg_temp.u(100), pg_temp.u(130), 'Sintética inferior'), (pg_temp.u(132), pg_temp.u(100), null, 'Sintética ajena'), (pg_temp.u(230), pg_temp.u(200), null, 'Sintética B');

create function pg_temp.publicar(id int, e int, autor int, titulo text, respuesta text, tipo int default null, desde date default null) returns void language sql as $$
  insert into conocimientos(id, workspace_id, clase, titulo, respuesta, global, tipo_id, vigente_desde, estado, autor_id)
    values (pg_temp.u(id), pg_temp.u(e), 'pregunta', titulo, respuesta, tipo is null, case when tipo is not null then pg_temp.u(tipo) end, desde, 'publicada', pg_temp.u(autor));
  insert into conocimiento_fragmentos(workspace_id, conocimiento_id, orden, texto, busca) values (pg_temp.u(e), pg_temp.u(id), 1, respuesta, vector_texto(titulo || ' ' || respuesta)) $$;
select pg_temp.publicar(140, 100, 2, 'Empalme turquesa', 'Procedimiento turquesa sintético de la empresa A.');
select pg_temp.publicar(240, 200, 10, 'Empalme bermellón', 'Procedimiento bermellón sintético de la empresa B.');
insert into conocimientos(id, workspace_id, clase, titulo, ruta, extraccion, global, estado, autor_id) values
  (pg_temp.u(241), pg_temp.u(200), 'documento', 'Manual bermellón', pg_temp.u(200) || '/' || pg_temp.u(290) || '.pdf', 'lista', true, 'publicada', pg_temp.u(10));
insert into conocimiento_fragmentos(workspace_id, conocimiento_id, orden, texto, busca) values (pg_temp.u(200), pg_temp.u(241), 1, 'Plano bermellón reservado.', vector_texto('plano bermellón'));
insert into storage.objects(bucket_id, name) values ('conocimiento', pg_temp.u(200) || '/' || pg_temp.u(290) || '.pdf');

-- Matriz de permisos ----------------------------------------------------------------------------------------------------------------------
-- En revisión, para que «publicar» tenga sobre qué probar.
insert into conocimientos(id, workspace_id, clase, titulo, respuesta, global, estado, autor_id) values (pg_temp.u(150), pg_temp.u(100), 'pregunta', 'En revisión', 'Texto', true, 'revision', pg_temp.u(2));
insert into agente_instrucciones(id, workspace_id, numero, estado, texto, autor_id) values (pg_temp.u(160), pg_temp.u(100), 1, 'revision', 'Instrucción sintética', pg_temp.u(2));
-- Consultar, escribir, publicar, leer instrucciones, escribirlas y publicarlas.
create function pg_temp.matriz(n int) returns text language sql as $$
  select concat(
    case when pg_temp.puede(n, format('select agente_consultar(%L, ''turquesa'')', pg_temp.u(100))) then 'C' else '-' end,
    case when pg_temp.puede(n, format('insert into conocimientos(workspace_id, clase, titulo) values (%L, ''pregunta'', ''x'')', pg_temp.u(100))) then 'E' else '-' end,
    case when pg_temp.puede(n, format('select conocimiento_pasar(%L, ''publicada'')', pg_temp.u(150))) then 'P' else '-' end,
    case when pg_temp.puede(n, format('select agente_preparar(%L, ''turquesa'')', pg_temp.u(100))) then 'L' else '-' end,
    case when pg_temp.puede(n, format('select agente_guardar(%L, %L, ''x'', null)', pg_temp.u(100), pg_temp.u(130))) then 'G' else '-' end,
    case when pg_temp.puede(n, format('select agente_pasar(%L, ''publicada'')', pg_temp.u(160))) then 'I' else '-' end) $$;
select pg_temp.igual('permisos de ' || rol, esperado, pg_temp.matriz(n)) from (values
  (1, 'Administrador', 'CEPLGI'), (2, 'Ingeniería', 'CEPLGI'), (3, 'Coordinación', 'C-----'), (4, 'Oficina', 'C-----'), (5, 'Almacén', 'C-----'),
  (6, 'Técnico', 'C-----'), (7, 'Contrata', '------'), (8, 'Cliente', '------'), (9, 'Auditoría', 'C--L--')) v(n, rol, esperado) order by n;

-- Entre empresas ---------------------------------------------------------------------------------------------------------------------------
-- B tiene una consulta, una instrucción y un caso propios.
create temp table deb(consulta uuid); grant all on deb to authenticated;
select pg_temp.valor(10, format('insert into deb select (agente_consultar(%L, ''bermellón'')->>''id'')::uuid returning 1', pg_temp.u(200)));
select pg_temp.igual('B encuentra lo suyo', 'true', (select (jsonb_array_length(q.fuentes) > 0)::text from agente_consultas q join deb on deb.consulta = q.id));
insert into agente_instrucciones(id, workspace_id, numero, estado, texto, autor_id) values (pg_temp.u(260), pg_temp.u(200), 1, 'publicada', 'Instrucción bermellón', pg_temp.u(10));
insert into agente_casos(workspace_id, pregunta) values (pg_temp.u(200), 'caso bermellón');

select pg_temp.igual('A no busca en B', '0', pg_temp.valor(1, format('select count(*)::text from conocimiento_buscar(%L, ''bermellón'')', pg_temp.u(200))));
select pg_temp.igual('A no consulta en B', 'denegado', pg_temp.valor(1, format('select agente_consultar(%L, ''bermellón'')::text', pg_temp.u(200))));
select pg_temp.igual('A no prepara en B', 'denegado', pg_temp.valor(1, format('select agente_preparar(%L, ''bermellón'')::text', pg_temp.u(200))));
select pg_temp.igual('lo de B no sale en A', '0', pg_temp.valor(1, format('select jsonb_array_length(agente_consultar(%L, ''bermellón'')->''fuentes'')::text', pg_temp.u(100))));
select pg_temp.igual('ni para quien también ve B', '0', pg_temp.valor(11, format('select jsonb_array_length(agente_consultar(%L, ''bermellón'')->''fuentes'')::text', pg_temp.u(100))));
select pg_temp.igual('ni señalando su documento', '0', pg_temp.valor(11, format('select jsonb_array_length(agente_consultar(%L, ''plano'', p_documento => %L)->''fuentes'')::text', pg_temp.u(100), pg_temp.u(241))));
select pg_temp.igual('ni filtrando por su zona o su infraestructura', '0', pg_temp.valor(1, format('select count(*)::text from conocimiento_buscar(%L, ''bermellón'', %L, %L)', pg_temp.u(100), pg_temp.u(220), pg_temp.u(230))));
select pg_temp.igual('A no lee filas de B en ' || t, '0', pg_temp.valor(1, format('select count(*)::text from %I where workspace_id = %L', t, pg_temp.u(200))))
  from unnest('{conocimientos,conocimiento_fragmentos,agente_instrucciones,agente_consultas,agente_casos,agente_pruebas}'::text[]) t;
select pg_temp.igual('ni su original', '0', pg_temp.valor(1, format('select count(*)::text from storage.objects where bucket_id = ''conocimiento'' and name like %L', pg_temp.u(200) || '/%')));
select pg_temp.igual('A no ' || que, 'denegado', pg_temp.valor(1, orden)) from (values
  ('versiona lo de B', format('select conocimiento_nueva_version(%L)::text', pg_temp.u(241))),
  ('retira lo de B', format('select conocimiento_pasar(%L, ''retirada'', ''x'')::text', pg_temp.u(241))),
  ('reindexa lo de B', format('select conocimiento_indexar(%L, ''x'', ''[]'', ''lista'')::text', pg_temp.u(241))),
  ('publica instrucciones de B', format('select agente_pasar(%L, ''publicada'')::text', pg_temp.u(260))),
  ('prueba instrucciones de B', format('select agente_probar(%L, %L)::text', pg_temp.u(100), pg_temp.u(260))),
  ('valora consultas de B', format('select agente_valorar(%L, true)::text', (select consulta from deb))),
  ('convierte consultas de B', format('select agente_a_pregunta(%L)::text', (select consulta from deb)))) v(que, orden);
select pg_temp.igual('probar con una instrucción de B no la incluye', 'false', pg_temp.valor(1, format('select (agente_preparar(%L, ''turquesa'', null, null, %L)::text like ''%%bermellón%%'')::text', pg_temp.u(100), pg_temp.u(260))));
select pg_temp.igual('no se archiva en A con la zona de B', 'rechazado', pg_temp.valor(1, format('insert into conocimientos(workspace_id, clase, titulo, zona_id) values (%L, ''pregunta'', ''x'', %L) returning 1', pg_temp.u(100), pg_temp.u(220))));
select pg_temp.igual('el contexto solo es de quien preguntó', 'true', (agente_contexto((select consulta from deb), pg_temp.u(1)) is null)::text);

-- Baja de una persona -----------------------------------------------------------------------------------------------------------------------
create temp table mia(consulta uuid); grant all on mia to authenticated;
select pg_temp.valor(6, format('insert into mia select (agente_consultar(%L, ''turquesa'')->>''id'')::uuid returning 1', pg_temp.u(100)));
select agente_responder((select consulta from mia), 'consulta', null, 'ensayo', 'Respuesta turquesa [1]', '{1}');
create function pg_temp.historial() returns text language sql as $$ select pg_temp.valor(6, 'select count(*)::text from agente_consultas where respuesta is not null') $$;
select pg_temp.igual('ve su historial', '1', pg_temp.historial());
update workspace_members set role_template_id = (select id from workspace_role_templates where workspace_id = pg_temp.u(100) and name = 'Contrata') where workspace_id = pg_temp.u(100) and user_id = pg_temp.u(6);
select pg_temp.igual('si pierde el permiso deja de verlo', '0', pg_temp.historial());
delete from workspace_members where workspace_id = pg_temp.u(100) and user_id = pg_temp.u(6);
select pg_temp.igual('y de baja tampoco', '0', pg_temp.historial());
select pg_temp.igual('ni consulta', 'denegado', pg_temp.valor(6, format('select agente_consultar(%L, ''turquesa'')::text', pg_temp.u(100))));
select pg_temp.igual('la traza se conserva', '1', (select count(*)::text from agente_consultas q join mia on mia.consulta = q.id));

-- Citas trazables ---------------------------------------------------------------------------------------------------------------------------
select pg_temp.publicar(141, 100, 2, 'Bandeja índigo', 'Ordenar la bandeja índigo.');
select pg_temp.publicar(142, 100, 2, 'Bandeja índigo bis', 'Etiquetar la bandeja índigo.');
create temp table dos(consulta uuid); grant all on dos to authenticated;
select pg_temp.valor(3, format('insert into dos select (agente_consultar(%L, ''bandeja índigo'')->>''id'')::uuid returning 1', pg_temp.u(100)));
create function pg_temp.citas() returns text language sql as $$
  select string_agg((f->>'titulo') || ' v' || (f->>'numero') || ' ' || (select texto from conocimiento_fragmentos where id = (f->>'fragmento')::uuid), ' | ' order by n)
  from agente_consultas q join dos on dos.consulta = q.id, jsonb_array_elements(q.fuentes) with ordinality x(f, n) $$;
create function pg_temp.enviado() returns text language sql as $$
  select coalesce(string_agg((f->>'n') || ':' || (f->>'titulo'), ',' order by (f->>'n')::int), '') from jsonb_array_elements(agente_contexto((select consulta from dos), pg_temp.u(3))->'fuentes') f $$;
select pg_temp.igual('cada cita lleva documento, versión y fragmento', 'Bandeja índigo v1 Ordenar la bandeja índigo. | Bandeja índigo bis v1 Etiquetar la bandeja índigo.', pg_temp.citas());
select pg_temp.igual('al modelo se envían numeradas igual', '1:Bandeja índigo,2:Bandeja índigo bis', pg_temp.enviado());
update conocimientos set estado = 'retirada' where id = pg_temp.u(141);
select pg_temp.igual('lo retirado no se envía y la numeración no se corre', '2:Bandeja índigo bis', pg_temp.enviado());
select pg_temp.igual('pero la cita sigue apuntando a lo que se leyó', 'Bandeja índigo v1 Ordenar la bandeja índigo. | Bandeja índigo bis v1 Etiquetar la bandeja índigo.', pg_temp.citas());

-- Recuperación ------------------------------------------------------------------------------------------------------------------------------
select pg_temp.publicar(143, 100, 2, 'Fusión magenta', 'Fusión magenta del tipo superior.', 130);
select pg_temp.publicar(144, 100, 2, 'Fusión magenta futura', 'Fusión magenta que todavía no rige.', 130, hoy() + 1);
create function pg_temp.halla(tipo int default null, limite int default 8) returns text language sql as $$
  select pg_temp.valor(3, format('select coalesce(string_agg(titulo, '','' order by titulo), ''nada'') from conocimiento_buscar(%L, ''fusión magenta'', null, %L, %s)', pg_temp.u(100), case when tipo is not null then pg_temp.u(tipo) end, limite)) $$;
select pg_temp.igual('lo del tipo superior vale para el inferior', 'Fusión magenta', pg_temp.halla(131));
select pg_temp.igual('no para otro', 'nada', pg_temp.halla(132));
select pg_temp.igual('lo que aún no rige no se cita', 'Fusión magenta', pg_temp.halla());
update conocimientos set vigente_desde = hoy() where id = pg_temp.u(144);
select pg_temp.igual('desde su fecha sí', 'Fusión magenta,Fusión magenta futura', pg_temp.halla());
select pg_temp.igual('un límite absurdo no vacía la respuesta', 'Fusión magenta', pg_temp.halla(null, 0));
select pg_temp.igual('una pregunta sin palabras no devuelve nada', '0', pg_temp.valor(3, format('select count(*)::text from conocimiento_buscar(%L, ''¿? de la'')', pg_temp.u(100))));
select pg_temp.igual('las comillas y operadores de búsqueda son texto', '0', pg_temp.valor(3, format('select count(*)::text from conocimiento_buscar(%L, %L)', pg_temp.u(100), $q$' | !zzz & <-> \ '); drop table conocimientos; --$q$)));

\echo 'agente_seguridad: correcto'
rollback;
