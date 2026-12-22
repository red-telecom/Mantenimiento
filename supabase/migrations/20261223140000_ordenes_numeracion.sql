-- MR-026. Número de orden único en la empresa y asignado por la base de datos; antes lo calculaba cada pantalla y por proyecto.
create unique index work_orders_numero on public.work_orders (workspace_id, number);
alter table public.work_orders alter column created_by set default auth.uid();
create function public.orden_numerar() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if coalesce(btrim(new.number), '') = '' then
    perform pg_advisory_xact_lock(hashtextextended('ordenes' || new.workspace_id, 0));
    select 'OT-' || lpad((coalesce(max(substring(number from '^OT-(\d{1,9})$')::int), 0) + 1)::text, 5, '0') into new.number
    from work_orders where workspace_id = new.workspace_id;
  end if;
  return new;
end $$;
revoke all on function public.orden_numerar() from public, anon, authenticated;
create trigger numerar before insert on public.work_orders for each row execute function public.orden_numerar();
