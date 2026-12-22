-- MR-015 a MR-017. Reglas de zonas e infraestructura. Todo se deshace al terminar.
\set ON_ERROR_STOP 1
begin;
create function pg_temp.rechaza(que text, orden text) returns void language plpgsql as $$
begin
  begin execute orden; exception when integrity_constraint_violation or check_violation or foreign_key_violation or unique_violation or exclusion_violation then
    raise notice 'bien: %', que; return;
  end;
  raise exception 'FALLO: se admite %', que;
end $$;
insert into auth.users(id, email, aud, role) values ('eeeeeeee-0000-4000-8000-000000000001', 'zonas@example.com', 'authenticated', 'authenticated');
insert into public.users(id, email) values ('eeeeeeee-0000-4000-8000-000000000001', 'zonas@example.com') on conflict do nothing;
insert into workspaces(id, name, owner_id) values ('eeeeeeee-0000-4000-8000-0000000000a1', 'A', 'eeeeeeee-0000-4000-8000-000000000001'), ('eeeeeeee-0000-4000-8000-0000000000b1', 'B', 'eeeeeeee-0000-4000-8000-000000000001');
\set a '''eeeeeeee-0000-4000-8000-0000000000a1'''
insert into zonas(id, workspace_id, nivel, superior_id, nombre) values
  ('eeeeeeee-0000-4000-8000-000000000101', :a, 'comunidad', null, 'C'),
  ('eeeeeeee-0000-4000-8000-000000000102', :a, 'provincia', 'eeeeeeee-0000-4000-8000-000000000101', 'P'),
  ('eeeeeeee-0000-4000-8000-000000000103', :a, 'localidad', 'eeeeeeee-0000-4000-8000-000000000102', 'L'),
  ('eeeeeeee-0000-4000-8000-000000000104', :a, 'operativa', null, 'O');
select pg_temp.rechaza('una localidad sin provincia', $$insert into zonas(workspace_id, nivel, nombre) values ('eeeeeeee-0000-4000-8000-0000000000a1', 'localidad', 'X')$$);
select pg_temp.rechaza('una localidad que depende de una comunidad', $$insert into zonas(workspace_id, nivel, superior_id, nombre) values ('eeeeeeee-0000-4000-8000-0000000000a1', 'localidad', 'eeeeeeee-0000-4000-8000-000000000101', 'X')$$);
select pg_temp.rechaza('un nombre repetido', $$insert into zonas(workspace_id, nivel, nombre) values ('eeeeeeee-0000-4000-8000-0000000000a1', 'operativa', ' o ')$$);
select pg_temp.rechaza('una provincia de otro espacio', $$insert into zonas(workspace_id, nivel, superior_id, nombre) values ('eeeeeeee-0000-4000-8000-0000000000b1', 'provincia', 'eeeeeeee-0000-4000-8000-000000000101', 'X')$$);
select pg_temp.rechaza('borrar una zona con dependientes', $$delete from zonas where id = 'eeeeeeee-0000-4000-8000-000000000102'$$);
insert into zona_agrupaciones values (:a, 'eeeeeeee-0000-4000-8000-000000000104', 'eeeeeeee-0000-4000-8000-000000000103');
select pg_temp.rechaza('agrupar en una zona administrativa', $$insert into zona_agrupaciones values ('eeeeeeee-0000-4000-8000-0000000000a1', 'eeeeeeee-0000-4000-8000-000000000102', 'eeeeeeee-0000-4000-8000-000000000103')$$);
-- Backhaul y FTTH conviven en una zona, y un tipo está en varias.
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde) select :a, z.id, t.id, '2026-01-01' from zonas z, tipos_infraestructura t
  where z.workspace_id = :a and t.workspace_id = :a and z.nivel in ('localidad', 'operativa');
select pg_temp.rechaza('dos asignaciones iguales a la vez', $$insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde) select workspace_id, zona_id, tipo_id, '2026-05-01' from zona_infraestructuras limit 1$$);
select pg_temp.rechaza('borrar un tipo en uso', $$delete from tipos_infraestructura where workspace_id = 'eeeeeeee-0000-4000-8000-0000000000a1'$$);
-- Cerrar y volver a abrir conserva el histórico.
update zona_infraestructuras set vigente_hasta = '2026-03-31';
insert into zona_infraestructuras(workspace_id, zona_id, tipo_id, vigente_desde) select workspace_id, zona_id, tipo_id, '2026-04-01' from zona_infraestructuras;
insert into tipos_infraestructura(id, workspace_id, nombre, superior_id) select 'eeeeeeee-0000-4000-8000-000000000201', :a, 'Troncal', id from tipos_infraestructura where workspace_id = :a and nombre = 'Backhaul';
select pg_temp.rechaza('un subtipo de un subtipo', $$insert into tipos_infraestructura(workspace_id, nombre, superior_id) values ('eeeeeeee-0000-4000-8000-0000000000a1', 'X', 'eeeeeeee-0000-4000-8000-000000000201')$$);
insert into auth.users(id, email, aud, role) values ('eeeeeeee-0000-4000-8000-000000000301', 'deotra@example.com', 'authenticated', 'authenticated');
insert into public.users(id, email) values ('eeeeeeee-0000-4000-8000-000000000301', 'deotra@example.com') on conflict do nothing;
select pg_temp.rechaza('un responsable de otra empresa', $$update zona_infraestructuras set responsable_id = 'eeeeeeee-0000-4000-8000-000000000301'$$);
-- Auditoría con antes y después.
select set_config('request.jwt.claims', '{"sub":"eeeeeeee-0000-4000-8000-000000000001","role":"authenticated"}', true) \g /dev/null
update zonas set activa = false where nombre = 'O' and workspace_id = :a;
do $$ begin
  if (select count(*) from zona_infraestructuras where workspace_id = 'eeeeeeee-0000-4000-8000-0000000000a1') <> 8 then raise exception 'FALLO: no se conserva el histórico'; end if;
  if not exists (select 1 from settings_audit_events where target_type = 'zonas' and event_type = 'update' and before_data->>'activa' = 'true' and after_data->>'activa' = 'false') then raise exception 'FALLO: el cambio no queda registrado'; end if;
end $$;
-- Borrar un espacio entero sigue siendo posible.
delete from workspaces where id = :a;
rollback;
\echo 'Zonas e infraestructura: correcto'
