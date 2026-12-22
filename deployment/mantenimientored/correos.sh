#!/usr/bin/env bash
# Envía por correo los avisos de plazo pendientes. Lo lanza systemd cada minuto; sin buzón configurado no hace nada.
set -euo pipefail
cd "${BASE:-/opt/mantenimientored}/supabase"
val() { sed -n "s/^$1=//p" .env; }
[ -n "$(val CORREO_AVISOS)" ] || exit 0
# La clave va por un descriptor: en la línea de órdenes la vería cualquier usuario del servidor.
curl -sS -m 50 --fail-with-body -X POST -K <(printf 'header = "Authorization: Bearer %s"\n' "$(val SERVICE_ROLE_KEY)") http://127.0.0.1:8000/functions/v1/email-digest-runner ||
  { echo; echo 'FALLO: hay avisos de plazo que no salen por correo'; exit 1; }
echo
