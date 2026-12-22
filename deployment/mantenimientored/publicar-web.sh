#!/usr/bin/env bash
# Publica una compilación web. Uso: publicar-web.sh VERSION paquete.tgz   |   publicar-web.sh --volver VERSION
set -euo pipefail
BASE=${BASE:-/opt/mantenimientored}
W=$BASE/supabase/mr/web
if [ "$1" = --volver ]; then
  v=$2
else
  v=$1
fi
[[ $v =~ ^[A-Za-z0-9._-]+$ && $v != actual && $v != .* ]] || { echo "Versión no válida" >&2; exit 1; }
if [ "$1" != --volver ]; then
  [ ! -e "$W/$v" ] || { echo "La versión $v ya existe" >&2; exit 1; }
  tmp=$W/.$v; rm -rf "$tmp"; mkdir "$tmp"; trap 'rm -rf "$tmp"' EXIT
  tar -xzf "$2" -C "$tmp" --no-same-owner
  clave=$(grep '^ANON_KEY=' "$BASE/supabase/.env" | cut -d= -f2-)
  grep -q __CLAVE_ANON__ "$tmp/main.dart.js"
  sed -i "s|__CLAVE_ANON__|$clave|g" "$tmp/main.dart.js"
  chmod -R a+rX "$tmp"; mv "$tmp" "$W/$v"
fi
[ -f "$W/$v/index.html" ]
echo "Anterior: $(readlink "$W/actual")"
ln -sfn "$v" "$W/.actual"; mv -T "$W/.actual" "$W/actual"
echo "Publicada: $v"
