#!/usr/bin/env bash
# Nombra (o retira con --quitar) a quien presta el servicio de IA: solo quien está en esa lista ve costes y tarifa. Tiene que ser ya miembro del espacio.
# Uso: sudo ./operador-ia.sh persona@ejemplo.es [--quitar]
set -euo pipefail
cd "${BASE:-/opt/mantenimientored}/supabase"
[ $# -ge 1 ] || { sed -n 3p "$0"; exit 1; }
if [ "${2:-}" = --quitar ]; then orden="delete from ia_operadores o using users u where u.id = o.user_id and lower(u.email) = lower(:'correo') returning 'retirado'"
else orden="insert into ia_operadores select m.workspace_id, m.user_id from workspace_members m join users u on u.id = m.user_id where lower(u.email) = lower(:'correo') on conflict (workspace_id, user_id) do update set user_id = excluded.user_id returning 'nombrado'"; fi
r=$(docker compose exec -T db psql -X -Atq -v ON_ERROR_STOP=1 -v correo="$1" -U postgres -d postgres <<< "$orden")
[ -n "$r" ] && echo "$r. Ahora prestan el servicio $(docker compose exec -T db psql -X -Atq -U postgres -d postgres -c 'select count(distinct user_id) from ia_operadores') personas" || { echo 'No hay ninguna persona del espacio con ese correo' >&2; exit 1; }
