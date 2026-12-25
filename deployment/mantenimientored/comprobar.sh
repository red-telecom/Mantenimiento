#!/usr/bin/env bash
# Comprobaciones de la instalación. Sale con error si falla alguna o si alguna no se puede ejecutar.
set -uo pipefail
BASE=${BASE:-/opt/mantenimientored}
MIG=$(dirname "$(readlink -f "$0")")/../../supabase/migrations
cd "$BASE/supabase" || exit 1
fallos=0
ok() { # ok nombre esperado comando...
  local nombre=$1 esperado=$2 obtenido rc
  shift 2
  obtenido=$("$@"); rc=$?
  if [ "$rc" != 0 ]; then echo "FALLO $nombre (la comprobación no se pudo ejecutar, código $rc)"; fallos=$((fallos + 1))
  elif [ "$obtenido" != "$esperado" ]; then echo "FALLO $nombre (esperado $esperado, obtenido $obtenido)"; fallos=$((fallos + 1))
  else echo "OK    $nombre"; fi
}
val() { sed -n "s/^$1=//p" .env; }
sql() { docker compose exec -T db psql -X -At -v ON_ERROR_STOP=1 -U postgres -d postgres -c "$1" < /dev/null; }
# Recién arrancada, la API contesta 503 unos segundos: ninguna comprobación espera ese código.
http() {
  local c i
  for i in 1 2 3 4 5 6; do
    c=$(curl -sS -o /dev/null -m 15 -w '%{http_code}' "$@") || return
    [ "$c" = 503 ] && [ "$i" -lt 6 ] || break
    sleep 5
  done
  printf '%s' "$c"
}
sin_salud() { # servicios definidos menos servicios en marcha y sanos
  local definidos sanos
  definidos=$(docker compose config --services) && [ -n "$definidos" ] || return 1
  sanos=$(docker compose ps -a --format '{{.Service}} {{.State}} {{.Health}}') || return 1
  sanos=$(awk '$2 == "running" && ($3 == "" || $3 == "healthy") { print $1 }' <<< "$sanos")
  comm -23 <(sort <<< "$definidos") <(sort <<< "$sanos") | xargs
}
puertos() {
  local salida
  salida=$(docker compose ps --format '{{.Ports}}') && [ -n "$salida" ] || return 1
  { grep -oE '(0\.0\.0\.0|\[::\]):[0-9]+' <<< "$salida" || true; } | sed 's/.*://' | sort -u | xargs
}
ANON=$(val ANON_KEY); API=http://127.0.0.1:8000
[ -n "$ANON" ] || { echo "FALLO no se puede leer ANON_KEY de .env"; exit 1; }
migraciones=("$MIG"/*.sql)
[ -e "${migraciones[0]}" ] || { echo "FALLO no hay migraciones en $MIG"; exit 1; }
tablas="from pg_class where relnamespace='public'::regnamespace and relkind in ('r','p')"

ok "servicios sin salud" "" sin_salud
ok "tablas public sin RLS" "ninguna" sql "select coalesce(string_agg(relname, ',' order by relname), 'ninguna') $tablas and not relrowsecurity"
ok "tablas legibles por anon" "ninguna" sql "select coalesce(string_agg(relname, ',' order by relname), 'ninguna') $tablas and has_table_privilege('anon', oid, 'select')"
ok "migraciones registradas" "${#migraciones[@]}" sql 'select count(*) from supabase_migrations.schema_migrations'
# Sin las tareas de la base no hay avisos de plazo ni visitas preventivas, y nadie lo notaría. Las de cada minuto deben tener una ejecución reciente.
ok "tareas de la base" "ninguna" sql "select coalesce(string_agg(j.jobname, ',' order by j.jobname), 'ninguna') from cron.job j left join lateral (select status, start_time from cron.job_run_details d where d.jobid = j.jobid and d.status in ('succeeded', 'failed') order by runid desc limit 1) u on true where not j.active or u.status = 'failed' or (j.schedule = '* * * * *' and now() - pg_postmaster_start_time() > interval '10 minutes' and coalesce(u.start_time, '-infinity') < now() - interval '10 minutes')"
ok "avisos que no salen por correo" 0 sql "select count(*) from email_notification_queue where delivered_at is null and delivery_attempts >= 10 and enqueued_at > now() - interval '1 day'"
ok "auth" 200 http -H "apikey: $ANON" "$API/auth/v1/health"
ok "rest anónimo denegado" 401 http -H "apikey: $ANON" "$API/rest/v1/workspaces?select=id"
ok "rest sin clave denegado" 401 http "$API/rest/v1/workspaces?select=id"
ok "storage" 200 http -H "apikey: $ANON" "$API/storage/v1/status"
ok "función sin JWT denegada" 401 http -X POST "$API/functions/v1/send-invitation-email"
ok "registro público cerrado" 422 http -X POST -H "apikey: $ANON" -H 'content-type: application/json' -d '{"email":"prueba@example.com","password":"Sintetica-0000"}' "$API/auth/v1/signup"
ok "plantillas de correo" 200 docker compose exec -T caddy sh -c 'for f in invite recovery confirmation magic_link email_change; do wget -qO- "http://127.0.0.1:8081/$f.html" | grep -q MantenimientoRed || exit 1; done; echo 200'
ok "WhatsApp sin clave denegado" 401 docker compose exec -T waha curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3000/api/sessions
if [ -e /etc/systemd/system/mr-comunicaciones.service ]; then ok "recepción de mensajes" active systemctl is-active mr-comunicaciones.service; fi
ok "canales activos sin conexión" ninguno sql "select coalesce(string_agg(tipo || ': ' || estado, ', '), 'ninguno') from com_canales where activo and estado <> 'conectado' and estado_en < now() - interval '10 minutes'"
esperados="443 80"; [ -z "$(val WEB_BIND)" ] || esperados=""
ok "puertos publicados fuera de local" "$esperados" puertos
echo "Fallos: $fallos"
[ "$fallos" = 0 ]
