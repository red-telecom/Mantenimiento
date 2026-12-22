-- MR-009. Matriz de roles y permisos aplicada en la base de datos.
-- El modelo heredado daba escritura a cualquier miembro en almacén, órdenes de trabajo, subcontratas,
-- inspecciones y otras tablas. Aquí se añaden políticas RESTRICTIVE: se suman a las existentes, nunca abren acceso.

-- 1. Nadie puede nombrarse administrador de un espacio ajeno ------------------------------------------------
drop policy if exists workspace_members_insert on public.workspace_members;
create policy workspace_members_insert on public.workspace_members for insert to authenticated
with check (
  public.is_workspace_admin(workspace_id)
  or (user_id = (select auth.uid())
      and exists (select 1 from public.workspaces w where w.id = workspace_id and w.owner_id = (select auth.uid())))
);

-- Operador único: crea espacios quien ya administra uno, o el primer usuario de una instalación vacía.
create or replace function public.limitar_creacion_de_espacios() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then return new; end if;
  if new.owner_id is distinct from auth.uid() then
    raise exception 'El propietario del espacio debe ser quien lo crea' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('limitar_creacion_de_espacios'));
  if exists (select 1 from workspaces)
     and not exists (select 1 from workspace_members m where m.user_id = auth.uid() and is_workspace_admin(m.workspace_id)) then
    raise exception 'Solo un administrador puede crear espacios de trabajo' using errcode = '42501';
  end if;
  return new;
end $$;
create trigger limitar_creacion_de_espacios before insert on public.workspaces
for each row execute function public.limitar_creacion_de_espacios();

-- 2. Roles del sistema --------------------------------------------------------------------------------------
-- «role» solo se rellena en la plantilla principal de cada rol heredado: la aplicación busca por ese valor.
create or replace function public.seed_default_workspace_role_templates(p_workspace_id uuid, p_created_by uuid default null)
returns void language plpgsql set search_path = public, pg_temp as $$
begin
  insert into public.workspace_role_templates
    (workspace_id, name, role, module_permissions, is_system, is_admin, default_interface_mode, description, created_by)
  select p_workspace_id, r.nombre, r.rol,
         (select jsonb_object_agg(m.modulo, case m.niveles[r.columna] when 'E' then 'write' when 'L' then 'read' else 'none' end)
          from (values
            --                        administración coordinación oficina almacén técnico contrata cliente auditor
            ('projects',          array['E','E','L','L','L','-','L','L']),
            ('properties',        array['E','E','E','L','L','-','L','L']),
            ('tasks',             array['E','E','E','L','E','-','-','L']),
            ('work_orders',       array['E','E','E','L','E','-','-','L']),
            ('field_reports',     array['E','E','E','L','E','-','-','L']),
            ('time_tracking',     array['E','E','L','E','E','-','-','L']),
            ('inventory',         array['E','L','L','E','L','-','-','L']),
            ('assets',            array['E','E','L','E','L','-','-','L']),
            ('documents',         array['E','E','E','L','L','L','L','L']),
            ('customers',         array['E','E','E','-','-','-','L','L']),
            ('vendors',           array['E','E','E','L','-','L','-','L']),
            ('team',              array['E','E','L','L','L','-','-','L']),
            ('reports',           array['E','E','E','L','-','-','-','L']),
            ('budget',            array['E','L','E','-','-','-','-','L']),
            ('vendor_bills',      array['E','L','E','-','-','L','-','L']),
            ('settings',          array['E','L','-','-','-','-','-','L']),
            ('estimating',        array['E','-','-','-','-','-','-','L']),
            ('customer_invoices', array['E','-','-','-','-','-','L','L']),
            ('change_orders',     array['E','-','-','-','-','-','L','L']),
            ('bid_requests',      array['E','-','-','-','-','-','-','L'])
          ) m(modulo, niveles)),
         true, r.admin, r.modo, r.descripcion, p_created_by
  from (values
    ('Administrador principal', 'master_admin',     1, true,  'manager', 'Acceso completo, incluida la gestión de usuarios.'),
    ('Administrador',           'admin',            1, true,  'manager', 'Acceso completo a todos los módulos.'),
    ('Coordinación',            'project_manager',  2, false, 'manager', 'Planifica, asigna y supervisa trabajos, técnicos y contratas.'),
    ('Oficina',                 null,               3, false, 'manager', 'Tramita tickets, órdenes, partes, documentación e informes.'),
    ('Almacén',                 null,               4, false, 'manager', 'Gestiona materiales, movimientos, equipos y vehículos.'),
    ('Técnico',                 'field_technician', 5, false, 'field',   'Ejecuta el trabajo que tiene asignado y registra partes.'),
    ('Contrata',                'vendor',           6, false, 'manager', 'Externo. Solo ve lo que se le ha asignado.'),
    ('Cliente',                 'client',           7, false, 'manager', 'Externo. Consulta de sus propios trabajos y documentos.'),
    ('Auditor',                 null,               8, false, 'manager', 'Consulta todo sin poder modificar nada.')
  ) r(nombre, rol, columna, admin, modo, descripcion)
  on conflict (workspace_id, name) do update
    set module_permissions = excluded.module_permissions, description = excluded.description,
        default_interface_mode = excluded.default_interface_mode, is_admin = excluded.is_admin, updated_at = now()
    where public.workspace_role_templates.is_system;
end $$;

-- Espacios ya creados: se renombran las plantillas del sistema para conservar sus miembros y se completan las nuevas.
update public.workspace_role_templates t set name = n.nuevo
from (values ('Master Admin','Administrador principal'), ('Admin','Administrador'), ('Project Manager','Coordinación'),
             ('Field Technician','Técnico'), ('Vendor','Contrata'), ('Customer','Cliente')) n(viejo, nuevo)
where t.is_system and t.name = n.viejo;
select public.seed_default_workspace_role_templates(id, owner_id) from public.workspaces;

-- 3. Quién solo trabaja sobre lo asignado -------------------------------------------------------------------
create or replace function public.solo_trabajo_asignado(p_workspace uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from workspace_members m left join workspace_role_templates t on t.id = m.role_template_id
    where m.workspace_id = p_workspace and m.user_id = auth.uid()
      and case when t.id is null then m.role::text else t.role end = 'field_technician'
      and not coalesce(t.is_admin, false))
$$;
create or replace function public.tarea_asignada(p_tarea uuid, p_asignado uuid, p_asignados text[]) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(p_asignado = auth.uid(), false) or coalesce(auth.uid()::text = any (p_asignados), false)
      or exists (select 1 from task_assignees a where a.task_id = p_tarea and a.user_id = auth.uid())
$$;

create policy mr_asignado on public.tasks as restrictive for all to authenticated
using (not public.solo_trabajo_asignado(workspace_id) or public.tarea_asignada(id, assigned_to, assigned_to_ids));
create policy mr_asignado on public.work_orders as restrictive for all to authenticated
using (not public.solo_trabajo_asignado(workspace_id) or assigned_to = (select auth.uid()));
create policy mr_baja_asignado on public.tasks as restrictive for delete to authenticated
using (not public.solo_trabajo_asignado(workspace_id));
-- Las tablas hijas siguen la visibilidad de su orden o tarea.
create policy mr_asignado on public.work_order_items as restrictive for all to authenticated
using (exists (select 1 from public.work_orders w where w.id = work_order_id));
create policy mr_asignado on public.work_order_signatures as restrictive for all to authenticated
using (exists (select 1 from public.work_orders w where w.id = work_order_id));
create policy mr_asignado on public.work_order_history as restrictive for all to authenticated
using (exists (select 1 from public.work_orders w where w.id = work_order_id));
create policy mr_asignado on public.task_comments as restrictive for all to authenticated
using (exists (select 1 from public.tasks t where t.id = task_id));

-- Horas: cada persona las suyas; las ajenas, quien ve informes (lectura) o gestiona equipo (cambios).
create policy mr_horas_lectura on public.time_entries as restrictive for select to authenticated
using (worker_id = (select auth.uid()) or public.has_workspace_module_permission(workspace_id, 'reports', 'read'));
create policy mr_horas_alta on public.time_entries as restrictive for insert to authenticated
with check ((worker_id = (select auth.uid()) and public.has_workspace_module_permission(workspace_id, 'time_tracking', 'write'))
            or public.has_workspace_module_permission(workspace_id, 'team', 'write'));
create policy mr_horas_cambio on public.time_entries as restrictive for update to authenticated
using ((worker_id = (select auth.uid()) and public.has_workspace_module_permission(workspace_id, 'time_tracking', 'write'))
       or public.has_workspace_module_permission(workspace_id, 'team', 'write'));
create policy mr_horas_baja on public.time_entries as restrictive for delete to authenticated
using ((worker_id = (select auth.uid()) and public.has_workspace_module_permission(workspace_id, 'time_tracking', 'write'))
       or public.has_workspace_module_permission(workspace_id, 'team', 'write'));

-- 4. Módulo exigido en cada tabla que solo pedía pertenencia ------------------------------------------------
do $$
declare r record;
begin
  for r in select * from (values
    -- tabla, módulo de lectura, módulo de escritura, módulo para borrar
    ('inventory_items','inventory','inventory','inventory'), ('inventory_suppliers','inventory','inventory','inventory'),
    ('inventory_purchase_orders','inventory','inventory','inventory'), ('inventory_purchase_order_lines','inventory','inventory','inventory'),
    ('inventory_stock_movements','inventory','inventory','inventory'),
    ('catalog_items','inventory','inventory','inventory'), ('catalog_bundle_components','inventory','inventory','inventory'),
    ('catalog_price_tiers','inventory','inventory','inventory'),
    ('assets','assets','assets','assets'), ('asset_categories','assets','assets','assets'), ('asset_events','assets','assets','assets'),
    ('maintenance_logs','assets','assets','assets'), ('equipment_rentals','assets','assets','assets'),
    ('vehicles','assets','assets','assets'), ('vehicle_expenses','assets','assets','assets'),
    ('work_orders','work_orders','work_orders','projects'), ('work_order_items','work_orders','work_orders','work_orders'),
    ('work_order_signatures','work_orders','work_orders','projects'), ('work_order_history','work_orders','work_orders','projects'),
    ('project_daily_logs','field_reports','field_reports','projects'),
    ('project_inspections','field_reports','field_reports','projects'), ('project_inspection_items','field_reports','field_reports','field_reports'),
    ('project_punch_lists','field_reports','field_reports','projects'), ('project_punch_list_items','field_reports','field_reports','field_reports'),
    ('field_form_submissions','field_reports','field_reports','projects'), ('field_form_templates','field_reports','projects','projects'),
    ('forms','field_reports','projects','projects'), ('form_submissions','field_reports','field_reports','projects'),
    ('project_templates','projects','projects','projects'), ('project_custom_field_values','projects','projects','projects'),
    ('project_warranties','projects','projects','projects'), ('project_warranty_claims','projects','projects','projects'),
    ('schedule_baselines','projects','projects','projects'),
    ('floorplan_generations','projects','projects','projects'), ('floorplan_scenes','projects','projects','projects'),
    ('spec_books','projects','projects','projects'), ('spec_sections','projects','projects','projects'),
    ('spec_items','projects','projects','projects'), ('spec_sheets','projects','projects','projects'), ('spec_signoffs','projects','projects','projects'),
    ('property_notes','properties','properties','properties'),
    ('task_group_templates','tasks','projects','projects'), ('workflow_templates','projects','projects','projects'),
    ('construction_plans','documents','documents','documents'),
    ('document_activity_log','documents','documents','documents'), ('document_numbering_config','documents','settings','settings'),
    ('document_counters','work_orders','work_orders','settings'), ('counters','work_orders','work_orders','settings'),
    ('budget_document_links','budget','budget','budget'), ('budget_templates','budget','budget','budget'),
    ('task_budget_items','budget','budget','budget'), ('cost_categories','budget','budget','budget'),
    ('customer_locations','customers','customers','customers'), ('customer_tags','customers','customers','customers'),
    ('customer_types','customers','customers','customers'), ('client_portal_invites','customers','customers','customers'),
    ('vendor_subdivisions','vendors','vendors','vendors'), ('vendor_types','vendors','vendors','vendors'), ('vendor_categories','vendors','vendors','vendors'),
    ('subcontracts','vendors','vendors','vendors'), ('subcontract_items','vendors','vendors','vendors'),
    ('subcontract_signatures','vendors','vendors','vendors'), ('subcontract_history','vendors','vendors','vendors'),
    ('skills','team','team','team'), ('time_entry_templates','time_tracking','time_tracking','time_tracking'),
    ('automation_rules','settings','settings','settings'), ('automation_actions','settings','settings','settings'),
    ('automation_executions','settings','settings','settings'), ('custom_field_definitions','projects','settings','settings'),
    ('weekly_ai_project_digests','reports','reports','reports'), ('daily_ai_summaries','reports','reports','reports'),
    -- Módulos ajenos al mantenimiento de red: solo administración escribe.
    ('aia_payment_applications','customer_invoices','customer_invoices','customer_invoices'), ('aia_pay_app_lines','customer_invoices','customer_invoices','customer_invoices'),
    ('holdback_releases','customer_invoices','customer_invoices','customer_invoices'), ('holdback_release_lines','customer_invoices','customer_invoices','customer_invoices'),
    ('selections','change_orders','change_orders','change_orders'), ('selection_options','change_orders','change_orders','change_orders'),
    ('selection_templates','change_orders','change_orders','change_orders'), ('selection_signatures','change_orders','change_orders','change_orders'),
    ('selection_comments','change_orders','change_orders','change_orders'),
    ('opportunities','estimating','estimating','estimating'), ('opportunity_activities','estimating','estimating','estimating')
  ) m(tabla, lee, escribe, borra) loop
    execute format('create policy mr_lectura on public.%I as restrictive for select to authenticated using (public.has_workspace_module_permission(workspace_id, %L, ''read''))', r.tabla, r.lee);
    execute format('create policy mr_alta on public.%I as restrictive for insert to authenticated with check (public.has_workspace_module_permission(workspace_id, %L, ''write''))', r.tabla, r.escribe);
    execute format('create policy mr_cambio on public.%I as restrictive for update to authenticated using (public.has_workspace_module_permission(workspace_id, %L, ''write''))', r.tabla, r.escribe);
    execute format('create policy mr_baja on public.%I as restrictive for delete to authenticated using (public.has_workspace_module_permission(workspace_id, %L, ''write''))', r.tabla, r.borra);
  end loop;

  -- Tablas sin workspace_id: manda el padre.
  for r in select * from (values
    ('project_team_members','projects','project_id','projects'), ('schedule_baseline_tasks','schedule_baselines','baseline_id','projects'),
    ('customer_tag_assignments','customers','customer_id','customers'),
    ('task_dependencies','tasks','task_id','tasks'), ('task_progress_history','tasks','task_id','tasks'), ('task_required_assets','tasks','task_id','tasks'),
    ('task_required_forms','tasks','task_id','tasks'), ('task_required_skills','tasks','task_id','tasks')
  ) m(tabla, padre, clave, modulo) loop
    execute format('create policy mr_lectura on public.%I as restrictive for select to authenticated using (exists (select 1 from public.%I p where p.id = %I.%I))', r.tabla, r.padre, r.tabla, r.clave);
    execute format('create policy mr_alta on public.%I as restrictive for insert to authenticated with check (exists (select 1 from public.%I p where p.id = %I.%I and public.has_workspace_module_permission(p.workspace_id, %L, ''write'')))', r.tabla, r.padre, r.tabla, r.clave, r.modulo);
    execute format('create policy mr_cambio on public.%I as restrictive for update to authenticated using (exists (select 1 from public.%I p where p.id = %I.%I and public.has_workspace_module_permission(p.workspace_id, %L, ''write'')))', r.tabla, r.padre, r.tabla, r.clave, r.modulo);
    execute format('create policy mr_baja on public.%I as restrictive for delete to authenticated using (exists (select 1 from public.%I p where p.id = %I.%I and public.has_workspace_module_permission(p.workspace_id, %L, ''write'')))', r.tabla, r.padre, r.tabla, r.clave, r.modulo);
  end loop;
end $$;

-- La actividad propia sobre un documento la registra quien puede leerlo.
drop policy mr_alta on public.document_activity_log;
create policy mr_alta on public.document_activity_log as restrictive for insert to authenticated
with check (public.has_workspace_module_permission(workspace_id, 'documents', 'read'));
-- El historial de ajustes lo lee quien puede ver los ajustes.
create policy mr_lectura on public.settings_audit_events as restrictive for select to authenticated
using (public.has_workspace_module_permission(workspace_id, 'settings', 'read'));
create policy mr_lectura on public.time_entry_location_audits as restrictive for select to authenticated
using (worker_id = (select auth.uid()) or public.has_workspace_module_permission(workspace_id, 'reports', 'read'));

-- Un externo no consulta directamente ficheros internos: los suyos le llegan por las funciones del portal.
create policy mr_externos on public.file_attachments as restrictive for all to authenticated
using (not public.is_external_portal_user(workspace_id) or uploaded_by = (select auth.uid()));
do $$
declare t text;
begin
  foreach t in array array['file_comments','file_events','file_folders','file_markup_layers','file_tags','document_templates','document_activity_log'] loop
    execute format('create policy mr_externos on public.%I as restrictive for all to authenticated using (not public.is_external_portal_user(workspace_id))', t);
  end loop;
end $$;

create policy mr_externos on public.file_attachment_tags as restrictive for all to authenticated
using (exists (select 1 from public.file_attachments f where f.id = file_attachment_id));

-- 5. Vistas: aplican los permisos de quien consulta ---------------------------------------------------------
alter view public.plans set (security_invoker = true);
alter view public.budget_item_labor_summary set (security_invoker = true);
alter view public.ai_copilot_daily_metrics set (security_invoker = true);
alter view public.ai_copilot_schedule_apply_metrics set (security_invoker = true);

-- 6. Funciones con privilegios ------------------------------------------------------------------------------
-- PostgreSQL concede EXECUTE a PUBLIC al crear una función: se retira ahora y para las futuras.
alter default privileges for role postgres revoke execute on functions from public;
do $$
declare f record;
begin
  for f in select p.oid::regprocedure::text firma, has_function_privilege('authenticated', p.oid, 'execute') autenticado
           from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proowner = 'postgres'::regrole and p.prokind = 'f' loop
    execute format('revoke execute on function %s from public, anon', f.firma);
    if f.autenticado then execute format('grant execute on function %s to authenticated', f.firma); end if;
    execute format('grant execute on function %s to service_role', f.firma);
  end loop;
end $$;
-- Antes de iniciar sesión solo se consulta una invitación por su código y si un correo puede pedir acceso.
grant execute on function public.get_workspace_invitation_by_token(text), public.portal_can_request_access(text) to anon;

-- Uso interno: disparadores, tareas programadas y funciones del servidor.
revoke execute on function
  public.record_document_payment(uuid, numeric, text, text, text, date),
  public.create_document_action_notifications(uuid, text, text, text, text),
  public.create_bid_not_selected_notifications(uuid, text),
  public.create_workspace_member_join_notifications(uuid, uuid, workspace_member_role),
  public.enqueue_digest_email(uuid, uuid, uuid, text, text, text, text, text, text),
  public.email_digest_users_pending(text), public.mark_digest_emails_delivered(uuid[]), public.mark_digest_emails_failed(uuid[], text),
  public.invoke_email_digest_runner(text), public.effective_notification_pref(uuid, uuid, text), public.user_digest_mode(uuid),
  public.expire_stale_bid_packages(), public.recompute_budget_parent_totals(uuid), public.recompute_budget_item_committed(uuid),
  public.invoke_portal_message_notify(uuid), public.limitar_creacion_de_espacios()
from authenticated;

-- Funciones que solo comprobaban la pertenencia, o nada: se les antepone el permiso exigido.
create function pg_temp.exigir(funcion regprocedure, condicion text) returns void language plpgsql as $$
declare original text := pg_get_functiondef(funcion); nueva text;
begin
  nueva := regexp_replace(original, '\nBEGIN\n', format(E'\nBEGIN\n  IF auth.uid() IS NOT NULL AND NOT coalesce((%s), false) THEN\n    RAISE EXCEPTION ''Sin permiso para esta operación'' USING ERRCODE = ''42501'';\n  END IF;\n', condicion));
  if nueva = original then raise exception 'No se ha podido proteger %', funcion; end if;
  execute nueva;
end $$;
select pg_temp.exigir('public.get_or_create_uncategorized_labor_item(uuid,uuid)',
  'public.has_workspace_module_permission(p_workspace_id, ''time_tracking'', ''write'') and exists (select 1 from public.projects p where p.id = p_project_id and p.workspace_id = p_workspace_id)');
select pg_temp.exigir('public.seed_asset_categories_for_workspace(uuid)',
  'public.has_workspace_module_permission(p_workspace_id, ''assets'', ''write'') or exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.owner_id = auth.uid())');
select pg_temp.exigir('public.seed_core_workflow_templates(uuid,uuid)',
  'public.is_workspace_admin(p_workspace_id) or exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.owner_id = auth.uid())');
select pg_temp.exigir('public.record_asset_event(uuid,text,jsonb)',
  'exists (select 1 from public.assets a where a.id = p_asset_id and public.has_workspace_module_permission(a.workspace_id, ''assets'', ''write''))');
select pg_temp.exigir('public.catalog_increment_usage(uuid,integer)',
  'exists (select 1 from public.catalog_items c where c.id = p_id and public.has_workspace_module_permission(c.workspace_id, ''inventory'', ''read''))');
select pg_temp.exigir('public.catalog_effective_price(uuid,uuid,numeric)',
  'exists (select 1 from public.catalog_items c where c.id = p_catalog_item_id and public.has_workspace_module_permission(c.workspace_id, ''inventory'', ''read''))');
select pg_temp.exigir('public.opportunity_mark_won_create_project(uuid,text)',
  'exists (select 1 from public.opportunities o where o.id = p_opportunity_id and public.has_workspace_module_permission(o.workspace_id, ''estimating'', ''write''))');
select pg_temp.exigir('public.spec_book_issue(uuid)',
  'exists (select 1 from public.spec_books b where b.id = p_book_id and public.has_workspace_module_permission(b.workspace_id, ''projects'', ''write''))');
select pg_temp.exigir('public.spec_book_new_version(uuid)',
  'exists (select 1 from public.spec_books b where b.id = p_source_id and public.has_workspace_module_permission(b.workspace_id, ''projects'', ''write''))');
select pg_temp.exigir('public.spec_book_sign_off(uuid,text,text,text,text,text)',
  'exists (select 1 from public.spec_books b where b.id = p_book_id and public.has_workspace_module_permission(b.workspace_id, ''projects'', ''write''))');
select pg_temp.exigir('public.approve_selection_and_apply_budget(uuid,uuid,text)',
  'exists (select 1 from public.selections s where s.id = p_selection_id and (public.is_external_portal_user(s.workspace_id) or public.has_workspace_module_permission(s.workspace_id, ''change_orders'', ''write'')))');

-- TRUNCATE no pasa por RLS y la aplicación no lo usa.
revoke truncate, references, trigger, maintain on all tables in schema public from anon, authenticated;
alter default privileges for role postgres in schema public revoke truncate, references, trigger, maintain on tables from anon, authenticated;

-- 7. Ficheros -----------------------------------------------------------------------------------------------
do $$
declare p record;
begin
  for p in select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and policyname not like 'Portal customers%' loop
    execute format('drop policy %I on storage.objects', p.policyname);
  end loop;
end $$;
create policy mr_trabajo_lectura on storage.objects for select to authenticated using (
  bucket_id in ('project-files','project-documents','project-images','construction-plans')
  and not public.is_external_portal_user(public.get_workspace_from_storage_path(name))
  and public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'documents', 'read'));
create policy mr_trabajo_alta on storage.objects for insert to authenticated with check (
  bucket_id in ('project-files','project-documents','project-images','construction-plans')
  and not public.is_external_portal_user(public.get_workspace_from_storage_path(name))
  and (public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'documents', 'write')
       or public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'field_reports', 'write')));
create policy mr_trabajo_cambio on storage.objects for update to authenticated using (
  bucket_id in ('project-files','project-documents','project-images','construction-plans')
  and not public.is_external_portal_user(public.get_workspace_from_storage_path(name))
  and (public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'documents', 'write')
       or (owner_id = (select auth.uid())::text and public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'field_reports', 'write'))));
create policy mr_trabajo_baja on storage.objects for delete to authenticated using (
  bucket_id in ('project-files','project-documents','project-images','construction-plans')
  and not public.is_external_portal_user(public.get_workspace_from_storage_path(name))
  and (public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'documents', 'write')
       or (owner_id = (select auth.uid())::text and public.has_workspace_module_permission(public.get_workspace_from_storage_path(name), 'field_reports', 'write'))));
-- Avatares: users/<usuario>/…; logotipos: <espacio>/… o workspaces/<espacio>/…
create policy mr_avatar on storage.objects for all to authenticated
using (bucket_id = 'avatars' and name like 'users/' || (select auth.uid())::text || '/%');
create policy mr_logotipo on storage.objects for all to authenticated
using (bucket_id = 'workspace-logos' and public.is_workspace_admin(public.get_workspace_from_storage_path(regexp_replace(name, '^workspaces/', ''))));
