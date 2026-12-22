-- Notas de proyecto, cliente y contrata. La aplicación heredada las usa, pero ninguna migración creaba la tabla.
create table public.notes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  project_id uuid references public.projects(id) on delete cascade,
  entity_type text not null check (entity_type in ('project', 'customer', 'vendor')),
  entity_id uuid not null,
  content text not null check (btrim(content) <> ''),
  tag text check (tag in ('observation', 'instruction', 'update', 'issue', 'resolution')),
  author_id uuid not null references public.users(id),
  author_name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index notes_entidad on public.notes (entity_id, created_at desc);
create trigger set_notes_updated_at before update on public.notes for each row execute function public.update_updated_at_column();

-- Se ve la nota de quien se ve: la RLS de proyectos, clientes y contratas decide.
create function public.ve_nota(p_empresa uuid, p_tipo text, p_id uuid) returns boolean
language sql stable set search_path = public, pg_temp as $$
  select not is_external_portal_user(p_empresa) and case p_tipo
    when 'project' then exists (select 1 from projects where id = p_id and workspace_id = p_empresa)
    when 'customer' then exists (select 1 from customers where id = p_id and workspace_id = p_empresa)
    when 'vendor' then exists (select 1 from vendors where id = p_id and workspace_id = p_empresa)
  end $$;
create function public.escribe_nota(p_empresa uuid, p_tipo text) returns boolean
language sql stable set search_path = public, pg_temp as $$
  select case p_tipo
    when 'project' then has_workspace_module_permission(p_empresa, 'field_reports', 'write') -- el técnico también anota
    when 'customer' then has_workspace_module_permission(p_empresa, 'customers', 'write')
    when 'vendor' then has_workspace_module_permission(p_empresa, 'vendors', 'write')
  end $$;
revoke all on function public.ve_nota(uuid, text, uuid), public.escribe_nota(uuid, text) from public, anon;
grant execute on function public.ve_nota(uuid, text, uuid), public.escribe_nota(uuid, text) to authenticated;

alter table public.notes enable row level security;
revoke all on public.notes from anon;
grant select, insert, update, delete on public.notes to authenticated, service_role;
create policy lectura on public.notes for select to authenticated using (public.ve_nota(workspace_id, entity_type, entity_id));
create policy alta on public.notes for insert to authenticated with check (author_id = (select auth.uid())
  and public.escribe_nota(workspace_id, entity_type) and public.ve_nota(workspace_id, entity_type, entity_id)
  and (project_id is null or public.ve_nota(workspace_id, 'project', project_id)));
create policy cambio on public.notes for update to authenticated using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()) and public.escribe_nota(workspace_id, entity_type) and public.ve_nota(workspace_id, entity_type, entity_id));
create policy baja on public.notes for delete to authenticated using (author_id = (select auth.uid()) and public.escribe_nota(workspace_id, entity_type));
alter publication supabase_realtime add table public.notes;

-- Valores por defecto en inglés que se veían en las fichas.
alter table public.vendors alter column category set default 'Otros', alter column vendor_type set default 'Subcontrata';
alter table public.customers alter column customer_type set default 'Operador';
