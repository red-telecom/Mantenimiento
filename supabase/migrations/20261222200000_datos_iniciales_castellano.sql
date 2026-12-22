-- Datos iniciales y avisos en castellano, adaptados al mantenimiento de infraestructuras (MR-014).
-- Los nombres coinciden con los valores por defecto de la aplicación.

alter table public.workspaces alter column currency_code set default 'EUR', alter column timezone set default 'Europe/Madrid',
  alter column default_tax_name set default 'IVA';
alter table public.workspace_settings_profiles alter column currency_code set default 'EUR', alter column timezone set default 'Europe/Madrid', alter column default_tax_name set default 'IVA';
alter table public.customers alter column customer_type set default 'Residencial';
alter table public.vendors alter column vendor_type set default 'Subcontrata', alter column category set default 'Otros';
alter table public.assets alter column category set default 'Otros';

create or replace function public.seed_customer_types_for_workspace(p_workspace_id uuid) returns void
language sql set search_path = public, pg_temp as $$
  insert into customer_types (workspace_id, name, color, description, sort_order, is_default) values
    (p_workspace_id, 'Interno',        '#607D8B', 'Áreas de la propia empresa', 0, true),
    (p_workspace_id, 'Operador',       '#2196F3', 'Operadores de telecomunicaciones', 1, true),
    (p_workspace_id, 'Administración', '#9C27B0', 'Ayuntamientos y organismos públicos', 2, true),
    (p_workspace_id, 'Empresa',        '#FF9800', 'Empresas y polígonos', 3, true),
    (p_workspace_id, 'Residencial',    '#4CAF50', 'Particulares y comunidades de propietarios', 4, true)
  on conflict (workspace_id, name) do nothing;
$$;

create or replace function public.seed_vendor_types_for_workspace(p_workspace_id uuid) returns void
language sql set search_path = public, pg_temp as $$
  insert into vendor_types (workspace_id, name, color, description, sort_order, is_default) values
    (p_workspace_id, 'Subcontrata',               '#2196F3', 'Contratas que ejecutan trabajos', 0, true),
    (p_workspace_id, 'Proveedor de materiales',   '#4CAF50', 'Suministro de cable, equipos y consumibles', 1, true),
    (p_workspace_id, 'Alquiler de equipos',       '#FF9800', 'Maquinaria, vehículos y herramienta de alquiler', 2, true),
    (p_workspace_id, 'Servicio profesional',      '#9C27B0', 'Ingeniería, licencias y consultoría', 3, true),
    (p_workspace_id, 'Otros',                     '#607D8B', 'Otros proveedores', 4, true)
  on conflict (workspace_id, name) do nothing;
$$;

create or replace function public.seed_vendor_categories_for_workspace(p_workspace_id uuid) returns void
language sql set search_path = public, pg_temp as $$
  insert into vendor_categories (workspace_id, name, color, description, sort_order, is_default) values
    (p_workspace_id, 'Fibra óptica',            '#2196F3', 'Tendido, empalme y medida de fibra', 0, true),
    (p_workspace_id, 'Obra civil',              '#795548', 'Canalizaciones, arquetas y reposiciones', 1, true),
    (p_workspace_id, 'Tendido aéreo y postes',  '#8D6E63', 'Postes, fachadas y tendido aéreo', 2, true),
    (p_workspace_id, 'Radio y torres',          '#3F51B5', 'Radioenlaces, torres y emplazamientos', 3, true),
    (p_workspace_id, 'Energía y climatización', '#FFC107', 'Electricidad, baterías, grupos y climatización', 4, true),
    (p_workspace_id, 'Electrónica de red',      '#009688', 'Equipos activos y repuestos', 5, true),
    (p_workspace_id, 'Cable y consumibles',     '#4CAF50', 'Cable, cajas, conectores y consumibles', 6, true),
    (p_workspace_id, 'Herramienta y medida',    '#FF9800', 'Herramienta, fusionadoras y equipos de medida', 7, true),
    (p_workspace_id, 'Ingeniería y permisos',   '#7E57C2', 'Proyectos, licencias y permisos', 8, true),
    (p_workspace_id, 'Otros',                   '#9E9E9E', 'Otras categorías', 9, true)
  on conflict (workspace_id, name) do nothing;
$$;

-- Los flujos de origen eran de rehabilitación por agua, fuego y moho: no se siembran.
create or replace function public.seed_core_workflow_templates(p_workspace_id uuid, p_created_by uuid) returns void
language sql set search_path = public, pg_temp as $$ select $$;

create or replace function public.seed_core_document_templates(p_workspace_id uuid, p_created_by uuid) returns void
language plpgsql set search_path = public, pg_temp as $$
begin
  insert into document_templates (workspace_id, name, type, markdown_content, is_default, created_by, created_at, updated_at)
  select p_workspace_id, t.nombre, t.tipo::document_template_type, t.contenido, true, p_created_by, now(), now()
  from (values
    ('Orden de trabajo', 'work_order', '# Orden de trabajo {{workOrder.number}}

**Proyecto:** {{project.name}}
**Contrata:** {{vendor.name}}
**Fecha:** {{date.today}}

## Trabajo
{{workOrder.description}}'),
    ('Pedido de compra', 'purchase_order', '# Pedido de compra {{po.number}}

**Proyecto:** {{project.name}}
**Proveedor:** {{vendor.name}}
**Fecha:** {{date.today}}

{{#if pricing}}{{#lineItems}}
- {{description}}: {{amount}} €
{{/lineItems}}

**Total:** {{po.total}} €
{{/if}}')
  ) t(nombre, tipo, contenido)
  where not exists (select 1 from document_templates d
                    where d.workspace_id = p_workspace_id and d.type = t.tipo::document_template_type and d.is_default);
end $$;

create or replace function public.estado_es(p text) returns text language sql immutable set search_path = public, pg_temp as $$
  select coalesce((select t.es from (values ('draft', 'borrador'), ('issued', 'emitida'), ('in_progress', 'en curso'), ('on_hold', 'en pausa'),
    ('completed', 'terminada'), ('cancelled', 'cancelada'), ('sent', 'enviada'), ('signed', 'firmada'), ('active', 'activa'),
    ('terminated', 'resuelta')) t(en, es) where t.en = p), p);
$$;

-- Avisos y textos sueltos: se sustituye cada frase dentro de la función y falla si alguna ya no está.
do $do$
declare
  r record; f record; antes text; def text;
begin
  for r in select * from (values
    ('seed_asset_categories_for_workspace', array[
      '''Power tool''', '''Herramienta eléctrica''', '''Hand tool''', '''Herramienta manual''', '''Heavy equipment''', '''Maquinaria pesada''',
      '''Ladder''', '''Escalera''', '''Safety gear''', '''Equipo de seguridad''', '''Electronics''', '''Electrónica''', '''Furniture''', '''Mobiliario''',
      '''Vehicle attachment''', '''Accesorio para vehículo''', '''Other''', '''Otros''']),
    ('submit_vendor_bid', array['''The vendor''', '''La contrata''']),
    ('create_document_signed_notifications', array['''Document''', '''Documento''', '''the recipient''', '''la persona destinataria''',
      ''' was signed''', ''': firmado''', '''Signed by ''', '''Firmado por ''']),
    ('create_workspace_member_join_notifications', array[''' joined the team''', ''' se ha unido al equipo''', '''Role: ''', '''Rol: ''', '''A new team member''', '''Una persona''']),
    ('auto_advance_project_on_quote_sent', array[''' is now Proposal Sent''', ''': propuesta enviada''', '''Project status automatically changed from ''', '''El estado del proyecto ha cambiado automáticamente de ''',
      ''' to Proposal Sent after the quotation was sent.''', ''' a propuesta enviada al enviar el presupuesto.''']),
    ('auto_advance_project_on_quote_signed', array[''' is now Awarded''', ''': adjudicado''', '''Project status automatically changed from ''', '''El estado del proyecto ha cambiado automáticamente de ''',
      ''' to Awarded after the quotation was signed by ''', ''' a adjudicado tras la firma del presupuesto por ''', '''the client''', '''el cliente''']),
    ('auto_advance_project_on_quote_approved', array[''' is now Proposal Sent''', ''': propuesta enviada''', '''Project status automatically changed from ''', '''El estado del proyecto ha cambiado automáticamente de ''',
      ''' to Proposal Sent after the estimate was approved.''', ''' a propuesta enviada tras aprobar el presupuesto.''']),
    ('portal_get_or_create_project_thread', array['''Team member''', '''Equipo''', '''Customer''', '''Cliente''', '''Project''', '''Proyecto''', ''' — Customer thread''', ''' — Conversación con el cliente''']),
    ('portal_approve_selection', array['''Client''', '''Cliente''']),
    ('portal_decline_selection', array['''Client''', '''Cliente''']),
    ('portal_add_selection_comment', array['''Client''', '''Cliente''']),
    ('approve_selection_and_apply_budget', array['''Client''', '''Cliente''', '''Team''', '''Equipo''']),
    ('work_orders_log_status_change', array['''Status changed from '' || OLD.status || '' to '' || NEW.status', '''Estado: '' || public.estado_es(OLD.status::text) || '' → '' || public.estado_es(NEW.status::text)']),
    ('subcontracts_log_status_change', array['''Status changed from '' || OLD.status || '' to '' || NEW.status', '''Estado: '' || public.estado_es(OLD.status::text) || '' → '' || public.estado_es(NEW.status::text)']),
    ('opportunity_log_stage_change', array['''Stage changed''', '''Fase cambiada''']),
    ('portal_get_project_activity', array['''Document''', '''Documento''', ''', ''''), ''document'')', ''', ''''), ''documento'')', ''' was sent to you''', ''': recibido''', ''' was signed''', ''': firmado''',
      ''' was approved''', ''': aprobado''', ''' was denied''', ''': denegado''', ''' was viewed''', ''': visto''', ''' was opened''', ''': abierto''', ''' was downloaded''', ''': descargado''',
      '''Changes requested on ''', '''Cambios solicitados en ''', '''Payment received for ''', '''Pago recibido de ''', '''Change order ''', '''Modificación de contrato ''',
      '" was declined''', '": rechazada''', '" was approved''', '": aprobada''', '''Selection "''', '''Selección "''']),
    ('enforce_read_only_demo', array['This FieldFleet demo is read-only.', 'Esta instalación es de solo lectura.']),
    ('get_workspace_invitation_by_token', array['''Workspace''', '''Espacio de trabajo''', '''A team member''', '''Una persona del equipo''']),
    ('create_document_action_notifications', array['''Document''', '''Documento''', '''the customer''', '''el cliente''', ''' was denied''', ''': denegado''', '''Denied by ''', '''Denegado por ''',
      ''' Reason: ''', ''' Motivo: ''', '''Changes requested on ''', '''Cambios solicitados en ''', '''Requested by ''', '''Solicitados por ''', ''' payment received''', ''': pago recibido''',
      '''Payment completed by ''', '''Pago realizado por ''', '''Bid received on ''', '''Oferta recibida en ''', ''' has submitted their bid. Review and apply to budget.''', ''' ha enviado su oferta. Revísala y aplícala al presupuesto.''',
      ''' bid applied to budget''', ''': oferta aplicada al presupuesto''', ''' applied the vendor bid to the project budget.''', ''' ha aplicado la oferta al presupuesto del proyecto.''']),
    ('create_bid_not_selected_notifications', array['''Bid request''', '''Solicitud de oferta''', '''Your bid was not selected''', '''Tu oferta no ha sido seleccionada''', '''Your bid on "''', '''Tu oferta para "''',
      '" was not selected for this project. Thank you for bidding.''', '" no ha sido seleccionada para este proyecto. Gracias por participar.''']),
    ('get_or_create_uncategorized_labor_item', array['''Uncategorized Labor''', '''Mano de obra sin clasificar''',
      '''Default bucket for time entries not assigned to a specific budget item.''', '''Partida por defecto para las horas sin asignar a una partida concreta.'''])
  ) t(nombre, pares) loop
    for i in 1 .. array_length(r.pares, 1) by 2 loop
      antes := null;
      for f in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.nombre loop
        def := pg_get_functiondef(f.oid);
        if position(r.pares[i] in def) > 0 then antes := def; execute replace(def, r.pares[i], r.pares[i + 1]); end if;
      end loop;
      if antes is null then raise exception 'La función % ya no contiene %', r.nombre, r.pares[i]; end if;
    end loop;
  end loop;
end $do$;
