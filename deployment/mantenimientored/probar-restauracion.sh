#!/usr/bin/env bash
# Restaura la última copia en un PostgreSQL temporal y aislado, y la compara con el original. No toca la base en uso.
set -euo pipefail
umask 077
BASE=${BASE:-/opt/mantenimientored}
AQUI=$(dirname "$(readlink -f "$0")")
set -a; . "$BASE/copias.env"; set +a
cd "$BASE/supabase"
imagen=$(docker compose config --images | grep supabase/postgres:)
tmp=$(mktemp -d "$BASE/restauracion.XXXX")
trap 'docker rm -f mr-restauracion > /dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
inicio=$SECONDS

restic restore latest -q --tag mantenimientored --target "$tmp"
copia=$tmp$BASE/copia-en-curso
docker rm -f mr-restauracion > /dev/null 2>&1 || true
docker run -d --name mr-restauracion --network none -e POSTGRES_PASSWORD=temporal -e PGPASSWORD=temporal "$imagen" > /dev/null
for _ in $(seq 60); do
  docker logs mr-restauracion 2>&1 | grep -q 'init process complete' && docker exec mr-restauracion pg_isready -q -U postgres -h localhost && break
  sleep 1
done
docker exec -i mr-restauracion pg_restore -U supabase_admin -d postgres --clean --if-exists < "$copia/base.dump" 2> "$tmp/avisos.txt" || true
"$AQUI/recuento.sh" docker exec -i mr-restauracion > "$tmp/recuento.txt"

if ! diff "$copia/recuento.txt" "$tmp/recuento.txt"; then
  echo "FALLO: la base restaurada no coincide"; tail -n 20 "$tmp/avisos.txt"; exit 1
fi
diff <(cd volumes/storage && find . -type f -exec sha256sum {} + | sort) \
     <(cd "$tmp$BASE/supabase/volumes/storage" && find . -type f -exec sha256sum {} + | sort)
echo "Restauración verificada en $((SECONDS - inicio)) s: $(wc -l < "$tmp/recuento.txt") comprobaciones iguales"
