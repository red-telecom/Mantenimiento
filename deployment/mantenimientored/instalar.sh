#!/usr/bin/env bash
# Instala o actualiza MantenimientoRed. Idempotente: nunca regenera secretos ni borra datos.
# Uso: sudo APP_DOMAIN=... API_DOMAIN=... ACCESO_PERMITIDO="10.0.0.0/8" ./instalar.sh
set -euo pipefail
umask 077

SUPABASE_REF=9a003b4ac08434d9b2cdce9d024ebf3785f653ca   # self-hosted/v0.8.7
BASE=${BASE:-/opt/mantenimientored}
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd "$AQUI/../.." && pwd)
SB=$BASE/supabase

mkdir -p "$BASE"
if [ ! -f "$SB/docker-compose.yml" ]; then
  tmp=$(mktemp -d "$BASE/descarga.XXXX")
  git init -q "$tmp"
  git -C "$tmp" remote add origin https://github.com/supabase/supabase.git
  git -C "$tmp" sparse-checkout set docker
  git -C "$tmp" fetch -q --depth 1 --filter=blob:none origin "$SUPABASE_REF"
  git -C "$tmp" checkout -q FETCH_HEAD
  mkdir -p "$SB"
  cp -a "$tmp/docker/." "$SB/"
  rm -rf "$tmp"
fi
cd "$SB"

poner() { # poner CLAVE valor
  if grep -q "^$1=" .env; then
    V=$2 awk -v k="$1" 'index($0, k "=") == 1 { print k "=" ENVIRON["V"]; next } { print }' .env > .env.tmp
    cat .env.tmp > .env; rm .env.tmp
  else
    printf '%s=%s\n' "$1" "$2" >> .env
  fi
}

# La marca final evita dar por buena una configuración a medias; si ya hay base de datos, no se tocan secretos.
if ! grep -qs '^MR_CONFIGURADO=1  sh utils/generate-keys.sh --update-env > /dev/null
  rm -f .env.old
  poner APP_DOMAIN "$APP_DOMAIN"
  poner API_DOMAIN "$API_DOMAIN"
  poner SITE_URL "https://$APP_DOMAIN"
  poner SUPABASE_PUBLIC_URL "https://$API_DOMAIN"
  poner API_EXTERNAL_URL "https://$API_DOMAIN/auth/v1"
  poner ADDITIONAL_REDIRECT_URLS "https://$APP_DOMAIN/**"
  poner DISABLE_SIGNUP true
  poner FUNCTIONS_VERIFY_JWT true
  poner OPENAI_API_KEY ""
  poner STUDIO_DEFAULT_ORGANIZATION Fibraport
  poner STUDIO_DEFAULT_PROJECT MantenimientoRed
  poner SMTP_SENDER_NAME MantenimientoRed
  poner MR_CONFIGURADO 1
fi
[ -z "${ACCESO_PERMITIDO:-}" ] || poner ACCESO_PERMITIDO "\"$ACCESO_PERMITIDO\""
grep -q '^ACCESO_PERMITIDO=' .env || poner ACCESO_PERMITIDO '"127.0.0.1/32"'
poner COMPOSE_FILE docker-compose.yml:docker-compose.mr.yml
chmod 600 .env

install -m 644 "$AQUI/docker-compose.mr.yml" docker-compose.mr.yml
mkdir -p mr/web
install -m 644 "$AQUI/Caddyfile" mr/Caddyfile
[ -f mr/web/index.html ] || echo 'MantenimientoRed: instalación en curso' > mr/web/index.html
chmod 755 "$BASE" "$SB" mr mr/web
chmod 644 mr/web/index.html

# Funciones Edge. Fuera las que exigen proveedores o permisos no autorizados (IA, MCP, Stripe, importación web).
EXCLUIDAS=" main ai-copilot ai-text-ops daily-ai-summary mcp-server stripe-invoice-webhook generate-invoice-payment-link catalog-web-import "
rm -rf volumes/functions/hello
for f in "$REPO"/supabase/functions/*/; do
  n=$(basename "$f")
  [[ $EXCLUIDAS == *" $n "* ]] && continue
  rm -rf "volumes/functions/$n"
  cp -r "$f" "volumes/functions/$n"
done
chmod -R a+rX volumes/functions volumes/api volumes/db/*.sql volumes/realtime

docker compose up -d --wait --wait-timeout 300 --remove-orphans
docker compose restart functions caddy > /dev/null
"$AQUI/migrar.sh"
 .env; then
  : "${APP_DOMAIN:?define APP_DOMAIN}" "${API_DOMAIN:?define API_DOMAIN}"
  [ ! -e volumes/db/data/PG_VERSION ] || { echo "Hay base de datos pero .env está incompleto: revisar a mano" >&2; exit 1; }
  cp .env.example .env
  sh utils/generate-keys.sh --update-env > /dev/null
  rm -f .env.old
  poner APP_DOMAIN "$APP_DOMAIN"
  poner API_DOMAIN "$API_DOMAIN"
  poner SITE_URL "https://$APP_DOMAIN"
  poner SUPABASE_PUBLIC_URL "https://$API_DOMAIN"
  poner API_EXTERNAL_URL "https://$API_DOMAIN/auth/v1"
  poner ADDITIONAL_REDIRECT_URLS "https://$APP_DOMAIN/**"
  poner DISABLE_SIGNUP true
  poner FUNCTIONS_VERIFY_JWT true
  poner OPENAI_API_KEY ""
  poner STUDIO_DEFAULT_ORGANIZATION Fibraport
  poner STUDIO_DEFAULT_PROJECT MantenimientoRed
  poner SMTP_SENDER_NAME MantenimientoRed
fi
[ -z "${ACCESO_PERMITIDO:-}" ] || poner ACCESO_PERMITIDO "\"$ACCESO_PERMITIDO\""
grep -q '^ACCESO_PERMITIDO=' .env || poner ACCESO_PERMITIDO '"127.0.0.1/32"'
poner COMPOSE_FILE docker-compose.yml:docker-compose.mr.yml
chmod 600 .env

install -m 644 "$AQUI/docker-compose.mr.yml" docker-compose.mr.yml
mkdir -p mr/web
install -m 644 "$AQUI/Caddyfile" mr/Caddyfile
[ -f mr/web/index.html ] || echo 'MantenimientoRed: instalación en curso' > mr/web/index.html
chmod 755 "$BASE" "$SB" mr mr/web
chmod 644 mr/web/index.html

# Funciones Edge. Fuera las que exigen proveedores o permisos no autorizados (IA, MCP, Stripe, importación web).
EXCLUIDAS=" main ai-copilot ai-text-ops daily-ai-summary mcp-server stripe-invoice-webhook generate-invoice-payment-link catalog-web-import "
rm -rf volumes/functions/hello
for f in "$REPO"/supabase/functions/*/; do
  n=$(basename "$f")
  [[ $EXCLUIDAS == *" $n "* ]] && continue
  rm -rf "volumes/functions/$n"
  cp -r "$f" "volumes/functions/$n"
done
chmod -R a+rX volumes/functions volumes/api volumes/db/*.sql volumes/realtime

docker compose up -d --wait --wait-timeout 300 --remove-orphans
docker compose restart functions caddy > /dev/null
"$AQUI/migrar.sh"
