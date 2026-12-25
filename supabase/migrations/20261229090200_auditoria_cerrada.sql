-- La política heredada (040) dejaba a cualquier miembro escribir en el historial de auditoría lo que quisiera.
-- Desde la aplicación solo se anota lo que ella misma hace, y solo quien puede hacerlo. Los disparadores y las funciones
-- del servidor no pasan por esta política.
drop policy settings_audit_events_insert on public.settings_audit_events;
create policy settings_audit_events_insert on public.settings_audit_events for insert to authenticated with check (
  actor_user_id = (select auth.uid()) and not public.is_external_portal_user(workspace_id) and (
    target_type = 'workspace' and public.has_workspace_module_permission(workspace_id, 'settings', 'write')
    or target_type in ('workspace_member', 'role_template') and public.is_workspace_admin(workspace_id)));
