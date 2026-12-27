#!/usr/bin/env bash
# Copia cifrada de base de datos, roles, ficheros y secretos con restic.
# /opt/mantenimientored/copias.env (600) define RESTIC_REPOSITORY y RESTIC_PASSWORD_FILE.
set -euo pipefail
umask 077
BASE=${BASE:-/opt/mantenimientored}
AQUI=$(dirname "$(readlink -f "$0")")
set -a; . "$BASE/copias.env"; set +a
cd "$BASE/supabase"
tmp=$BASE/copia-en-curso
rm -rf "$tmp"; mkdir "$tmp"
trap 'rm -rf "$tmp"; docker compose exec -T db rm -f /tmp/base.dump < /dev/null' EXIT

docker compose exec -T db pg_dumpall -U supabase_admin --roles-only < /dev/null > "$tmp/roles.sql"
# La huella y el volcado leen la misma instantánea: los cambios durante la copia no los separan.
{
  cat <<'S'
\set ON_ERROR_STOP 1
begin isolation level repeatable read;
select pg_export_snapshot() as instantanea \gset
\setenv INSTANTANEA :instantanea
\! umask 077; pg_dump -U supabase_admin -d postgres -Fc --create --snapshot="$INSTANTANEA" -f /tmp/base.dump < /dev/null
\if :SHELL_ERROR
  select 'pg_dump ha fallado'::int;
\endif
S
  cat "$AQUI/huella.sql"
} | docker compose exec -T db psql -X -q -U supabase_admin -d postgres > "$tmp/huella.txt"
docker compose exec -T db cat /tmp/base.dump < /dev/null > "$tmp/base.dump"
docker compose exec -T db tar -C /etc/postgresql-custom -cf - . < /dev/null > "$tmp/postgresql-custom.tar"
cp .env "$tmp/env"
# Sesión de WhatsApp: con el proceso detenido un instante, para que su base de datos no se copie a medias.
docker compose pause waha > /dev/null 2>&1 || true
cp -a volumes/waha "$tmp/waha" || { docker compose unpause waha > /dev/null 2>&1 || true; exit 1; }
docker compose unpause waha > /dev/null 2>&1 || true
python3 "$AQUI/ficheros.py" "$BASE/supabase/volumes/storage" > "$tmp/ficheros.txt"

restic cat config > /dev/null 2>&1 || restic init -q
restic backup -q --tag mantenimientored "$tmp" "$BASE/supabase/volumes/storage"
restic forget -q --tag mantenimientored --group-by tags --keep-daily 7 --keep-weekly 5 --keep-monthly 12 --prune
restic check -q
docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U postgres -d postgres -c "insert into public.operacion_hitos(clave) values ('copia') on conflict (clave) do update set momento = now()" < /dev/null || echo 'Aviso: no se ha anotado en la base de datos'
echo "Copia terminada: $(date -Is)"
