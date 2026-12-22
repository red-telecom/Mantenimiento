-- MR-041. Trabajo de campo que se puede hacer sin cobertura y enviar después. Cada cambio llega con una clave propia: repetir el envío no lo
-- repite. Si mientras tanto alguien cambió lo mismo, se rechaza y lo decide la persona; nunca se pisa en silencio.
create table public.orden_notas (
  id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  texto text not null check (btrim(texto) <> '' and length(texto) <= 5000),
  momento timestamptz not null, -- cuándo se escribió en el teléfono
  autor_id uuid not null references public.users(id),
  created_at timestamptz not null default now()
);
create index orden_notas_orden on public.orden_notas (work_order_id, momento);
create table public.campo_operaciones (
  clave uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  autor_id uuid not null references public.users(id),
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  tipo text not null check (tipo in ('estado', 'responder', 'punto', 'nota')),
  datos jsonb not null,
  momento timestamptz not null,
  recibida_en timestamptz not null default now()
);
create index campo_operaciones_orden on public.campo_operaciones (work_order_id);

-- Quién trabaja en una orden: la persona o cuadrilla asignada, o quien coordina.
create function public.trabaja_en_orden(p_orden uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from work_orders o where o.id = p_orden and not is_external_portal_user(o.workspace_id) and has_workspace_module_permission(o.workspace_id, 'work_orders', 'write')
    and (gestiona_incidencias(o.workspace_id) or orden_a_mi_cargo(o.assigned_to, o.cuadrilla_id))) $$;

create function public.campo_aplicar(p_clave uuid, p_orden uuid, p_tipo text, p_datos jsonb, p_momento timestamptz) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare o work_orders; previa campo_operaciones; x visita_puntos; momento_ timestamptz := least(p_momento, now()); hasta text := p_datos->>'hasta';
begin
  if p_clave is null or p_momento is null or p_datos is null then raise exception 'Faltan datos' using errcode = '23514'; end if;
  perform pg_advisory_xact_lock(hashtextextended('campo' || p_clave, 0));
  select * into previa from campo_operaciones where clave = p_clave;
  if found then
    if previa.autor_id is distinct from auth.uid() or previa.work_order_id is distinct from p_orden then raise exception 'Clave no disponible' using errcode = '42501'; end if;
    return 'repetida';
  end if;
  if not coalesce(trabaja_en_orden(p_orden), false) then raise exception 'Esta orden ya no está a tu cargo' using errcode = '42501'; end if;
  select * into o from work_orders where id = p_orden for update;
  if p_tipo = 'nota' then
    insert into orden_notas(id, workspace_id, work_order_id, texto, momento, autor_id) values (p_clave, o.workspace_id, o.id, btrim(p_datos->>'texto'), momento_, auth.uid());
  elsif p_tipo = 'responder' then
    perform orden_responder(o.id, (p_datos->>'acepta')::boolean, p_datos->>'motivo');
  elsif p_tipo = 'punto' then
    select p.* into x from visita_puntos p join visitas_preventivas v on v.id = p.visita_id where p.id = (p_datos->>'punto')::uuid and v.work_order_id = o.id;
    if not found then raise exception 'Ese punto ya no está en la orden' using errcode = '23514';
    elsif x.respondido_en is not null and x.respondido_por is distinct from auth.uid() and x.respondido_en is distinct from (p_datos->>'visto')::timestamptz then
      raise exception 'Otra persona ya respondió «%»', x.texto using errcode = '23514';
    end if;
    perform preventivo_responder(x.id, p_datos->>'resultado', p_datos->>'observacion');
    update visita_puntos set respondido_en = momento_ where id = x.id;
  elsif p_tipo = 'estado' then
    if hasta is null or hasta not in ('in_progress', 'on_hold', 'completed') then raise exception 'Desde campo no se puede pasar a ese estado' using errcode = '23514'; end if;
    if o.status is distinct from hasta then
      if o.status is distinct from p_datos->>'desde' then raise exception 'La orden % ha cambiado mientras tanto. Revísala y vuelve a intentarlo', o.number using errcode = '23514'; end if;
      update work_orders set status = hasta, started_at = case when hasta = 'in_progress' then coalesce(started_at, momento_) else started_at end,
        completed_at = case when hasta = 'completed' then momento_ else completed_at end, completed_by = case when hasta = 'completed' then auth.uid() else completed_by end where id = o.id;
    end if;
  else raise exception 'Operación no admitida' using errcode = '23514';
  end if;
  insert into campo_operaciones(clave, workspace_id, autor_id, work_order_id, tipo, datos, momento) values (p_clave, o.workspace_id, auth.uid(), o.id, p_tipo, p_datos, p_momento);
  return 'hecha';
end $$;

-- Fotos: empresa/orden/clave.jpg. Se añaden; nadie las cambia ni las borra. Un reenvío choca con la que ya está y no la duplica.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types) values ('ordenes', 'ordenes', false, 15728640, array['image/jpeg', 'image/png', 'image/webp']) on conflict (id) do nothing;
create function public.orden_de_ruta(p_ruta text) returns uuid language sql immutable set search_path = public, pg_temp as $$
  select case when p_ruta ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$' then split_part(p_ruta, '/', 2)::uuid end $$;
create policy "fotos de orden: ver" on storage.objects for select to authenticated using (bucket_id = 'ordenes'
  and exists (select 1 from public.work_orders w where w.id = public.orden_de_ruta(name) and w.workspace_id::text = split_part(name, '/', 1) and not public.is_external_portal_user(w.workspace_id)));
create policy "fotos de orden: añadir" on storage.objects for insert to authenticated with check (bucket_id = 'ordenes' and public.trabaja_en_orden(public.orden_de_ruta(name))
  and exists (select 1 from public.work_orders w where w.id = public.orden_de_ruta(name) and w.workspace_id::text = split_part(name, '/', 1)));

alter table public.orden_notas enable row level security;
alter table public.campo_operaciones enable row level security;
revoke all on public.orden_notas, public.campo_operaciones from anon, authenticated;
grant all on public.orden_notas, public.campo_operaciones to service_role;
grant select on public.orden_notas to authenticated; -- las operaciones no se consultan desde la aplicación
create policy lectura on public.orden_notas for select to authenticated using (not public.is_external_portal_user(workspace_id) and exists (select 1 from public.work_orders w where w.id = work_order_id));
revoke all on function public.trabaja_en_orden(uuid), public.campo_aplicar(uuid, uuid, text, jsonb, timestamptz), public.orden_de_ruta(text) from public, anon, authenticated;
grant execute on function public.trabaja_en_orden(uuid), public.campo_aplicar(uuid, uuid, text, jsonb, timestamptz), public.orden_de_ruta(text) to authenticated;
