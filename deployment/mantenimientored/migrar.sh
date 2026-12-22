#!/usr/bin/env bash
# Aplica las migraciones pendientes, cada una en su transacción y con registro compatible con la CLI de Supabase.
set -euo pipefail
BASE=${BASE:-/opt/mantenimientored}
MIG=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../supabase/migrations" && pwd)
cd "$BASE/supabase"
sql() { docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }

sql -c "create schema if not exists supabase_migrations;
create table if not exists supabase_migrations.schema_migrations (version text primary key, statements text[], name text);" 2>/dev/null
hechas=$(sql -At -c "select version from supabase_migrations.schema_migrations")

n=0
guion=$(mktemp); trap 'rm -f "$guion"' EXIT
export LC_ALL=C
for f in "$MIG"/*.sql; do
  b=$(basename "$f" .sql); v=${b%%_*}
  grep -qx "$v" <<< "$hechas" && continue
  { printf '\\echo %s\nbegin;\n' "$b"; cat "$f"
    printf "\n;insert into supabase_migrations.schema_migrations(version, name) values ('%s', '%s');\ncommit;\n" "$v" "${b#*_}"; } >> "$guion"
  n=$((n + 1))
done
if [ "$n" -gt 0 ]; then
  sql < "$guion" | tail -n 5
  sql -c "notify pgrst, 'reload schema'"
fi
echo "Migraciones aplicadas: $n"
