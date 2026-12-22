#!/usr/bin/env bash
# Solo CI: envía de verdad recuperación e invitación a un buzón local (Mailpit) y revisa marca, idioma y permisos.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Solo para CI" >&2; exit 1; }
cd /opt/mantenimientored/supabase
val() { sed -n "s/^$1=//p" .env; }
ANON=$(val ANON_KEY); SERVICIO=$(val SERVICE_ROLE_KEY); API=http://127.0.0.1:8000
red=$(docker inspect supabase-auth -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}}{{end}}')
# Sin AUTH: GoTrue se niega, con razón, a mandar credenciales por una conexión sin cifrar.
docker run -d --name buzon --network "$red" --network-alias supabase-mail -p 127.0.0.1:8025:8025 \
  -e MP_SMTP_BIND_ADDR=0.0.0.0:2500 axllent/mailpit:v1.21 > /dev/null
trap 'docker rm -f buzon > /dev/null; docker compose logs --tail 20 auth functions' EXIT
curl -sS --retry 30 --retry-all-errors --retry-delay 1 -o /dev/null http://127.0.0.1:8025/

cuenta() { curl -fsS "$API/auth/v1/admin/users" -H "apikey: $SERVICIO" -H "authorization: Bearer $SERVICIO" -H 'content-type: application/json' \
  -d "{\"email\":\"$1\",\"password\":\"$CLAVE\",\"email_confirm\":true}" | jq -r .id; }
sesion() { curl -fsS "$API/auth/v1/token?grant_type=password" -H "apikey: $ANON" -H 'content-type: application/json' -d "{\"email\":\"$1\",\"password\":\"$CLAVE\"}" | jq -r .access_token; }
invitar() { curl -sS -o /tmp/respuesta -w '%{http_code}' "$API/functions/v1/send-invitation-email" -H "apikey: $ANON" -H "authorization: Bearer $1" \
  -H 'content-type: application/json' -d '{"token":"invitacion-sintetica","email":"otro@example.com"}'; }
mensaje() { # espera el correo dirigido a $1 y deja asunto y HTML en /tmp/correo
  local id=
  for _ in $(seq 20); do
    id=$(curl -fsS 'http://127.0.0.1:8025/api/v1/messages' | jq -r --arg a "$1" '[.messages[] | select(.To[0].Address == $a)][0].ID // empty')
    [ -z "$id" ] || break; sleep 1
  done
  [ -n "$id" ] || { echo "FALLO: no llega el correo a $1"; cat /tmp/respuesta 2> /dev/null || true; exit 1; }
  curl -fsS "http://127.0.0.1:8025/api/v1/message/$id" | jq -r '.From.Name, .Subject, .HTML' > /tmp/correo
  if grep -iE 'field ?fleet|task ?fleet|supabase|click|password' /tmp/correo; then echo "FALLO: marca o idioma en el correo a $1"; exit 1; fi
  grep -q "$2" /tmp/correo || { echo "FALLO: falta «$2»"; cat /tmp/correo; exit 1; }
  echo "OK    correo a $1: $(sed -n 2p /tmp/correo)"
}

CLAVE=$(openssl rand -hex 16)
admin=$(cuenta correo-admin@example.com); cuenta correo-ajeno@example.com > /dev/null
docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U postgres -d postgres << SQL
insert into public.users(id, email) values ('$admin', 'correo-admin@example.com') on conflict (id) do nothing;
insert into workspaces(id, name, owner_id) values ('cccccccc-0000-4000-8000-000000000001', 'Espacio sintético', '$admin');
insert into workspace_members(workspace_id, user_id, role) values ('cccccccc-0000-4000-8000-000000000001', '$admin', 'admin') on conflict do nothing;
insert into workspace_invitations(workspace_id, email, role, token, expires_at) values ('cccccccc-0000-4000-8000-000000000001', 'correo-invitado@example.com', 'field_technician', 'invitacion-sintetica', now() + interval '1 day');
SQL

curl -fsS "$API/auth/v1/recover" -H "apikey: $ANON" -H 'content-type: application/json' -d '{"email":"correo-admin@example.com"}' > /dev/null
mensaje correo-admin@example.com 'Restablece tu contraseña'
curl -fsS "$API/auth/v1/invite" -H "apikey: $SERVICIO" -H "authorization: Bearer $SERVICIO" -H 'content-type: application/json' -d '{"email":"correo-alta@example.com"}' > /dev/null
mensaje correo-alta@example.com 'Invitación a MantenimientoRed'

[ "$(invitar "$(sesion correo-ajeno@example.com)")" = 403 ] || { echo 'FALLO: una cuenta ajena puede enviar invitaciones'; cat /tmp/respuesta; exit 1; }
echo 'OK    invitación denegada a una cuenta ajena'
codigo=$(invitar "$(sesion correo-admin@example.com)")
[ "$codigo" = 200 ] || { echo "FALLO: invitación, código $codigo"; cat /tmp/respuesta; exit 1; }
mensaje correo-invitado@example.com 'Espacio sintético'
trap - EXIT; docker rm -f buzon > /dev/null
