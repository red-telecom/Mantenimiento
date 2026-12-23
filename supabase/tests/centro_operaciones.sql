-- MR-044: las cifras del centro de operaciones coinciden con los datos. Se deshace al terminar.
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

create function pg_temp.centro(n int, campo text[], zona uuid default null, tipo uuid default null) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  r := centro_operaciones(pg_temp.u(10), zona, tipo) #>> campo;
  reset role; return coalesce(r, '-');
exception when insufficient_privilege then reset role; return 'denegado';
end $$;
insert into zonas(id, workspace_id, nombre, nivel) values (pg_temp.u(19), pg_temp.u(10), 'Com', 'comunidad'), (pg_temp.u(23), pg_temp.u(10), 'Anillo', 'operativa');
insert into zonas(id, workspace_id, nombre, nivel, superior_id) values (pg_temp.u(20), pg_temp.u(10), 'Norte', 'provincia', pg_temp.u(19)), (pg_temp.u(22), pg_temp.u(10), 'Sur', 'provincia', pg_temp.u(19));
insert into zona_agrupaciones(workspace_id, operativa_id, zona_id) values (pg_temp.u(10), pg_temp.u(23), pg_temp.u(22));
insert into incidencias(id, workspace_id, titulo, zona_id, inicio_en) select pg_temp.u(n), pg_temp.u(10), 'I' || n, pg_temp.u(case when n < 84 then 20 else 22 end), now() - interval '2 days' from generate_series(80, 87) n;
-- Sin reglas de SLA nacen sin plazo; se les pone uno a mano para tener cada caso.
update incidencias set sla_estado = 'ok' where id in (select pg_temp.u(n) from generate_series(80, 86) n);
delete from incidencia_plazos where workspace_id = pg_temp.u(10);
insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, minutos, vence_en, cumplido_en) values
  (pg_temp.u(10), pg_temp.u(80), 'respuesta', 60, now() - interval '1 hour', null),                                 -- vencida y sin hacer
  (pg_temp.u(10), pg_temp.u(81), 'respuesta', 60, now() - interval '1 day', now() - interval '25 hours'),           -- a tiempo
  (pg_temp.u(10), pg_temp.u(81), 'restablecimiento', 60, now() + interval '30 minutes', null),                      -- queda media hora
  (pg_temp.u(10), pg_temp.u(82), 'respuesta', 60, now() - interval '1 day', now() - interval '1 hour'),             -- tarde
  (pg_temp.u(10), pg_temp.u(83), 'restablecimiento', 60, now() - interval '1 day', now() - interval '46 hours'),    -- restablecida en 2 h
  (pg_temp.u(10), pg_temp.u(84), 'respuesta', 60, now() + interval '3 hours', null),
  (pg_temp.u(10), pg_temp.u(85), 'respuesta', null, null, now());                                                   -- sin plazo: no puntúa
update incidencias set estado = 'anulada' where id = pg_temp.u(86);
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id) select pg_temp.u(90), pg_temp.u(10), 'N', 'N', 'nodo', id from tipos_infraestructura where workspace_id = pg_temp.u(10) limit 1;
insert into incidencia_activos(workspace_id, incidencia_id, activo_id) values (pg_temp.u(10), pg_temp.u(80), pg_temp.u(90)), (pg_temp.u(10), pg_temp.u(81), pg_temp.u(90));
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
insert into work_orders(id, workspace_id, project_id, title, status, zona_id, scheduled_start, scheduled_end, assigned_to) values
  (pg_temp.u(50), pg_temp.u(10), pg_temp.u(11), 'O1', 'issued', pg_temp.u(20), now() - interval '3 hours', now() - interval '1 hour', pg_temp.u(2)),
  (pg_temp.u(51), pg_temp.u(10), pg_temp.u(11), 'O2', 'draft', pg_temp.u(22), null, null, null);

select pg_temp.igual('vencidas', '1', pg_temp.centro(1, '{plazos,vencida}'));
select pg_temp.igual('vencen en una hora', '1', pg_temp.centro(1, '{plazos,una_hora}'));
select pg_temp.igual('lo que no tiene SLA se ve aparte', '1', pg_temp.centro(1, '{plazos,sin_plazo}'));
select pg_temp.igual('la primera de la lista es la vencida', 'I80', pg_temp.centro(1, '{atencion,0,titulo}'));
select pg_temp.igual('respuesta: tres medidos', '3', pg_temp.centro(1, '{cumplimiento,respuesta,medidos}'));
select pg_temp.igual('respuesta: uno a tiempo', '1', pg_temp.centro(1, '{cumplimiento,respuesta,a_tiempo}'));
select pg_temp.igual('mediana hasta restablecer', '120', pg_temp.centro(1, '{restablecer_minutos}'));
select pg_temp.igual('el activo que repite', '2', pg_temp.centro(1, '{repetidas,0,incidencias}'));
select pg_temp.igual('órdenes abiertas, sin asignar y retrasadas', '2 1 1 1', pg_temp.centro(1, '{ordenes,abiertas}') || ' ' || pg_temp.centro(1, '{ordenes,sin_asignar}') || ' ' || pg_temp.centro(1, '{ordenes,retrasadas}') || ' ' || pg_temp.centro(1, '{ordenes,sin_responder}'));
select pg_temp.igual('la zona filtra', '- 1', pg_temp.centro(1, '{plazos,vencida}', pg_temp.u(22)) || ' ' || pg_temp.centro(1, '{ordenes,abiertas}', pg_temp.u(22)));
select pg_temp.igual('una zona operativa incluye las que agrupa', '1', pg_temp.centro(1, '{plazos,cuatro_horas}', pg_temp.u(23)));
select pg_temp.igual('la comunidad incluye sus provincias', '1', pg_temp.centro(1, '{plazos,vencida}', pg_temp.u(19)));
select pg_temp.igual('el tipo filtra', '[]', pg_temp.centro(1, '{atencion}', null, (select id from tipos_infraestructura where workspace_id = pg_temp.u(10) limit 1)));
select pg_temp.igual('un técnico cuenta solo sus órdenes', '1', pg_temp.centro(2, '{ordenes,abiertas}'));
select pg_temp.igual('la contrata externa no entra', 'denegado', pg_temp.centro(4, '{plazos}'));

-- Evolución: 7 incidencias sin anular que empezaron hace dos días; la 83 se restableció ayer o hace dos días.
create function pg_temp.tendencia(n int, campo text[], dias int default 30, zona uuid default null) returns text language plpgsql as $$
declare r text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated;
  r := centro_tendencia(pg_temp.u(10), zona, null, dias) #>> campo;
  reset role; return coalesce(r, '-');
exception when insufficient_privilege then reset role; return 'denegado';
end $$;
create function pg_temp.suma(que text, dias int) returns text language sql as $$ select sum((x ->> que)::int)::text from jsonb_array_elements(pg_temp.tendencia(1, '{tramos}', dias)::jsonb) x $$;
select pg_temp.igual('un tramo por día', '30', jsonb_array_length(pg_temp.tendencia(1, '{tramos}')::jsonb)::text);
select pg_temp.igual('entradas y restablecidas del mes', '7 1', pg_temp.suma('entradas', 30) || ' ' || pg_temp.suma('restablecidas', 30));
select pg_temp.igual('por semanas y por meses suma lo mismo', '7 7', pg_temp.suma('entradas', 90) || ' ' || pg_temp.suma('entradas', 365));
select pg_temp.igual('quedan pendientes seis', '6 6', pg_temp.tendencia(1, '{tramos,-1,pendientes}') || ' ' || pg_temp.tendencia(1, '{periodos,ahora,pendientes}'));
select pg_temp.igual('antes no había ninguna', '0 0', pg_temp.tendencia(1, '{periodos,antes,pendientes}') || ' ' || pg_temp.tendencia(1, '{periodos,antes,medidos}'));
select pg_temp.igual('el cumplimiento coincide con el del centro', (select sum((v ->> 'a_tiempo')::int) || ' ' || sum((v ->> 'medidos')::int) from jsonb_each(pg_temp.centro(1, '{cumplimiento}')::jsonb) c(k, v)),
  pg_temp.tendencia(1, '{periodos,ahora,a_tiempo}') || ' ' || pg_temp.tendencia(1, '{periodos,ahora,medidos}'));
select pg_temp.igual('la evolución también filtra por zona', '3', pg_temp.tendencia(1, '{periodos,ahora,pendientes}', 30, pg_temp.u(22)));
select pg_temp.igual('la contrata externa no ve la evolución', 'denegado', pg_temp.tendencia(4, '{unidad}'));
\echo 'centro_operaciones: correcto'
rollback;
