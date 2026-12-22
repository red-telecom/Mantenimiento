-- MR-051: el aviso de las cuentas de solo lectura nombraba la marca heredada.
do $$
begin
  execute replace(pg_get_functiondef('public.enforce_read_only_demo()'::regprocedure),
    'This FieldFleet demo is read-only.', 'Esta cuenta es de solo lectura.');
end $$;
