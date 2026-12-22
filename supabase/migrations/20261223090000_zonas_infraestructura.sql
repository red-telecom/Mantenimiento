-- MR-015, MR-016 y MR-017. Zonas administrativas y operativas, tipos de infraestructura y su relación con vigencia.
-- Diseño en docs/adr/0002-territorial-sla.md. Las claves compuestas impiden mezclar datos de dos espacios.
create extension if not exists btree_gist with schema extensions;

create table public.zonas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nivel text not null check (nivel in ('comunidad', 'provincia', 'localidad', 'operativa')),
  superior_id uuid,
  nombre text not null check (btrim(nombre) <> ''),
  codigo text,
  responsable_id uuid references public.users(id) on delete set null,
  activa boolean not null default true,
  notas text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  foreign key (workspace_id, superior_id) references public.zonas(workspace_id, id),
  check ((nivel in ('provincia', 'localidad')) = (superior_id is not null))
);
create unique index zonas_nombre on public.zonas (workspace_id, nivel, coalesce(superior_id, '00000000-0000-0000-0000-000000000000'::uuid), lower(btrim(nombre)));

-- Una zona operativa agrupa zonas administrativas sin duplicarlas.
create table public.zona_agrupaciones (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  operativa_id uuid not null,
  zona_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (operativa_id, zona_id),
  foreign key (workspace_id, operativa_id) references public.zonas(workspace_id, id) on delete cascade,
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id)
);

create table public.tipos_infraestructura (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  superior_id uuid,
  nombre text not null check (btrim(nombre) <> ''),
  descripcion text,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  foreign key (workspace_id, superior_id) references public.tipos_infraestructura(workspace_id, id),
  check (superior_id <> id)
);
create unique index tipos_infraestructura_nombre on public.tipos_infraestructura (workspace_id, coalesce(superior_id, '00000000-0000-0000-0000-000000000000'::uuid), lower(btrim(nombre)));

create table public.zona_infraestructuras (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  zona_id uuid not null,
  tipo_id uuid not null,
  responsable_id uuid references public.users(id) on delete set null,
  vigente_desde date not null default current_date,
  vigente_hasta date check (vigente_hasta >= vigente_desde),
  notas text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  foreign key (workspace_id, zona_id) references public.zonas(workspace_id, id),
  foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id),
  constraint zona_infraestructuras_sin_solape exclude using gist
    (zona_id with =, tipo_id with =, daterange(vigente_desde, vigente_hasta, '[]') with &&)
);

-- Coherencia entre filas --------------------------------------------------------------------------------------
create function public.zonas_coherentes() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare n text;
begin
  if tg_table_name = 'zonas' then
    if tg_op = 'UPDATE' and new.nivel <> old.nivel then
      raise exception 'El nivel de una zona no se puede cambiar' using errcode = '23514';
    end if;
    if new.superior_id is not null then
      select nivel into n from zonas where id = new.superior_id;
      if n is distinct from (case new.nivel when 'provincia' then 'comunidad' else 'provincia' end) then
        raise exception 'Una % debe depender de una %', new.nivel, case new.nivel when 'provincia' then 'comunidad autónoma' else 'provincia' end using errcode = '23514';
      end if;
    end if;
  elsif tg_table_name = 'zona_agrupaciones' then
    if (select nivel from zonas where id = new.operativa_id) is distinct from 'operativa'
       or (select nivel from zonas where id = new.zona_id) is not distinct from 'operativa' then
      raise exception 'Una zona operativa solo agrupa zonas administrativas' using errcode = '23514';
    end if;
  elsif new.superior_id is not null and ((select superior_id from tipos_infraestructura where id = new.superior_id) is not null
        or exists (select 1 from tipos_infraestructura where superior_id = new.id)) then
    raise exception 'Un subtipo no puede tener subtipos' using errcode = '23514';
  end if;
  return new;
end $$;

-- Lo que se cambia en la configuración queda registrado con quién, antes y después.
create function public.auditar_configuracion() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare f jsonb := to_jsonb(coalesce(new, old));
begin
  if auth.uid() is not null and exists (select 1 from workspaces where id = (f->>'workspace_id')::uuid) then
    insert into settings_audit_events(workspace_id, actor_user_id, target_type, target_id, event_type, before_data, after_data)
    values ((f->>'workspace_id')::uuid, auth.uid(), tg_table_name, coalesce(f->>'id', f->>'operativa_id'), lower(tg_op),
            case when tg_op <> 'INSERT' then to_jsonb(old) end, case when tg_op <> 'DELETE' then to_jsonb(new) end);
  end if;
  return null;
end $$;
revoke all on function public.zonas_coherentes(), public.auditar_configuracion() from public, anon, authenticated;

create trigger coherencia before insert or update on public.zonas for each row execute function public.zonas_coherentes();
create trigger coherencia before insert or update on public.zona_agrupaciones for each row execute function public.zonas_coherentes();
create trigger coherencia before insert or update on public.tipos_infraestructura for each row execute function public.zonas_coherentes();

-- Permisos: consulta quien ve trabajos y no es externo; cambia quien administra los ajustes. ------------------
do $$
declare t text;
begin
  foreach t in array array['zonas', 'zona_agrupaciones', 'tipos_infraestructura', 'zona_infraestructuras'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated, service_role', t);
    execute format('create policy lectura on public.%I for select to authenticated using (public.has_workspace_module_permission(workspace_id, ''projects'', ''read'') and not public.is_external_portal_user(workspace_id))', t);
    execute format('create policy alta on public.%I for insert to authenticated with check (public.has_workspace_module_permission(workspace_id, ''settings'', ''write''))', t);
    execute format('create policy cambio on public.%I for update to authenticated using (public.has_workspace_module_permission(workspace_id, ''settings'', ''write'')) with check (public.has_workspace_module_permission(workspace_id, ''settings'', ''write''))', t);
    execute format('create policy baja on public.%I for delete to authenticated using (public.has_workspace_module_permission(workspace_id, ''settings'', ''write''))', t);
    execute format('create trigger auditoria after insert or update or delete on public.%I for each row execute function public.auditar_configuracion()', t);
    if t <> 'zona_agrupaciones' then
      execute format('create trigger actualizado before update on public.%I for each row execute function public.update_updated_at_column()', t);
    end if;
  end loop;
end $$;

-- Semillas editables: los dos tipos confirmados (DEC-010). ------------------------------------------------------
create function public.sembrar_infraestructura() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into tipos_infraestructura(workspace_id, nombre) values (new.id, 'Backhaul'), (new.id, 'FTTH') on conflict do nothing;
  return new;
end $$;
revoke all on function public.sembrar_infraestructura() from public, anon, authenticated;
create trigger sembrar_infraestructura after insert on public.workspaces for each row execute function public.sembrar_infraestructura();
insert into public.tipos_infraestructura(workspace_id, nombre)
  select w.id, n from public.workspaces w cross join (values ('Backhaul'), ('FTTH')) s(n) on conflict do nothing;
