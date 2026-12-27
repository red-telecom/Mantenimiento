#!/usr/bin/env bash
# Prueba de copia y restauración con datos sintéticos, incluidos los casos en que debe fallar.
# Solo para CI: escribe datos en la instalación.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Solo se ejecuta en CI"; exit 1; }
BASE=${BASE:-/opt/mantenimientored}
AQUI=$(cd "$(dirname "$0")" && pwd); RAIZ=$AQUI/..
cd "$BASE/supabase"
SERVICIO=$(sed -n 's/^SERVICE_ROLE_KEY=//p' .env); API=http://127.0.0.1:8000
sql() { docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U supabase_admin -d postgres "$@"; }
api() { curl -fsS -H "apikey: $SERVICIO" -H "Authorization: Bearer $SERVICIO" "$@"; }

usuario=$(api -H 'content-type: application/json' -d "{\"email\":\"tecnica@example.com\",\"password\":\"$(openssl rand -hex 16)\",\"email_confirm\":true}" $API/auth/v1/admin/users | jq -er .id)
sql -v usuario="$usuario" < "$AQUI/datos-sinteticos.sql"
head -c 300000 /dev/urandom > /tmp/plano.pdf
api -o /dev/null -H 'content-type: application/pdf' --data-binary @/tmp/plano.pdf "$API/storage/v1/object/project-files/pruebas/plano.pdf"

"$RAIZ/copia.sh"
"$RAIZ/probar-restauracion.sh" | tee /tmp/restauracion.log
grep -q 'huellas y [1-9][0-9]* ficheros iguales' /tmp/restauracion.log
[ "$(sql -At -c "select count(*) from public.operacion_hitos where clave in ('copia', 'restauracion')")" = 2 ] || { echo 'FALLO: la copia o la restauración no quedan anotadas'; exit 1; }

debe_fallar() { # nombre mensaje
  if "$RAIZ/probar-restauracion.sh" > /tmp/negativo.log 2>&1; then echo "FALLO: no detecta $1"; exit 1; fi
  grep -q "$2" /tmp/negativo.log || { echo "FALLO: $1 termina por otro motivo"; tail -n 20 /tmp/negativo.log; exit 1; }
  echo "OK    detecta $1"
}
set -a; . "$BASE/copias.env"; set +a
alterar() { # orden que cambia la última copia, guardada como una nueva
  local t; t=$(mktemp -d)
  restic restore latest -q --tag mantenimientored --target "$t" > /dev/null
  rm -rf "$BASE/copia-en-curso"; cp -a "$t$BASE/copia-en-curso" "$BASE/"
  "$@"
  restic backup -q --tag mantenimientored "$BASE/copia-en-curso" "$BASE/supabase/volumes/storage"
  rm -rf "$t" "$BASE/copia-en-curso"
}
volcado() { docker compose exec -T db pg_dump -U supabase_admin -d postgres -Fc --create < /dev/null > "$BASE/copia-en-curso/base.dump"; }

sql -c "update public.tasks set title = title || '.'"
alterar volcado
debe_fallar "un solo texto cambiado con el mismo número de filas" 'base restaurada no coincide'
# El volcado rehecho ya difiere en operacion_hitos (se anota tras la instantánea): tiene que salir la tabla cambiada.
grep -q '^> tabla public\.tasks|' /tmp/negativo.log || { echo 'FALLO: no señala el texto cambiado'; exit 1; }
sql -c "update public.tasks set title = rtrim(title, '.')"

"$RAIZ/copia.sh"
alterar sed -i 's/plano/plan0/' "$BASE/copia-en-curso/ficheros.txt"
debe_fallar "ficheros distintos" 'ficheros restaurados no coinciden'

alterar truncate -s 500000 "$BASE/copia-en-curso/base.dump"
debe_fallar "un volcado incompleto" 'pg_restore: error'
