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
if ! grep -qs '^MR_CONFIGURADO=1$' .env; then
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
  poner MR_CONFIGURADO 1
fi
[ -z "${ACCESO_PERMITIDO:-}" ] || poner ACCESO_PERMITIDO "\"$ACCESO_PERMITIDO\""
[ -z "${WEB_BIND:-}" ] || poner WEB_BIND "$WEB_BIND"   # p. ej. "127.0.0.1:" en CI
grep -q '^ACCESO_PERMITIDO=' .env || poner ACCESO_PERMITIDO '"127.0.0.1/32"'
grep -q '^IA_CLAVE=' .env || poner IA_CLAVE "$(openssl rand -hex 32)"
grep -q '^WAHA_API_KEY=' .env || poner WAHA_API_KEY "$(openssl rand -hex 32)"
grep -q '^WAHA_HMAC=' .env || poner WAHA_HMAC "$(openssl rand -hex 32)"
poner WAHA_API_KEY_HASH "sha512:$(sed -n 's/^WAHA_API_KEY=//p' .env | tr -d '\n' | sha512sum | cut -d' ' -f1)"
mkdir -p volumes/waha
poner COMPOSE_FILE docker-compose.yml:docker-compose.mr.yml
chmod 600 .env

install -m 644 "$AQUI/docker-compose.mr.yml" docker-compose.mr.yml
mkdir -p mr/web
install -m 644 "$AQUI/Caddyfile" mr/Caddyfile
if [ ! -e mr/web/actual ]; then
  mkdir -p mr/web/inicial
  echo 'MantenimientoRed: instalación en curso' > mr/web/inicial/index.html
  ln -s inicial mr/web/actual
fi
rm -rf mr/correo
cp -r "$REPO/supabase/templates" mr/correo
chmod 755 "$BASE" "$SB" mr
chmod -R a+rX mr/web mr/correo

# Funciones Edge: las del repositorio y ninguna más. «main» es el encaminador de la imagen de Supabase.
for f in volumes/functions/*/; do [ "$(basename "$f")" = main ] || rm -rf "$f"; done
for f in "$REPO"/supabase/functions/*/; do
  [ "$(basename "$f")" = main ] || cp -r "$f" volumes/functions/
done
chmod -R a+rX volumes/functions volumes/api volumes/db/*.sql volumes/realtime

docker compose up -d --wait --wait-timeout 300 --remove-orphans
docker compose restart functions caddy auth > /dev/null
docker compose up -d --wait --wait-timeout 120
"$AQUI/migrar.sh"
