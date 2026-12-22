#!/usr/bin/env bash
# Descarga las bibliotecas JavaScript de la web en web/vendor/, con versión e integridad fijadas,
# para que la aplicación no ejecute código servido por terceros. Usar antes de `flutter build web`.
set -euo pipefail
cd "$(dirname "$0")/.."
destino=web/vendor
rm -rf "$destino"
mkdir -p "$destino"

traer() { # carpeta url sha512 rutas...
  local carpeta=$1 url=$2 sha=$3 tgz
  shift 3
  tgz=$(mktemp)
  curl -fsSL --retry 3 -o "$tgz" "$url"
  [ "$(openssl dgst -sha512 -binary "$tgz" | openssl base64 -A)" = "$sha" ] || { echo "Integridad incorrecta: $url" >&2; exit 1; }
  mkdir -p "$destino/$carpeta"
  tar -xzf "$tgz" -C "$destino/$carpeta" --strip-components=1 "${@/#/package/}"
  rm -f "$tgz"
}

# Las versiones son las que esperan printing y mobile_scanner (pubspec.lock).
traer pdfjs https://registry.npmjs.org/pdfjs-dist/-/pdfjs-dist-4.6.82.tgz \
  'BUOryeRFwvbLe0lOU6NhkJNuVQUp06WxlJVVCsxdmJ4y5cU3O3s3/0DunVdK1PMm7v2MUw52qKYaidhDH1Z9+w==' \
  LICENSE build/pdf.min.mjs build/pdf.worker.min.mjs cmaps
traer zxing https://registry.npmjs.org/@zxing/library/-/library-0.19.1.tgz \
  'rKwvl3Uuqs8yf364iU9l3HDDaIx8yPv+CH6DbtQaQr67VdKLG22G1ukEp9fOdDefE6tpLtRAdMnTrgtpiaKAZw==' \
  umd/index.min.js
