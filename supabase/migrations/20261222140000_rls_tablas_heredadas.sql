-- Dos tablas heredadas no tenían RLS: cualquier usuario autenticado podía leerlas y modificarlas.

ALTER TABLE public.notification_types ENABLE ROW LEVEL SECURITY;
CREATE POLICY notification_types_lectura ON public.notification_types
  FOR SELECT TO authenticated USING (true);

ALTER TABLE public.workspace_member_capacity_exceptions ENABLE ROW LEVEL SECURITY;
CREATE POLICY capacidad_lectura_personal ON public.workspace_member_capacity_exceptions
  FOR SELECT TO authenticated
  USING (public.is_workspace_member(workspace_id) AND NOT public.is_external_portal_user(workspace_id));
CREATE POLICY capacidad_gestion ON public.workspace_member_capacity_exceptions
  FOR ALL TO authenticated
  USING (public.is_pm_or_admin(workspace_id))
  WITH CHECK (public.is_pm_or_admin(workspace_id));
