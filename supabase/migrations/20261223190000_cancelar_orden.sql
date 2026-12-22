-- MR-026. Quien ejecuta una orden puede rechazarla con motivo; cancelarla es cosa de quien gestiona órdenes.
create function public.orden_cancelacion_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is not null and not gestiona_incidencias(new.workspace_id) then
    raise exception 'Solo quien gestiona órdenes puede cancelarlas' using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function public.orden_cancelacion_valida() from public, anon, authenticated;
create trigger cancelacion_valida before update of status on public.work_orders for each row
  when (new.status = 'cancelled' and old.status <> 'cancelled') execute function public.orden_cancelacion_valida();
