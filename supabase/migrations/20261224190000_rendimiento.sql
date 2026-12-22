-- MR-046. Las mismas reglas de lectura, calculadas una vez por consulta y no en cada fila.
-- Con 15.000 órdenes, la lista de terminadas pasaba de 3 segundos. Quien no es miembro nunca tenía permiso: basta mirar sus empresas.
create function public.empresas_con(p_modulo text, p_nivel text) returns setof uuid language sql stable security definer set search_path = public, pg_temp as $$
  select workspace_id from workspace_members where user_id = auth.uid() and has_workspace_module_permission(workspace_id, p_modulo, p_nivel) $$;
create function public.empresas_externas() returns setof uuid language sql stable security definer set search_path = public, pg_temp as $$
  select workspace_id from workspace_members where user_id = auth.uid() and is_external_portal_user(workspace_id) $$;
create function public.empresas_solo_asignado() returns setof uuid language sql stable security definer set search_path = public, pg_temp as $$
  select workspace_id from workspace_members where user_id = auth.uid() and solo_trabajo_asignado(workspace_id) $$;
create function public.mis_cuadrillas() returns setof uuid language sql stable security definer set search_path = public, pg_temp as $$
  select cuadrilla_id from cuadrilla_miembros where user_id = auth.uid() $$;
create function public.mis_incidencias() returns setof uuid language sql stable security definer set search_path = public, pg_temp as $$
  select incidencia_id from work_orders where incidencia_id is not null and (assigned_to = auth.uid() or cuadrilla_id in (select mis_cuadrillas())) $$;
do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('empresas_con', 'empresas_externas', 'empresas_solo_asignado', 'mis_cuadrillas', 'mis_incidencias') loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
end $$;

alter policy mr_lectura on public.work_orders using (workspace_id in (select public.empresas_con('work_orders', 'read')));
alter policy mr_asignado on public.work_orders using (workspace_id not in (select public.empresas_solo_asignado())
  or assigned_to = (select auth.uid()) or cuadrilla_id in (select public.mis_cuadrillas()));
alter policy work_orders_select on public.work_orders using (workspace_id in (select public.empresas_con('projects', 'read'))
  and (workspace_id not in (select public.empresas_externas()) or vendor_id in (select public.current_portal_vendor_ids(work_orders.workspace_id))
    or vendor_id in (select vc.vendor_id from public.vendor_contacts vc where vc.is_active and lower(trim(coalesce(vc.email, ''))) = lower(trim(coalesce(auth.jwt() ->> 'email', ''))))));
alter policy lectura on public.incidencias using (workspace_id in (select public.empresas_con('work_orders', 'read')) and workspace_id not in (select public.empresas_externas())
  and (workspace_id not in (select public.empresas_solo_asignado()) or id in (select public.mis_incidencias())));
alter policy lectura on public.incidencia_plazos using (workspace_id in (select public.empresas_con('work_orders', 'read')) and workspace_id not in (select public.empresas_externas())
  and (workspace_id not in (select public.empresas_solo_asignado()) or incidencia_id in (select public.mis_incidencias())));
alter policy lectura on public.activos_red using (workspace_id in (select public.empresas_con('projects', 'read')) and workspace_id not in (select public.empresas_externas()));
alter policy lectura on public.orden_notas using (workspace_id not in (select public.empresas_externas()) and exists (select 1 from public.work_orders w where w.id = work_order_id));
alter policy lectura on public.orden_fichas using (workspace_id not in (select public.empresas_externas()) and exists (select 1 from public.work_orders w where w.id = work_order_id));
alter policy lectura on public.visitas_preventivas using (workspace_id not in (select public.empresas_externas()) and exists (select 1 from public.work_orders w where w.id = work_order_id));
alter policy lectura on public.tickets using (workspace_id in (select public.empresas_con('work_orders', 'read'))
  and workspace_id not in (select public.empresas_solo_asignado()) and workspace_id not in (select public.empresas_externas()));
