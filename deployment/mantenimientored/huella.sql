-- Huella del contenido de una base. Dos bases con la misma huella tienen los mismos datos, estructura y permisos.
-- shortcut: resume cada tabla en memoria; si alguna pasa de 1 GB en texto, resumir por bloques.
\set ON_ERROR_STOP 1
\pset format unaligned
\pset tuples_only on
set datestyle = 'ISO'; set timezone = 'UTC'; set extra_float_digits = 1;
select format('select %L, count(*), md5(coalesce(string_agg(t::text, E''\n'' order by t::text collate "C"), '''')) from %I.%I t;',
  'tabla ' || schemaname || '.' || tablename, schemaname, tablename)
from pg_tables where schemaname in ('public', 'auth', 'storage', 'vault', 'cron', 'supabase_migrations') order by schemaname, tablename \gexec
select 'secretos', count(*), md5(coalesce(string_agg(name || decrypted_secret, E'\n' order by name collate "C"), '')) from vault.decrypted_secrets;
select 'secuencia ' || schemaname || '.' || sequencename, last_value from pg_sequences where schemaname in ('public', 'auth', 'storage') order by 1;

create function pg_temp.resumen(nombre text, consulta text) returns text language plpgsql as $$
declare r text;
begin
  execute format('select count(*) || ''|'' || md5(coalesce(string_agg(x, E''\n'' order by x collate "C"), '''')) from (%s) s(x)', consulta) into r;
  return nombre || '|' || r;
end $$;
select pg_temp.resumen('políticas', 'select p::text from pg_policies p');
select pg_temp.resumen('funciones', $$select pg_get_functiondef(p.oid) || p.proowner::regrole from pg_proc p where prokind in ('f','p') and pronamespace::regnamespace::text in ('public','auth','storage')$$);
select pg_temp.resumen('disparadores', 'select tgrelid::regclass || pg_get_triggerdef(oid) || tgenabled::text from pg_trigger where not tgisinternal');
-- PostgreSQL recoloca los ::text de los CHECK al recrearlos; se comparan sin ellos.
select pg_temp.resumen('restricciones', $$select conrelid::regclass || conname || regexp_replace(pg_get_constraintdef(oid), '::(character varying|text)(\[\])?|[() ]', '', 'g') || convalidated from pg_constraint where connamespace::regnamespace::text in ('public','auth','storage')$$);
select pg_temp.resumen('índices', $$select indexdef from pg_indexes where schemaname in ('public','auth','storage')$$);
select pg_temp.resumen('vistas', $$select schemaname || viewname || viewowner || definition from pg_views where schemaname in ('public','auth','storage')$$);
select pg_temp.resumen('tablas y RLS', $$select oid::regclass || relkind::text || relowner::regrole || relrowsecurity || relforcerowsecurity from pg_class where relkind in ('r','p','v','m') and relnamespace::regnamespace::text in ('public','auth','storage')$$);
select pg_temp.resumen('permisos de tablas', $$select c.oid::regclass || a.grantor::regrole::text || a.grantee || a.privilege_type || a.is_grantable from pg_class c, aclexplode(c.relacl) a where a.grantee = 0 and relnamespace::regnamespace::text in ('public','auth','storage') union all select c.oid::regclass || a.grantor::regrole::text || a.grantee::regrole || a.privilege_type || a.is_grantable from pg_class c, aclexplode(c.relacl) a where a.grantee <> 0 and relnamespace::regnamespace::text in ('public','auth','storage')$$);
select pg_temp.resumen('permisos de funciones', $$select p.oid::regprocedure || case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end || a.privilege_type from pg_proc p, aclexplode(p.proacl) a where pronamespace::regnamespace::text in ('public','auth','storage')$$);
select pg_temp.resumen('permisos por defecto', $$select d.defaclrole::regrole || d.defaclnamespace::regnamespace::text || d.defaclobjtype::text || case a.grantee when 0 then 'PUBLIC' else a.grantee::regrole::text end || a.privilege_type from pg_default_acl d, aclexplode(d.defaclacl) a$$);
select pg_temp.resumen('roles', $$select rolname || rolsuper || rolinherit || rolcreaterole || rolcreatedb || rolcanlogin || rolreplication || rolbypassrls || coalesce(rolpassword, '') from pg_authid$$);
select pg_temp.resumen('pertenencia a roles', 'select roleid::regrole::text || member::regrole || admin_option || inherit_option || set_option from pg_auth_members');
select pg_temp.resumen('ajustes', $$select coalesce(d.datname, '') || case setrole when 0 then '' else setrole::regrole::text end || c from pg_db_role_setting left join pg_database d on d.oid = setdatabase, unnest(setconfig) c$$);
select pg_temp.resumen('extensiones', 'select extname || extversion || extnamespace::regnamespace from pg_extension');
select pg_temp.resumen('publicaciones', 'select p::text from pg_publication_tables p');
