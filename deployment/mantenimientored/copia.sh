#!/usr/bin/env bash
# Copia cifrada de base de datos, ficheros y secretos con restic.
# /opt/mantenimientored/copias.env (600) define RESTIC_REPOSITORY y RESTIC_PASSWORD_FILE.
set -euo pipefail
umask 077
BASE=${BASE:-/opt/mantenimientored}
set -a; . "$BASE/copias.env"; set +a
cd "$BASE/supabase"
tmp=$BASE/copia-en-curso
rm -rf "$tmp"; mkdir "$tmp"; trap 'rm -rf "$tmp"' EXIT

docker compose exec -T db pg_dump -U supabase_admin -d postgres -Fc > "$tmp/base.dump"
"$(dirname "$(readlink -f "$0")")/recuento.sh" docker compose exec -T db > "$tmp/recuento.txt"
docker compose exec -T db tar -C /etc/postgresql-custom -cf - . > "$tmp/postgresql-custom.tar"
cp .env "$tmp/env"

restic cat config > /dev/null 2>&1 || restic init -q
restic backup -q --tag mantenimientored "$tmp" "$BASE/supabase/volumes/storage"
restic forget -q --tag mantenimientored --group-by tags --keep-daily 7 --keep-weekly 5 --keep-monthly 12 --prune
restic check -q
echo "Copia terminada: $(date -Is)"
