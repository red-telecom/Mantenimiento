#!/usr/bin/env bash
# Solo CI: diez sesiones trasladan a la vez 30 de los 100 metros que hay, y otras diez repiten el mismo envío. Deja datos inventados.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Solo para CI" >&2; exit 1; }
sql() { docker exec -i supabase-db psql -X -q -At -v ON_ERROR_STOP=1 -U postgres -d postgres; }
E=eeeeeeee-0000-4000-8000-0000000000
sql <<SQL
insert into auth.users(id, email, aud, role) values ('${E}01', 'simultaneo@example.com', 'authenticated', 'authenticated');
insert into users(id, email) values ('${E}01', 'simultaneo@example.com') on conflict do nothing;
insert into workspaces(id, name, owner_id) values ('${E}02', 'Simultáneo', '${E}01');
insert into workspace_members(workspace_id, user_id, role, role_template_id) select '${E}02', '${E}01', 'project_manager', id from workspace_role_templates where workspace_id = '${E}02' and name = 'Almacén'
  on conflict (workspace_id, user_id) do update set role = excluded.role, role_template_id = excluded.role_template_id;
insert into almacenes(id, workspace_id, nombre) values ('${E}03', '${E}02', 'A'), ('${E}04', '${E}02', 'B');
insert into inventory_items(id, workspace_id, name) values ('${E}05', '${E}02', 'Cable');
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, almacen_id, clave) values ('${E}02', '${E}05', 'receive', 100, '${E}03', gen_random_uuid());
SQL
traslado() { # clave, cantidad
  sql <<SQL 2>&1 | grep -oE 'No hay tanto|ERROR.*' | head -1 || true
begin; set local role authenticated; select set_config('request.jwt.claims', '{"sub":"${E}01","role":"authenticated"}', true);
select almacen_mover('${E}02', $1, 'traslado', '${E}05', '${E}03', $2, '${E}04'); select pg_sleep(0.2); commit;
SQL
}
rechazos=$(for _ in $(seq 10); do traslado 'gen_random_uuid()' 30 & done; wait)
[ "$(grep -c 'No hay tanto' <<<"$rechazos")" = 7 ] || { echo "Se esperaban 7 rechazos: $rechazos" >&2; exit 1; }
repetidos=$(for _ in $(seq 10); do traslado "'${E}09'" 1 & done; wait)
[ -z "$repetidos" ] || { echo "Repetir el envío falla: $repetidos" >&2; exit 1; }
saldo=$(sql <<<"select string_agg(cantidad::float::text, '/' order by almacen_id) from almacen_existencias where workspace_id = '${E}02'")
[ "$saldo" = 9/91 ] || { echo "Saldo incorrecto: $saldo" >&2; exit 1; }
echo "Movimientos simultáneos: correcto"
