#!/usr/bin/env bash
# Solo CI: actualiza a esta versión una instalación de la anterior que ya tiene datos y comprueba que no se pierde nada.
# Uso: actualizacion.sh carpeta-de-la-versión-anterior
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Solo para CI" >&2; exit 1; }
antes=$1; aqui=$(cd "$(dirname "$0")" && pwd)
"$antes/deployment/mantenimientored/instalar.sh" | tail -2
cd /opt/mantenimientored/supabase
sql() { docker compose exec -T db psql -X -qAt -v ON_ERROR_STOP=1 -U postgres -d postgres "$@"; }
admin=$(cat /proc/sys/kernel/random/uuid); tecnico=$(cat /proc/sys/kernel/random/uuid)
sql -c "insert into auth.users(id, email, aud, role) values ('$admin', 'recorrido@example.com', 'authenticated', 'authenticated'), ('$tecnico', 'tecnico@example.com', 'authenticated', 'authenticated')"
sql -v admin="$admin" -v tecnico="$tecnico" < "$antes/deployment/mantenimientored/pruebas/recorrido/datos.sql" > /dev/null
# Filas de cada tabla y huella de su contenido: solo de las columnas que ya existían.
# Cambios a propósito, que no se comparan: los permisos de comunicaciones, con la fecha del rol, sus avisos y las tablas del bot anterior, sin uso.
huella() { sql -c "select format('select %L, count(*), md5(coalesce(string_agg(t::text, chr(10) order by t::text), '''')) from (select %s from public.%I%s) t;', tabla, string_agg(quote_ident(columna) || case when columna = 'module_permissions' then ' - ''{communications,channels_admin}''::text[]' else '' end, ',' order by columna), tabla, case when tabla = 'notification_types' then ' where code not like ''com\_%''' else '' end) from ensayo.columnas where tabla not like 'telegram\_%' and (tabla, columna) <> ('workspace_role_templates', 'updated_at') group by tabla order by tabla" | sql; }
sql -c "create schema ensayo; create table ensayo.columnas as select table_name::text tabla, column_name::text columna from information_schema.columns join information_schema.tables using (table_schema, table_name) where table_schema = 'public' and table_type = 'BASE TABLE'"
# Las tareas programadas cambian datos por su cuenta: paradas mientras se compara.
sql -c "select cron.alter_job(jobid, active := false) from cron.job" > /dev/null
huella > /tmp/antes; [ "$(awk -F'|' '$2 > 0' /tmp/antes | wc -l)" -gt 30 ] || { echo 'FALLO: faltan datos de partida'; exit 1; }
"$aqui/../instalar.sh" | tail -2
huella > /tmp/despues
# Una migración puede cambiar datos a propósito: aquí se vería, y hay que anotarlo.
diff /tmp/antes /tmp/despues || { echo 'FALLO: la actualización cambia o pierde datos'; exit 1; }
[ "$(docker compose exec -T functions ls /home/deno/functions | grep -vE '^(main|_shared|deno.jsonc)$' | sort)" = "$(ls "$aqui/../../../supabase/functions" | grep -vE '^(main|_shared)$' | sort)" ] || { echo 'FALLO: quedan funciones de la versión anterior'; exit 1; }
sql -c "drop schema ensayo cascade; select cron.alter_job(jobid, active := true) from cron.job" > /dev/null
"$aqui/../comprobar.sh"
echo "Actualización con datos: correcto ($(awk -F'|' '{ n += $2 } END { print n }' /tmp/antes) filas)"
