-- Las instalaciones nuevas de Supabase (>= 0.8.7) ya no abren por defecto las
-- tablas de public a los roles de la API, y las migraciones heredadas cuentan
-- con ello. Se devuelve el acceso solo a usuarios autenticados y al servicio;
-- las filas las limita RLS. El rol anónimo se queda sin acceso directo a tablas.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO authenticated, service_role;
