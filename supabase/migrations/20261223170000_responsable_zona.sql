-- MR-017. Quien responde de una infraestructura en una zona tiene que ser de la empresa.
create function public.responsable_valido() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.responsable_id is not null and not exists (select 1 from workspace_members where user_id = new.responsable_id and workspace_id = new.workspace_id) then
    raise exception 'La persona responsable no es de esta empresa' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function public.responsable_valido() from public, anon, authenticated;
create trigger responsable_valido before insert or update of responsable_id on public.zona_infraestructuras for each row execute function public.responsable_valido();
