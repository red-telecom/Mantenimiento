-- MR-046: con 15.000 órdenes, 10.000 activos y 5.000 incidencias inventadas, ninguna lista pasa de un segundo. Se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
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

set local statement_timeout = '60s';
set local session_replication_role = replica;
insert into cuadrillas(id, workspace_id, nombre) select pg_temp.u(1000 + n), pg_temp.u(10), 'C' || n from generate_series(1, 30) n;
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values (pg_temp.u(10), pg_temp.u(1001), pg_temp.u(2));
insert into zonas(id, workspace_id, nombre, nivel) select pg_temp.u(2000 + n), pg_temp.u(10), 'Z' || n, 'operativa' from generate_series(1, 60) n;
insert into activos_red(id, workspace_id, codigo, nombre, clase, tipo_id, zona_id, latitud, longitud) select pg_temp.u(100000 + n), pg_temp.u(10), 'A-' || n, 'Activo ' || n, 'nodo', (select id from tipos_infraestructura limit 1), pg_temp.u(2000 + n % 60 + 1), 40 + random(), -4 + random() from generate_series(1, 10000) n;
insert into tickets(id, workspace_id, origen, id_externo, asunto) select pg_temp.u(500000 + n), pg_temp.u(10), 'O', 'T' || n, 'A' from generate_series(1, 5000) n;
insert into incidencias(id, workspace_id, numero, titulo, zona_id, inicio_en, estado, sla_estado, created_at) select pg_temp.u(200000 + n), pg_temp.u(10), n, 'Inc ' || n, pg_temp.u(2000 + n % 60 + 1), now() - n * interval '1 hour', case when n <= 500 then 'abierta' else 'cerrada' end, 'ok', now() - n * interval '1 hour' from generate_series(1, 5000) n;
insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, minutos, vence_en, cumplido_en) select workspace_id, id, o, 60, inicio_en + interval '4 hours', case when estado = 'cerrada' then inicio_en + interval '3 hours' end from incidencias, unnest(array['respuesta', 'restablecimiento']) o where workspace_id = pg_temp.u(10);
insert into work_orders(id, workspace_id, project_id, number, title, status, cuadrilla_id, zona_id, incidencia_id, scheduled_start, scheduled_end, completed_at, created_at) select pg_temp.u(300000 + n), pg_temp.u(10), pg_temp.u(11), 'OT-' || n, 'Orden ' || n, case when n <= 1000 then 'issued' else 'completed' end, pg_temp.u(1000 + n % 30 + 1), pg_temp.u(2000 + n % 60 + 1), pg_temp.u(200000 + n % 5000 + 1), now() - (n - 500) * interval '20 min', now() - (n - 503) * interval '20 min', case when n > 1000 then now() - n * interval '20 min' end, now() - n * interval '20 min' from generate_series(1, 15000) n;
insert into orden_notas(id, workspace_id, work_order_id, texto, momento, autor_id) select gen_random_uuid(), workspace_id, id, 'Nota', now(), pg_temp.u(2) from work_orders where workspace_id = pg_temp.u(10);
insert into orden_asignaciones(workspace_id, work_order_id, cuadrilla_id, estado, asignada_en) select workspace_id, id, cuadrilla_id, 'aceptada', created_at from work_orders where workspace_id = pg_temp.u(10);
insert into fichas_tecnicas(id, workspace_id, nombre, campos) values (pg_temp.u(400000), pg_temp.u(10), 'F', '[{"clave":"a","texto":"A","clase":"texto","obligatorio":true}]');
insert into orden_fichas(workspace_id, work_order_id, ficha_id, nombre, obligatoria, campos, estado) select workspace_id, id, pg_temp.u(400000), 'F', true, '[{"clave":"a","texto":"A","clase":"texto","obligatorio":true}]', 'entregada' from work_orders where workspace_id = pg_temp.u(10);
set local session_replication_role = origin;
analyze work_orders; analyze incidencias; analyze incidencia_plazos; analyze activos_red; analyze orden_notas; analyze orden_asignaciones; analyze orden_fichas;
create function pg_temp.mide(n int, que text, orden text) returns void language plpgsql as $$
declare t timestamptz; filas bigint; ms int;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  set local role authenticated; set local statement_timeout = '8s';
  t := clock_timestamp();
  begin execute format('select count(s::text) from (%s) s', orden) into filas; exception when query_canceled then filas := -1; end;
  ms := extract(epoch from clock_timestamp() - t) * 1000; reset role;
  raise notice '% · % · % ms · % filas', case n when 1 then 'admin' else 'tecnico' end, que, ms, filas;
  if filas < 1 or ms > 1000 then raise exception 'FALLO %: % ms, % filas', que, ms, filas; end if;
end $$;
do $$ declare n int; e uuid := pg_temp.u(10); begin
  foreach n in array array[1, 2] loop
    perform pg_temp.mide(n, 'ordenes abiertas', format('select * from work_orders where workspace_id = %L and status in (''draft'',''issued'',''in_progress'',''on_hold'') order by created_at desc limit 1000', e));
    perform pg_temp.mide(n, 'ordenes terminadas', format('select * from work_orders where workspace_id = %L and status in (''completed'',''cancelled'') order by created_at desc limit 200', e));
    perform pg_temp.mide(n, 'incidencias abiertas con plazos', format('select i.*, (select jsonb_agg(p) from incidencia_plazos p where p.incidencia_id = i.id) from incidencias i where workspace_id = %L and estado not in (''cerrada'',''anulada'') order by created_at desc limit 1000', e));
    if n = 1 then perform pg_temp.mide(n, 'tickets', format('select * from tickets where workspace_id = %L', e)); end if;
    perform pg_temp.mide(n, 'campo', format('select w.*, (select jsonb_agg(p) from orden_notas p where p.work_order_id = w.id), (select jsonb_agg(p) from orden_fichas p where p.work_order_id = w.id), (select jsonb_agg(p) from orden_asignaciones p where p.work_order_id = w.id) from work_orders w where workspace_id = %L and status in (''issued'',''in_progress'',''on_hold'') and cuadrilla_id = %L order by scheduled_start limit 200', e, pg_temp.u(1001)));
    perform pg_temp.mide(n, 'red', format('select * from activos_red where workspace_id = %L order by codigo limit 1000', e));
    perform pg_temp.mide(n, 'red completa', format('select id, latitud, longitud from activos_red where workspace_id = %L', e));
    perform pg_temp.mide(n, 'semana de planificacion', format('select * from work_orders where workspace_id = %L and scheduled_start < now() + interval ''7 days'' and scheduled_end > now() - interval ''1 day''', e));
    if n = 1 then perform pg_temp.mide(n, 'centro de operaciones', format('select centro_operaciones(%L, null, null)', e)); end if;
  end loop; end $$;
\echo 'volumen: correcto'
rollback;
