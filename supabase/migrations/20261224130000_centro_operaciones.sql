-- MR-044. Centro de operaciones: qué hay abierto, qué corre prisa y cómo se cumplen los plazos.
-- Las dos funciones se ejecutan con los permisos de quien pregunta: cada persona cuenta solo lo que puede ver.

-- La zona, todo lo que contiene y, si es operativa, lo que agrupa.
create function public.zonas_incluidas(p_zona uuid) returns setof uuid language sql stable set search_path = public, pg_temp as $$
  with recursive d as (select p_zona as id union select zona_id from zona_agrupaciones where operativa_id = p_zona
    union select z.id from zonas z join d on z.superior_id = d.id) select id from d $$;

create function public.centro_operaciones(p_workspace uuid, p_zona uuid default null, p_tipo uuid default null, p_dias int default 30)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  zonas_ uuid[] := case when p_zona is not null then array(select zonas_incluidas(p_zona)) end;
  -- un tipo incluye sus subtipos
  tipos_ uuid[] := case when p_tipo is not null then array(select id from tipos_infraestructura where id = p_tipo or superior_id = p_tipo) end;
  tz text; hoy date; desde timestamptz := now() - make_interval(days => p_dias);
begin
  if p_dias is null or p_dias not between 1 and 366 then raise exception 'El periodo va de 1 a 366 días' using errcode = '23514'; end if;
  if not coalesce(has_workspace_module_permission(p_workspace, 'work_orders', 'read'), false) or is_external_portal_user(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  select timezone into tz from workspaces where id = p_workspace;
  hoy := (now() at time zone coalesce(tz, 'Europe/Madrid'))::date;
  return (
  with inc as (
    select i.*, pr.vence_en, pr.objetivo,
      case when i.estado = 'en_pausa' then 'en_pausa'
        when i.sla_estado is distinct from 'ok' then 'sin_plazo' -- nunca se cuenta como si fuera bien
        when pr.vence_en is null then 'al_dia'
        when pr.vence_en < now() then 'vencida' when pr.vence_en < now() + interval '1 hour' then 'una_hora'
        when pr.vence_en < now() + interval '4 hours' then 'cuatro_horas' when pr.vence_en < now() + interval '24 hours' then 'un_dia' else 'mas' end as plazo
    from incidencias i
    left join lateral (select p.vence_en, p.objetivo from incidencia_plazos p where p.incidencia_id = i.id and p.cumplido_en is null and p.vence_en is not null order by p.vence_en limit 1) pr on true
    where i.workspace_id = p_workspace and i.estado not in ('cerrada', 'anulada') and (zonas_ is null or i.zona_id = any (zonas_)) and (tipos_ is null or i.tipo_id = any (tipos_))
  ), ot as (
    select w.*, exists (select 1 from orden_asignaciones a where a.work_order_id = w.id and a.estado = 'pendiente') as sin_responder
    from work_orders w where w.workspace_id = p_workspace and w.status in ('draft', 'issued', 'in_progress', 'on_hold')
      and (zonas_ is null or w.zona_id = any (zonas_)) and (tipos_ is null or w.tipo_id = any (tipos_))
  ), medidos as ( -- plazos de las incidencias abiertas en el periodo que ya se pueden juzgar: hechos o vencidos
    select p.objetivo, p.cumplido_en is not null and p.cumplido_en <= p.vence_en as a_tiempo
    from incidencia_plazos p join incidencias i on i.id = p.incidencia_id
    where i.workspace_id = p_workspace and i.inicio_en >= desde and i.estado <> 'anulada' and p.minutos is not null and p.vence_en is not null
      and (p.cumplido_en is not null or p.vence_en < now()) and (zonas_ is null or i.zona_id = any (zonas_)) and (tipos_ is null or i.tipo_id = any (tipos_))
  )
  select jsonb_build_object(
    'calculado_en', now(), 'desde', desde,
    'plazos', (select coalesce(jsonb_object_agg(plazo, n), '{}') from (select plazo, count(*) n from inc group by 1) x),
    'estados', (select coalesce(jsonb_object_agg(estado, n), '{}') from (select estado, count(*) n from inc group by 1) x),
    'prioridades', (select coalesce(jsonb_object_agg(prioridad, n), '{}') from (select prioridad, count(*) n from inc group by 1) x),
    'zonas', (select coalesce(jsonb_agg(jsonb_build_object('zona_id', zona_id, 'abiertas', n, 'vencidas', v) order by v desc, n desc), '[]') from (select zona_id, count(*) n, count(*) filter (where plazo = 'vencida') v from inc group by 1) x),
    'atencion', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from (select id, numero, titulo, estado, prioridad, zona_id, tipo_id, responsable_id, sla_estado, plazo, objetivo, vence_en, inicio_en from inc
        order by array_position(array['vencida', 'una_hora', 'cuatro_horas', 'sin_plazo', 'un_dia', 'mas', 'al_dia', 'en_pausa'], plazo), vence_en, inicio_en limit 500) x),
    'ordenes', (select jsonb_build_object('abiertas', count(*), 'sin_asignar', count(*) filter (where num_nonnulls(assigned_to, vendor_id, cuadrilla_id) = 0),
        'sin_responder', count(*) filter (where sin_responder), 'en_curso', count(*) filter (where status = 'in_progress'), 'sin_planificar', count(*) filter (where scheduled_start is null),
        'retrasadas', count(*) filter (where scheduled_end < now())) from ot),
    'preventivo', (select jsonb_build_object('pendientes', count(*), 'vencidas', count(*) filter (where v.fecha < hoy)) from visitas_preventivas v join ot on ot.id = v.work_order_id),
    'cuadrillas', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'nombre', c.nombre, 'horas_dia', c.horas_dia,
        'ordenes', (select count(*) from ot where ot.cuadrilla_id = c.id and (ot.scheduled_start at time zone tz)::date = hoy),
        'horas', (select coalesce(sum(coalesce(ot.estimated_hours, extract(epoch from ot.scheduled_end - ot.scheduled_start) / 3600)), 0) from ot where ot.cuadrilla_id = c.id and (ot.scheduled_start at time zone tz)::date = hoy),
        'en_curso', (select min(ot.number) from ot where ot.cuadrilla_id = c.id and ot.status = 'in_progress'),
        'guardia', exists (select 1 from cuadrilla_disponibilidad d where d.cuadrilla_id = c.id and d.tipo = 'guardia' and now() between d.desde and d.hasta),
        'no_disponible', exists (select 1 from cuadrilla_disponibilidad d where d.cuadrilla_id = c.id and d.tipo = 'no_disponible' and now() between d.desde and d.hasta)) order by c.nombre), '[]')
        from cuadrillas c where c.workspace_id = p_workspace and c.activa),
    'cumplimiento', (select coalesce(jsonb_object_agg(objetivo, jsonb_build_object('medidos', n, 'a_tiempo', bien)), '{}') from (select objetivo, count(*) n, count(*) filter (where a_tiempo) bien from medidos group by 1) x),
    'restablecer_minutos', (select round(percentile_cont(0.5) within group (order by extract(epoch from p.cumplido_en - i.inicio_en) / 60)) from incidencia_plazos p join incidencias i on i.id = p.incidencia_id
        where p.objetivo = 'restablecimiento' and p.cumplido_en is not null and i.workspace_id = p_workspace and i.inicio_en >= desde and i.estado <> 'anulada' and (zonas_ is null or i.zona_id = any (zonas_)) and (tipos_ is null or i.tipo_id = any (tipos_))),
    'repetidas', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from (select r.codigo, r.nombre, count(*) as incidencias from incidencia_activos ia join incidencias i on i.id = ia.incidencia_id join activos_red r on r.id = ia.activo_id
        where i.workspace_id = p_workspace and i.inicio_en >= desde and i.estado <> 'anulada' and (zonas_ is null or i.zona_id = any (zonas_)) and (tipos_ is null or i.tipo_id = any (tipos_)) group by 1, 2 having count(*) > 1 order by 3 desc, 1 limit 10) x)
  ));
end $$;
revoke all on function public.zonas_incluidas(uuid), public.centro_operaciones(uuid, uuid, uuid, int) from public, anon, authenticated;
grant execute on function public.zonas_incluidas(uuid), public.centro_operaciones(uuid, uuid, uuid, int) to authenticated;
