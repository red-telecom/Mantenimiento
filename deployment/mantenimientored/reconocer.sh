#!/usr/bin/env bash
# Reconoce el texto de un PDF escaneado de la biblioteca técnica. Se lanza cada minuto; sin documentos pendientes no hace nada.
# El fichero lo ha subido una persona: se procesa sin red, sin acceso a los datos del servidor y con límites de memoria y tiempo.
set -euo pipefail
umask 077
BASE=${BASE:-/opt/mantenimientored}
cd "$BASE/supabase"
sql() { docker compose exec -T db psql -X -qAt -v ON_ERROR_STOP=1 -U postgres -d postgres; }

fila=$(sql <<< "select c.id || ' ' || c.ruta || ' ' || o.version from conocimientos c join storage.objects o on o.bucket_id = 'conocimiento' and o.name = c.ruta
  where c.extraccion = 'sin_texto' and c.estado = 'borrador' and c.extraccion_error is null and c.ruta like '%.pdf' order by c.updated_at limit 1")
[ -n "$fila" ] || exit 0
read -r id ruta version <<< "$fila"
[[ "$id $ruta $version" =~ ^[0-9a-f-]{36}\ [0-9a-f-]{36}/[0-9a-f-]{36}\.pdf\ [0-9a-f-]{36}$ ]] || { echo "Ruta no esperada"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# shellcheck disable=SC2016
aislado='set -euo pipefail
cd "$(mktemp -d)"; cat > d.pdf
n=$(pdfinfo d.pdf | sed -n "s/^Pages: *//p")
[ "$n" -le 200 ] || exit 3
for ((p = 1; p <= n; p++)); do
  pdftoppm -f "$p" -l "$p" -scale-to 3500 -gray -singlefile d.pdf p
  OMP_THREAD_LIMIT=1 tesseract p.pgm - -l spa 2> /dev/null | tr -d "\f"; printf "\f"
done'
error=""
if systemd-run --quiet --pipe --wait --collect -p DynamicUser=yes -p PrivateNetwork=yes -p PrivateTmp=yes -p PrivateDevices=yes -p ProtectSystem=strict -p ProtectHome=yes \
    -p InaccessiblePaths="$BASE" -p NoNewPrivileges=yes -p CapabilityBoundingSet= -p MemoryMax=1G -p CPUQuota=100% -p Nice=15 -p RuntimeMaxSec=1800 \
    bash -c "$aislado" < "volumes/storage/stub/stub/conocimiento/$ruta/$version" > "$tmp/texto"; then :; else
  if [ $? = 3 ]; then error="El PDF escaneado pasa de 200 páginas: súbelo en partes."; else error="No se ha podido reconocer el texto. Comprueba que el PDF se abre bien."; fi
  : > "$tmp/texto"
fi
paginas=$(python3 -I -c 'import base64, json, sys
t = sys.stdin.buffer.read().decode("utf-8", "replace").replace("\0", "")
print(base64.b64encode(json.dumps(t.split("\f")[:-1]).encode()).decode())' < "$tmp/texto")
n=$(sql <<< "select conocimiento_reconocido('$id', '$ruta', convert_from(decode('$paginas', 'base64'), 'utf8')::jsonb, nullif('$error', ''))")
echo "Documento $id: $n fragmentos${error:+. $error}"
