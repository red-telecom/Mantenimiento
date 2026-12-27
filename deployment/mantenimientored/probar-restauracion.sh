#!/usr/bin/env bash
# Restaura la última copia en un PostgreSQL temporal y aislado, y la compara con el original. No toca la base en uso.
# Cualquier error de restauración o diferencia de contenido termina con error.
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
for f in base.dump roles.sql huella.txt ficheros.txt postgresql-custom.tar env; do
  [ -e "$copia/$f" ] || { echo "FALLO: falta $f en la copia"; exit 1; }
done
grep -q '^tabla public\.' "$copia/huella.txt" || { echo "FALLO: huella vacía"; exit 1; }

# La clave de Vault viaja en postgresql-custom: sin ella los secretos no se descifran.
mkdir "$tmp/custom"; tar --numeric-owner -xf "$copia/postgresql-custom.tar" -C "$tmp/custom"
docker rm -f mr-restauracion > /dev/null 2>&1 || true
# Las tareas programadas de la base restaurada no deben ejecutarse: cambiarían la copia.
docker run -d --name mr-restauracion --network none -v "$tmp/custom:/etc/postgresql-custom" \
  -e POSTGRES_PASSWORD=temporal "$imagen" postgres -D /etc/postgresql -c cron.launch_active_jobs=off > /dev/null
listo=
for _ in $(seq 90); do
  if docker logs mr-restauracion 2>&1 | grep -q 'init process complete' && docker exec mr-restauracion pg_isready -q -U postgres -h localhost; then listo=1; break; fi
  sleep 1
done
[ -n "$listo" ] || { echo "FALLO: PostgreSQL no arranca"; docker logs --tail 20 mr-restauracion; exit 1; }

en_copia() { docker exec -i mr-restauracion "$@"; }
# Los roles que ya trae la imagen no se crean otra vez; sus atributos y contraseñas sí se restauran.
sed -E "s/^CREATE ROLE (.*);\$/do \\$\\$ begin if to_regrole('\1') is null then create role \1; end if; end \\$\\$;/" "$copia/roles.sql" > "$tmp/roles.sql"
docker exec -i -e PGOPTIONS=--client-min-messages=warning mr-restauracion psql -X -q -v ON_ERROR_STOP=1 -U supabase_admin -d template1 < "$tmp/roles.sql"
en_copia psql -X -q -v ON_ERROR_STOP=1 -U supabase_admin -d template1 -c 'drop database postgres with (force)' < /dev/null
en_copia pg_restore -U supabase_admin -d template1 --create --exit-on-error < "$copia/base.dump"
en_copia psql -X -q -U supabase_admin -d postgres < "$AQUI/huella.sql" > "$tmp/huella.txt"

diff "$copia/huella.txt" "$tmp/huella.txt" || { echo "FALLO: la base restaurada no coincide"; exit 1; }
python3 "$AQUI/ficheros.py" "$tmp$BASE/supabase/volumes/storage" > "$tmp/ficheros.txt"
diff "$copia/ficheros.txt" "$tmp/ficheros.txt" || { echo "FALLO: los ficheros restaurados no coinciden"; exit 1; }
python3 - "$copia/waha" <<'P' || { echo "FALLO: la sesión de WhatsApp restaurada está dañada"; exit 1; }
import pathlib, sqlite3, sys
raiz = pathlib.Path(sys.argv[1])
assert raiz.is_dir()
for f in raiz.rglob("*"):
    if f.is_file() and f.open("rb").read(16) == b"SQLite format 3\0":
        assert sqlite3.connect(f).execute("pragma integrity_check").fetchone()[0] == "ok", f
P
docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U postgres -d postgres -c "insert into public.operacion_hitos(clave) values ('restauracion') on conflict (clave) do update set momento = now()" < /dev/null || echo 'Aviso: no se ha anotado en la base de datos'
echo "Restauración verificada en $((SECONDS - inicio)) s: $(wc -l < "$tmp/huella.txt") huellas y $(grep -c . "$tmp/ficheros.txt" || true) ficheros iguales"
