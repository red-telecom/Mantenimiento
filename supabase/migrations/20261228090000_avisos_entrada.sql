-- MR-024. Recepción de avisos (correo pegado o fichero .eml) y registro asistido. No se conecta ningún buzón.
-- El alta es aviso_registrar: la usa la pantalla y puede usarla cualquier otro canal que actúe con la sesión de una persona.
alter table public.ticket_versiones
  add column canal text not null default 'manual' check (canal in ('manual', 'correo')),
  add column cabeceras jsonb not null default '{}' check (jsonb_typeof(cabeceras) = 'object');
create index ticket_versiones_mensaje on public.ticket_versiones (workspace_id, (cabeceras->>'message_id')) where cabeceras ? 'message_id';

-- Devuelve nuevo, repetido o reenvio. El identificador del mensaje reconoce el mismo correo aunque se haya corregido el texto propuesto.
create function public.aviso_registrar(p_workspace uuid, p_origen text, p_id_externo text, p_asunto text, p_contenido text,
  p_canal text default 'manual', p_cabeceras jsonb default '{}', p_recibido timestamptz default null)
returns table (ticket_id uuid, resultado text) language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare t uuid; r text; mensaje text := nullif(btrim(p_cabeceras->>'message_id'), '');
begin
  if not coalesce(gestiona_incidencias(p_workspace), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if nullif(btrim(p_origen), '') is null or nullif(btrim(p_asunto), '') is null or p_contenido is null then
    raise exception 'El aviso necesita origen, asunto y contenido' using errcode = '23514';
  end if;
  if mensaje is not null then
    perform pg_advisory_xact_lock(hashtextextended('avisos' || p_workspace || mensaje, 0));
    select v.ticket_id into t from ticket_versiones v where v.workspace_id = p_workspace and v.cabeceras->>'message_id' = mensaje limit 1;
    if found then return query select t, 'repetido'; return; end if;
  end if;
  select x.ticket_id, x.resultado into t, r from ticket_registrar(p_workspace, p_origen, p_id_externo, p_asunto, p_contenido) x;
  if r <> 'repetido' then
    update ticket_versiones set canal = coalesce(p_canal, 'manual'), cabeceras = coalesce(p_cabeceras, '{}'),
      recibida_en = least(coalesce(p_recibido, recibida_en), recibida_en)
    where id = (select v.id from ticket_versiones v where v.ticket_id = t order by v.numero desc limit 1);
  end if;
  return query select t, r;
end $$;

-- Cuarentena: lo que no se ha podido registrar se guarda tal como llegó, con el motivo. No se borra.
create table public.aviso_cuarentena (
  id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> '' and length(nombre) <= 200),
  motivo text not null check (btrim(motivo) <> '' and length(motivo) <= 2000), -- el último fallo
  estado text not null default 'pendiente' check (estado in ('pendiente', 'resuelta', 'descartada')),
  intentos int not null default 1 check (intentos > 0),
  ticket_id uuid,
  nota text, -- por qué se descarta
  creada_por uuid default auth.uid() references public.users(id),
  created_at timestamptz not null default now(),
  cerrada_por uuid references public.users(id),
  cerrada_en timestamptz,
  foreign key (workspace_id, ticket_id) references public.tickets(workspace_id, id)
);
create index aviso_cuarentena_estado on public.aviso_cuarentena (workspace_id, estado, created_at);

create function public.aviso_cuarentena_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if old.estado <> 'pendiente' then raise exception 'Este aviso ya está cerrado' using errcode = '23514';
  elsif new.estado = 'descartada' and nullif(btrim(new.nota), '') is null then raise exception 'Indica el motivo' using errcode = '23514';
  end if;
  if new.estado <> 'pendiente' then new.cerrada_por := auth.uid(); new.cerrada_en := now(); end if;
  return new;
end $$;
create trigger valida before update on public.aviso_cuarentena for each row execute function public.aviso_cuarentena_valida();

alter table public.aviso_cuarentena enable row level security;
revoke all on public.aviso_cuarentena from anon, authenticated;
grant all on public.aviso_cuarentena to service_role;
grant select on public.aviso_cuarentena to authenticated;
grant insert (id, workspace_id, nombre, motivo) on public.aviso_cuarentena to authenticated;
grant update (motivo, estado, intentos, ticket_id, nota) on public.aviso_cuarentena to authenticated;
create policy lectura on public.aviso_cuarentena for select to authenticated using (public.gestiona_incidencias(workspace_id));
create policy alta on public.aviso_cuarentena for insert to authenticated with check (public.gestiona_incidencias(workspace_id));
create policy cambio on public.aviso_cuarentena for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id));

-- El fichero original: empresa/identificador. Se añade y se lee; ni se cambia ni se borra.
insert into storage.buckets(id, name, public, file_size_limit) values ('cuarentena', 'cuarentena', false, 26214400) on conflict (id) do nothing;
create policy mr_cuarentena_lectura on storage.objects for select to authenticated using (bucket_id = 'cuarentena'
  and exists (select 1 from public.workspaces w where w.id::text = (storage.foldername(objects.name))[1] and public.gestiona_incidencias(w.id)));
create policy mr_cuarentena_alta on storage.objects for insert to authenticated with check (bucket_id = 'cuarentena'
  and exists (select 1 from public.workspaces w where w.id::text = (storage.foldername(objects.name))[1] and public.gestiona_incidencias(w.id)));

revoke all on function public.aviso_registrar(uuid, text, text, text, text, text, jsonb, timestamptz), public.aviso_cuarentena_valida() from public, anon, authenticated;
grant execute on function public.aviso_registrar(uuid, text, text, text, text, text, jsonb, timestamptz) to authenticated;
