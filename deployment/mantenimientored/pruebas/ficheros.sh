#!/usr/bin/env bash
# Solo CI: una foto no se abre con su dirección estable ni sin sesión, y el enlace firmado caduca.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Solo para CI" >&2; exit 1; }
api=http://127.0.0.1:8000/storage/v1/object
ruta=project-images/aaaaaaaa-0000-4000-8000-0000000000ff/foto.png
val() { sed -n "s/^$1=//p" /opt/mantenimientored/supabase/.env; }
servicio=$(val SERVICE_ROLE_KEY); anon=$(val ANON_KEY)
codigo() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
con() { printf -- '-H\napikey: %s\n-H\nauthorization: Bearer %s\n' "$1" "$1"; }
mapfile -t S < <(con "$servicio"); mapfile -t A < <(con "$anon")
espera() { [[ $2 == "$1" ]] || { echo "FALLO: $3 (respuesta $2)"; exit 1; }; echo "bien: $3"; }

espera 200 "$(printf 'x' | codigo "$api/$ruta" "${S[@]}" -H 'content-type: image/png' --data-binary @-)" 'se sube la foto'
espera '4??' "$(codigo "$api/public/$ruta")" 'la dirección estable no abre'
espera '4??' "$(codigo "$api/$ruta" "${A[@]}")" 'sin sesión no se descarga'
espera '4??' "$(codigo "$api/sign/$ruta" "${A[@]}" -H 'content-type: application/json' -d '{"expiresIn":60}')" 'sin sesión no se obtiene enlace'
# El mismo formato en lote que usa la aplicación (lib/services/supabase/enlaces_privados.dart).
enlace=$(curl -fsS "$api/sign/${ruta%%/*}" "${S[@]}" -H 'content-type: application/json' -d "{\"expiresIn\":3,\"paths\":[\"${ruta#*/}\"]}" | jq -er '.[0].signedURL')
[[ $enlace == /object/sign/* ]] || { echo "FALLO: formato de enlace inesperado"; exit 1; }
espera 200 "$(codigo "${api%/object}$enlace")" 'el enlace firmado abre'
sleep 5
espera '4??' "$(codigo "${api%/object}$enlace")" 'el enlace caducado no abre'
curl -fsS -X DELETE "$api/$ruta" "${S[@]}" > /dev/null
