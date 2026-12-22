-- MR-022. Zonas con infraestructura en servicio cuyo plazo no está claro: sin regla, en conflicto o sin versión publicada.
-- Además de la zona donde se asignó la infraestructura se miran las que contiene y tienen regla propia o están agrupadas:
-- en las demás el resultado es el mismo que en su superior. Se ejecuta con los permisos de quien llama.
create function public.sla_cobertura(p_workspace uuid)
returns table (zona_id uuid, tipo_id uuid, estado text, prioridades text[])
language sql stable set search_path = public, pg_temp as $$
  with recursive ambito as (
    select z.id, i.tipo_id, true as directa from zona_infraestructuras i join zonas z on z.id = i.zona_id and z.activa
    where i.workspace_id = p_workspace
      and daterange(i.vigente_desde, i.vigente_hasta, '[]') @> (now() at time zone (select timezone from workspaces where id = p_workspace))::date
    union select z.id, a.tipo_id, false from zonas z join ambito a on z.superior_id = a.id where z.activa
  ), lugares as (
    select distinct a.id, a.tipo_id from ambito a where a.directa
      or exists (select 1 from sla_asignaciones r where r.zona_id = a.id)
      or exists (select 1 from zona_agrupaciones g where g.zona_id = a.id)
  )
  select l.id, l.tipo_id, r.estado, array_agg(p.prioridad order by p.orden)
  from lugares l
  cross join unnest(array['urgent', 'high', 'normal', 'low']) with ordinality p(prioridad, orden)
  cross join lateral sla_resolver(p_workspace, l.id, l.tipo_id, p.prioridad) r
  where r.estado <> 'ok' group by l.id, l.tipo_id, r.estado
$$;
revoke all on function public.sla_cobertura(uuid) from public, anon;
grant execute on function public.sla_cobertura(uuid) to authenticated, service_role;
