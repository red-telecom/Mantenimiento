-- MR-044. Evolución para el panel de mando: entradas, restablecidas y pendientes por tramo, y las cifras del periodo junto a las del anterior.
-- Se ejecuta con los permisos de quien pregunta: cada persona cuenta solo lo que puede ver.
create function public.centro_tendencia(p_workspace uuid, p_zona uuid default null, p_tipo uuid default null, p_dias int default 30)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare
  zonas_ uuid[] := case when p_zona is not null then array(select zonas_incluidas(p_zona)) end;
  tipos_ uuid[] := case when p_tipo is not null then array(select id from tipos_infraestructura where id = p_tipo or superior_id = p_tipo) end;
  tz text; hoy date; primero date;
  unidad text := case when p_dias <= 31 then 'day' when p_dias <= 120 then 'week' else 'month' end;
begin
  if p_dias is null or p_dias not between 1 and 366 then raise exception 'El periodo va de 1 a 366 días' using errcode = '23514'; end if;
  if not coalesce(has_workspace_module_permission(p_workspace, 'work_orders', 'read'), false) or is_external_portal_user(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  select coalesce(timezone, 'Europe/Madrid') into tz from workspaces where id = p_workspace;
  hoy := (now() at time zone tz)::date;
  primero := hoy - p_dias + 1;
  return (
  with inc as (
    select i.id, i.inicio_en, p.cumplido_en as fin
    from incidencias i left join incidencia_plazos p on p.incidencia_id = i.id and p.objetivo = 'restablecimiento'
    where i.workspace_id = p_workspace and i.estado <> 'anulada' and (zonas_ is null or i.zona_id = any (zonas_)) and (tipos_ is null or i.tipo_id = any (tipos_))
  ), tramos as ( -- el primero y el último pueden ser parciales: solo cuentan los días del periodo
    select greatest(d::date, primero) as dia, greatest(d::date, primero)::timestamp at time zone tz as desde, least((d + ('1 ' || unidad)::interval)::date, hoy + 1)::timestamp at time zone tz as hasta
    from generate_series(date_trunc(unidad, primero::timestamp), hoy::timestamp, ('1 ' || unidad)::interval) d
  ), periodos as (
    select 'ahora' as cual, primero::timestamp at time zone tz as desde, now() as hasta
    union all select 'antes', (primero - p_dias)::timestamp at time zone tz, primero::timestamp at time zone tz
  )
  select jsonb_build_object('unidad', unidad,
    'tramos', (select jsonb_agg(jsonb_build_object('dia', t.dia,
        'entradas', (select count(*) from inc where inicio_en >= t.desde and inicio_en < t.hasta),
        'restablecidas', (select count(*) from inc where fin >= t.desde and fin < t.hasta),
        'pendientes', (select count(*) from inc where inicio_en < t.hasta and (fin is null or fin >= t.hasta))) order by t.dia) from tramos t),
    'periodos', (select jsonb_object_agg(x.cual, jsonb_build_object(
        'pendientes', (select count(*) from inc where inicio_en < x.hasta and (fin is null or fin >= x.hasta)),
        'restablecer_minutos', (select round(percentile_cont(0.5) within group (order by extract(epoch from fin - inicio_en) / 60)) from inc where inicio_en >= x.desde and inicio_en < x.hasta and fin is not null),
        'medidos', m.medidos, 'a_tiempo', m.a_tiempo)) from periodos x
      cross join lateral (select count(*) as medidos, count(*) filter (where p.cumplido_en <= p.vence_en) as a_tiempo
        from inc join incidencia_plazos p on p.incidencia_id = inc.id
        where inc.inicio_en >= x.desde and inc.inicio_en < x.hasta and p.minutos is not null and p.vence_en is not null and (p.cumplido_en is not null or p.vence_en < now())) m)
  ));
end $$;
revoke all on function public.centro_tendencia(uuid, uuid, uuid, int) from public, anon, authenticated;
grant execute on function public.centro_tendencia(uuid, uuid, uuid, int) to authenticated;
