#!/usr/bin/env bash
# Tareas de inteligencia artificial: cambio de moneda, costes pendientes, catálogos y vectores. Sin conexiones activas no llama a nadie.
set -euo pipefail
cd "${BASE:-/opt/mantenimientored}/supabase"
curl -sS -m 280 --fail-with-body -X POST -H 'Content-Type: application/json' -d '{"accion":"mantener"}' \
  -K <(printf 'header = "Authorization: Bearer %s"\n' "$(sed -n 's/^SERVICE_ROLE_KEY=//p' .env)") http://127.0.0.1:8000/functions/v1/ia || { echo; echo 'FALLO: tareas de IA'; exit 1; }
echo
