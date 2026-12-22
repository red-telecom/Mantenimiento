#!/usr/bin/env bash
# Comprobaciones de la instalación. Sale con error si falla alguna.
set -uo pipefail
BASE=${BASE:-/opt/mantenimientored}
cd "$BASE/supabase"
fallos=0
ok() { if [ "$2" = "$3" ]; then echo "OK    $1"; else echo "FALLO $1 (esperado $2, obtenido $3)"; fallos=$((fallos + 1)); fi; }
val() { grep "^$1=" .env | cut -d= -f2-; }
sql() { docker compose exec -T db psql -X -At -U postgres -d postgres -c "$1"; }
http() { curl -s -o /dev/null -m 15 -w '%{http_code}' "$@"; }
ANON=$(val ANON_KEY); API=http://127.0.0.1:8000

ok "contenedores sanos" 0 "$(docker compose ps -a --format '{{.State}} {{.Health}}' | grep -vcE '^running (healthy)?$')"
ok "tablas public sin RLS" "" "$(sql "select string_agg(relname, ',' order by relname) from pg_class where relnamespace='public'::regnamespace and relkind in ('r','p') and not relrowsecurity")"
ok "tablas legibles por anon" "" "$(sql "select string_agg(relname, ',' order by relname) from pg_class where relnamespace='public'::regnamespace and relkind in ('r','p') and has_table_privilege('anon', oid, 'select')")"
ok "migraciones registradas" "$(ls "$(dirname "$(readlink -f "$0")")"/../../supabase/migrations/*.sql 2>/dev/null | wc -l)" "$(sql 'select count(*) from supabase_migrations.schema_migrations')"
ok "auth" 200 "$(http -H "apikey: $ANON" $API/auth/v1/health)"
ok "rest anónimo denegado" 401 "$(http -H "apikey: $ANON" "$API/rest/v1/workspaces?select=id")"
ok "rest sin clave denegado" 401 "$(http "$API/rest/v1/workspaces?select=id")"
ok "storage" 200 "$(http -H "apikey: $ANON" $API/storage/v1/status)"
ok "función sin JWT denegada" 401 "$(http -X POST $API/functions/v1/send-invitation-email)"
ok "registro público cerrado" 422 "$(http -X POST -H "apikey: $ANON" -H 'content-type: application/json' -d '{"email":"prueba@example.com","password":"Sintetica-0000"}' $API/auth/v1/signup)"
esperados="443 80"; [ -z "$(val WEB_BIND)" ] || esperados=""
ok "puertos publicados fuera de local" "$esperados" "$(docker compose ps --format '{{.Ports}}' | grep -oE '0\.0\.0\.0:[0-9]+' | cut -d: -f2 | sort -u | xargs)"
echo "Fallos: $fallos"
[ "$fallos" = 0 ]
