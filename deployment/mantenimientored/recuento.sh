#!/usr/bin/env bash
# Huella comparable de una base: filas por tabla, políticas y funciones. Recibe el prefijo para llegar a psql.
set -euo pipefail
"$@" psql -X -At -v ON_ERROR_STOP=1 -U supabase_admin -d postgres <<'S'
select format('select %L || '' '' || count(*) from %I.%I;', schemaname || '.' || tablename, schemaname, tablename)
from pg_tables where schemaname in ('public', 'auth', 'storage', 'supabase_migrations') order by 1 \gexec
select 'politicas ' || count(*) from pg_policies;
select 'funciones ' || count(*) from pg_proc where pronamespace = 'public'::regnamespace;
S
