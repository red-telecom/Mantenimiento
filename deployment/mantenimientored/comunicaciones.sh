#!/usr/bin/env bash
# Mensajes de WhatsApp y Telegram, sin parar (servicio mr-comunicaciones). No abre ningún puerto.
# Los canales se conectan en la aplicación: Ajustes > Canales de comunicación.
set -euo pipefail
cd "${BASE:-/opt/mantenimientored}/supabase"
while r=$(curl -sS -m 390 --fail-with-body -X POST -H 'Content-Type: application/json' -d '{"accion":"ciclo"}' \
  -K <(printf 'header = "Authorization: Bearer %s"\n' "$(sed -n 's/^SERVICE_ROLE_KEY=//p' .env)") http://127.0.0.1:8000/functions/v1/comunicaciones); do
  # Con Telegram la propia llamada espera mensajes; sin él, basta con repasar las colas cada poco.
  [[ $r == *'"telegram":true'* ]] || sleep 15
done
echo "FALLO: ${r:-sin respuesta}" >&2; exit 1
