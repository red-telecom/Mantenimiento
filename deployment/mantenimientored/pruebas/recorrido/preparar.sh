#!/usr/bin/env bash
# Solo CI: publica la web compilada contra la API local y crea una cuenta y datos sintéticos.
# Uso: preparar.sh carpeta_web   Deja CORREO y CLAVE en el fichero $CUENTA.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Solo para CI" >&2; exit 1; }
web=$1; aqui=$(cd "$(dirname "$0")" && pwd)
sed -i 's|https://api\.mantenimientored\.es|https://api.localhost|g; s|https://mantenimientored\.es|https://app.localhost|g' "$web/main.dart.js"
tar -czf /tmp/web.tgz -C "$web" .
"$aqui/../../publicar-web.sh" recorrido /tmp/web.tgz
cd /opt/mantenimientored/supabase
echo 'IA_ORIGEN_ENSAYO=http://172.17.0.1:9911' >> .env
docker compose up -d --wait functions
val() { sed -n "s/^$1=//p" .env; }
SERVICIO=$(val SERVICE_ROLE_KEY); CLAVE=$(openssl rand -hex 16)
cuenta() { curl -fsS http://127.0.0.1:8000/auth/v1/admin/users -H "apikey: $SERVICIO" -H "authorization: Bearer $SERVICIO" -H 'content-type: application/json' \
  -d "{\"email\":\"$1\",\"password\":\"$CLAVE\",\"email_confirm\":true,\"user_metadata\":{\"display_name\":\"$2\"}}" | jq -r .id; }
admin=$(cuenta recorrido@example.com 'Persona de prueba'); tecnico=$(cuenta tecnico@example.com 'Técnico de prueba')
docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -v admin="$admin" -v tecnico="$tecnico" -U postgres -d postgres < "$aqui/datos.sql"
printf 'CORREO=recorrido@example.com\nCORREO_TECNICO=tecnico@example.com\nCLAVE=%s\nCLAVE_PUBLICA=%s\n' "$CLAVE" "$(val ANON_KEY)" > "$CUENTA"
