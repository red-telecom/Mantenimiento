-- MR-045. Informes de trabajos, material, saldos, calidad y auditoría. Se ejecuta con los permisos de quien pregunta: cada
-- persona ve solo lo que ya puede ver. Sin precios ni reglas económicas. Cada fila lleva los identificadores de su origen.
create function public.informe(p_workspace uuid, p_informe text, p_desde date, p_hasta date, p_contrata uuid default null, p_zona uuid default null)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare tz text; desde_ timestamptz; hasta_ timestamptz; zonas_ uuid[] := case when p_zona is not null then array(select zonas_incluidas(p_zona)) end; r jsonb;
begin
  if not coalesce(permiso_interno(p_workspace, 'reports', 'read'), false)
      or p_informe in ('materiales', 'saldos') and not coalesce(permiso_interno(p_workspace, 'inventory', 'read'), false)
      or p_informe in ('trabajos', 'materiales', 'calidad') and not coalesce(permiso_interno(p_workspace, 'work_orders', 'read'), false)
      or p_informe = 'auditoria' and not coalesce(permiso_interno(p_workspace, 'settings', 'read'), false) then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 366 then raise exception 'El periodo va de 1 a 367 días' using errcode = '23514'; end if;
  select coalesce(timezone, 'Europe/Madrid') into tz from workspaces where id = p_workspace;
  desde_ := p_desde::timestamp at time zone tz; hasta_ := (p_hasta + 1)::timestamp at time zone tz;

  if p_informe in ('trabajos', 'calidad') then
    with ot as (
      select w.id as orden_id, w.number as orden, w.title as titulo, w.status as estado, w.vendor_id, w.cuadrilla_id, w.zona_id, w.tipo_id,
        w.created_at as creada, w.completed_at as terminada, i.id as incidencia_id, i.numero as incidencia, t.id_externo as ticket
      from work_orders w left join incidencias i on i.id = w.incidencia_id left join tickets t on t.id = i.ticket_id
      where w.workspace_id = p_workspace and (p_contrata is null or w.vendor_id = p_contrata) and (zonas_ is null or w.zona_id = any (zonas_))
        and (w.created_at >= desde_ and w.created_at < hasta_ or w.completed_at >= desde_ and w.completed_at < hasta_ or w.scheduled_start >= desde_ and w.scheduled_start < hasta_)
    ), faltas as (
      select orden_id, 'Terminada sin notas ni fotos de campo' as problema from ot where estado = 'completed'
        and not exists (select 1 from orden_notas n where n.work_order_id = ot.orden_id)
        and not exists (select 1 from storage.objects f where f.bucket_id = 'ordenes' and f.name like p_workspace || '/' || ot.orden_id || '/%')
      union all select ot.orden_id, 'Ficha sin entregar: ' || f.nombre from ot join orden_fichas f on f.work_order_id = ot.orden_id where ot.estado = 'completed' and f.estado <> 'entregada'
      union all select ot.orden_id, 'Ficha devuelta: ' || f.nombre || coalesce(' (' || h.motivo || ')', '')
        from ot join orden_fichas f on f.work_order_id = ot.orden_id join orden_ficha_historial h on h.orden_ficha_id = f.id and h.accion = 'devuelta'
      union all select orden_id, 'Material entregado sin consumo ni devolución' from ot where estado = 'completed'
        and exists (select 1 from inventory_stock_movements s where s.work_order_id = ot.orden_id and s.movement_type = 'entrega')
        and not exists (select 1 from inventory_stock_movements s where s.work_order_id = ot.orden_id and s.movement_type in ('consumo', 'devolucion')
          and not exists (select 1 from inventory_stock_movements x where x.anula_id = s.id))
      union all select ot.orden_id, 'Consumo anulado: ' || s.notes from ot join inventory_stock_movements s on s.work_order_id = ot.orden_id and s.movement_type = 'anula_consumo'
    )
    select case p_informe
      when 'trabajos' then (select jsonb_agg(to_jsonb(ot) order by ot.creada desc, ot.orden) from ot)
      else (select jsonb_agg(to_jsonb(ot) || jsonb_build_object('problema', f.problema) order by ot.orden, f.problema) from faltas f join ot using (orden_id) where ot.estado <> 'cancelled')
    end into r;

  elsif p_informe = 'materiales' then
    -- Se eligen las órdenes con movimientos en el periodo y se suman todos los suyos: cortar por fechas inventaría diferencias.
    -- Lo que no está vinculado a una orden sale aparte, solo con lo del periodo.
    with mov as (
      select s.*, case when exists (select 1 from inventory_stock_movements x where x.anula_id = s.id) or s.anula_id is not null then 0 else s.quantity end as vale
      from inventory_stock_movements s where s.workspace_id = p_workspace and s.movement_type in ('entrega', 'devolucion', 'consumo', 'anula_consumo')
        and (p_contrata is null or s.vendor_id = p_contrata)
        and (s.work_order_id in (select work_order_id from inventory_stock_movements where workspace_id = p_workspace and occurred_at >= desde_ and occurred_at < hasta_)
          or s.work_order_id is null and s.occurred_at >= desde_ and s.occurred_at < hasta_)
    ), suma as (
      select work_order_id, inventory_item_id, vendor_id,
        coalesce(sum(vale) filter (where movement_type = 'entrega'), 0) as entregado,
        coalesce(sum(vale) filter (where movement_type = 'devolucion'), 0) as devuelto,
        coalesce(sum(vale) filter (where movement_type = 'consumo' and origen = 'fibraport'), 0) as consumido,
        coalesce(sum(vale) filter (where movement_type = 'consumo' and origen = 'contrata'), 0) as consumido_contrata
      from mov group by 1, 2, 3
    )
    select jsonb_agg(jsonb_build_object('orden_id', w.id, 'orden', w.number, 'estado', w.status, 'incidencia_id', i.id, 'incidencia', i.numero, 'ticket', t.id_externo,
        'vendor_id', s.vendor_id, 'zona_id', w.zona_id, 'tipo_id', w.tipo_id, 'articulo', a.name, 'unidad', a.unit_of_measure,
        'entregado', s.entregado, 'devuelto', s.devuelto, 'consumido', s.consumido, 'consumido_contrata', s.consumido_contrata,
        'diferencia', s.entregado - s.devuelto - s.consumido,
        'aviso', case when w.id is null then 'Sin orden de trabajo'
          when s.entregado - s.devuelto - s.consumido < 0 then 'Gastado de entregas no vinculadas a la orden'
          when s.entregado - s.devuelto - s.consumido > 0 and w.status = 'completed' then 'Falta consumo o devolución' end)
      order by w.number nulls last, a.name) into r
    from suma s join inventory_items a on a.id = s.inventory_item_id left join work_orders w on w.id = s.work_order_id
      left join incidencias i on i.id = w.incidencia_id left join tickets t on t.id = i.ticket_id
    where (zonas_ is null or w.zona_id = any (zonas_)) and s.entregado + s.devuelto + s.consumido + s.consumido_contrata > 0;

  elsif p_informe = 'saldos' then
    select jsonb_agg(jsonb_build_object('vendor_id', s.vendor_id, 'cuadrilla_id', s.cuadrilla_id, 'articulo', a.name, 'unidad', a.unit_of_measure,
        'entregado', s.entregado, 'devuelto', s.devuelto, 'consumido', s.consumido, 'saldo', s.cantidad) order by a.name, s.vendor_id, s.cuadrilla_id) into r
    from material_saldos s join inventory_items a on a.id = s.inventory_item_id
    where s.workspace_id = p_workspace and (p_contrata is null or s.vendor_id = p_contrata);

  elsif p_informe = 'auditoria' then
    select jsonb_agg(to_jsonb(x) order by x.momento desc) into r from (
      select created_at as momento, actor_user_id as autor_id, target_type as objeto, event_type as accion, target_id, before_data as antes, after_data as despues,
        null::uuid as orden_id
      from settings_audit_events where workspace_id = p_workspace and created_at >= desde_ and created_at < hasta_
      union all
      select occurred_at, created_by, 'consumo de material', 'anulacion', anula_id::text, null, jsonb_build_object('motivo', notes, 'cantidad', quantity), work_order_id
      from inventory_stock_movements where workspace_id = p_workspace and movement_type = 'anula_consumo' and occurred_at >= desde_ and occurred_at < hasta_
    ) x;
  else raise exception 'Informe desconocido' using errcode = '23514';
  end if;
  return coalesce(r, '[]');
end $$;
revoke all on function public.informe(uuid, text, date, date, uuid, uuid) from public, anon, authenticated;
grant execute on function public.informe(uuid, text, date, date, uuid, uuid) to authenticated, service_role;
