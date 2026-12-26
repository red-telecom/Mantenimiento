-- Dos defectos hallados al ampliar las pruebas (MR-052, MR-034 y decisiones del 2026-12-26).

-- 1. Quien pierde el acceso al conocimiento seguía leyendo sus consultas anteriores, con las respuestas y los títulos citados.
alter policy lectura on public.agente_consultas using (public.permiso_interno(workspace_id, 'knowledge', 'read')
  and (autor_id = (select auth.uid()) or public.permiso_interno(workspace_id, 'knowledge', 'write')));

-- 2. Cerrar una incidencia a la vez que otra sesión reabría una revisión o le añadía una orden la dejaba cerrada con trabajo sin aprobar.
-- Gestionar la incidencia bloquea también sus órdenes, y vincular una orden espera a la incidencia.
create or replace function public.incidencia_para_gestionar(p_incidencia uuid) returns public.incidencias
language plpgsql security definer set search_path = public, pg_temp as $$
declare i incidencias;
begin
  select * into i from incidencias where id = p_incidencia for update;
  if not found or not gestiona_incidencias(i.workspace_id) then raise exception 'Incidencia no disponible' using errcode = '42501'; end if;
  perform 1 from work_orders where incidencia_id = i.id order by id for update;
  return i;
end $$;

create or replace function public.orden_incidencia_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'UPDATE' and new.incidencia_id is not distinct from old.incidencia_id then return new; end if;
  if tg_op = 'INSERT' and new.incidencia_id is null then return new; end if;
  perform 1 from incidencias where id = new.incidencia_id for share;
  if auth.uid() is not null and not gestiona_incidencias(new.workspace_id) then
    raise exception 'Solo quien gestiona incidencias puede vincular órdenes' using errcode = '42501';
  elsif exists (select 1 from incidencias where id = new.incidencia_id and estado in ('cerrada', 'anulada')) then
    raise exception 'La incidencia ya está terminada' using errcode = '23514';
  end if;
  return new;
end $$;
