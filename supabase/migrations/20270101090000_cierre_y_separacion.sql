-- Decisiones del responsable (2026-12-26): una incidencia solo se cierra con sus partes aprobados en oficina, y quien ejecutó un trabajo no lo
-- aprueba, salvo un administrador. Ejecutó quien la tiene asignada (persona o cuadrilla), quien la dio por terminada y quien rellenó un parte o ficha antes de terminarla.
-- El material de una orden aprobada sigue admitiendo consumos y devoluciones: no se toca.
create function public.orden_ejecutada_por(p_orden uuid, p_persona uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from work_orders o where o.id = p_orden and (o.assigned_to = p_persona
      or o.completed_by = p_persona
      or exists (select 1 from cuadrilla_miembros m where m.cuadrilla_id = o.cuadrilla_id and m.user_id = p_persona)
      or exists (select 1 from orden_fichas f join orden_ficha_historial h on h.orden_ficha_id = f.id
        where f.work_order_id = o.id and h.autor_id = p_persona and h.accion in ('borrador', 'entregada')
          -- Lo que corrige la oficina llega después de terminar y no la convierte en ejecutora.
          and h.momento <= coalesce((select max(r.momento) from orden_revision_historial r where r.work_order_id = o.id and r.accion = 'recibida'), o.completed_at))))
    or p_persona = (select r.autor_id from orden_revision_historial r where r.work_order_id = p_orden and r.accion = 'recibida' order by r.id desc limit 1) $$;
revoke all on function public.orden_ejecutada_por(uuid, uuid) from public, anon, authenticated;

create or replace function public.revision_aprobar(p_orden uuid, p_visto timestamptz) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones := revision_para_gestionar(p_orden);
begin
  if x.estado <> 'pendiente' then raise exception 'Solo se aprueba una orden pendiente de revisión' using errcode = '23514';
  elsif orden_ejecutada_por(p_orden, auth.uid())
      and not exists (select 1 from workspace_members where workspace_id = x.workspace_id and user_id = auth.uid() and role in ('admin', 'master_admin')) then raise exception 'Has participado en este trabajo: tiene que aprobarlo otra persona' using errcode = '23514';
  elsif x.actualizada_en is distinct from p_visto then raise exception 'La orden ha cambiado desde que la leíste. Actualiza y revísala de nuevo' using errcode = '23514';
  elsif not exists (select 1 from work_orders where id = p_orden and status = 'completed') then raise exception 'La orden no está terminada' using errcode = '23514';
  elsif exists (select 1 from orden_fichas where work_order_id = p_orden and estado <> 'entregada' and (obligatoria or motivo_devolucion is not null)) then
    raise exception 'Quedan partes o fichas sin entregar' using errcode = '23514';
  end if;
  update orden_revisiones set estado = 'aprobada', motivo = null, actualizada_en = clock_timestamp() where work_order_id = p_orden;
  perform revision_anotar(p_orden, 'aprobada');
end $$;

create or replace function public.incidencia_cambiar_estado(p_incidencia uuid, p_estado text, p_motivo text default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare i incidencias := incidencia_para_gestionar(p_incidencia); motivo text := nullif(btrim(p_motivo), '');
begin
  if not (p_estado = any (case i.estado
      when 'abierta' then array['en_curso', 'en_pausa', 'restablecida', 'anulada']
      when 'en_curso' then array['en_pausa', 'restablecida', 'anulada']
      when 'en_pausa' then array['en_curso', 'restablecida', 'anulada']
      when 'restablecida' then array['en_curso', 'cerrada']
      when 'cerrada' then array['en_curso']
      else '{}'::text[] end)) then
    raise exception 'Una incidencia en este estado no admite ese cambio' using errcode = '23514';
  end if;
  if motivo is null and (p_estado in ('en_pausa', 'anulada') or i.estado in ('restablecida', 'cerrada') and p_estado = 'en_curso') then
    raise exception 'Indica el motivo' using errcode = '23514';
  end if;
  if p_estado in ('cerrada', 'anulada') and exists (select 1 from work_orders where incidencia_id = i.id and status not in ('completed', 'cancelled')) then
    raise exception 'Quedan órdenes de trabajo sin terminar' using errcode = '23514';
  end if;
  if p_estado = 'cerrada' and exists (select 1 from work_orders o where o.incidencia_id = i.id and o.status = 'completed'
      and not exists (select 1 from orden_revisiones r where r.work_order_id = o.id and r.estado = 'aprobada')) then
    raise exception 'Quedan partes sin aprobar en la revisión de oficina' using errcode = '23514';
  end if;
  update incidencia_pausas set hasta = now() where incidencia_id = i.id and hasta is null;
  if p_estado = 'en_pausa' then
    insert into incidencia_pausas(workspace_id, incidencia_id, motivo) values (i.workspace_id, i.id, motivo);
  end if;
  if p_estado = 'restablecida' then
    insert into incidencia_plazos(workspace_id, incidencia_id, objetivo, cumplido_en) values (i.workspace_id, i.id, 'restablecimiento', now())
    on conflict (incidencia_id, objetivo) do update set cumplido_en = coalesce(incidencia_plazos.cumplido_en, now());
  elsif i.estado in ('restablecida', 'cerrada') and p_estado = 'en_curso' then
    -- Reabrir no reinicia el reloj: vuelve a contar el plazo original.
    update incidencia_plazos set cumplido_en = null where incidencia_id = i.id and objetivo in ('restablecimiento', 'definitivo');
  end if;
  perform incidencia_recalcular(i.id);
  update incidencias set estado = p_estado where id = i.id;
  insert into incidencia_eventos(workspace_id, incidencia_id, suceso, detalle)
  values (i.workspace_id, i.id, 'estado', jsonb_strip_nulls(jsonb_build_object('antes', i.estado, 'despues', p_estado, 'motivo', motivo)));
end $$;

-- Para que el cierre no se esquive: una orden terminada y sin aprobar no se saca de su incidencia, ni se reabre la revisión de una incidencia cerrada.
create function public.orden_incidencia_retenida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  -- Si la incidencia ya no existe es que se está borrando en cascada.
  if exists (select 1 from incidencias where id = old.incidencia_id)
      and not exists (select 1 from orden_revisiones where work_order_id = old.id and estado = 'aprobada') then
    raise exception 'Aprueba el parte antes de sacar la orden de su incidencia' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function public.orden_incidencia_retenida() from public, anon, authenticated;
create trigger incidencia_retenida before update of incidencia_id on public.work_orders for each row
  when (old.status = 'completed' and old.incidencia_id is not null and new.incidencia_id is distinct from old.incidencia_id)
  execute function public.orden_incidencia_retenida();

create or replace function public.revision_reabrir(p_orden uuid, p_motivo text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones := revision_para_gestionar(p_orden); motivo_ text := nullif(btrim(p_motivo), '');
begin
  if x.estado <> 'aprobada' then raise exception 'La orden no está aprobada' using errcode = '23514';
  elsif motivo_ is null then raise exception 'Indica el motivo' using errcode = '23514';
  elsif exists (select 1 from work_orders o join incidencias i on i.id = o.incidencia_id where o.id = p_orden and i.estado = 'cerrada') then
    raise exception 'La incidencia está cerrada. Reábrela primero' using errcode = '23514';
  end if;
  update orden_revisiones set estado = 'pendiente', motivo = motivo_, actualizada_en = clock_timestamp() where work_order_id = p_orden;
  perform revision_anotar(p_orden, 'reabierta', motivo_);
end $$;
