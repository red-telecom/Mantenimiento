-- MR-029 y MR-034. El parte interno es una ficha técnica marcada como parte: se define en Ajustes, cada cambio es una versión nueva y cada orden
-- conserva la que se le puso. Al terminar la orden pasa a revisión de oficina. No hay importador del fichero de la contrata: cuando lleguen las
-- muestras (MR-003) será un adaptador que entregue sus datos por las mismas funciones; aquí no se supone ninguna columna.
alter table public.fichas_tecnicas
  add column uso text not null default 'ficha' check (uso in ('ficha', 'parte')),
  add column version int not null default 1;
alter table public.orden_fichas
  add column uso text not null default 'ficha' check (uso in ('ficha', 'parte')),
  add column version int not null default 1;
alter table public.orden_ficha_historial drop constraint orden_ficha_historial_accion_check,
  add constraint orden_ficha_historial_accion_check check (accion in ('borrador', 'entregada', 'devuelta', 'corregida'));

create table public.ficha_versiones (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  ficha_id uuid not null,
  version int not null,
  nombre text not null,
  uso text not null,
  obligatoria boolean not null,
  campos jsonb not null,
  autor_id uuid references public.users(id),
  momento timestamptz not null default now(),
  primary key (ficha_id, version),
  foreign key (workspace_id, ficha_id) references public.fichas_tecnicas(workspace_id, id) on delete cascade
);
insert into public.ficha_versiones(workspace_id, ficha_id, version, nombre, uso, obligatoria, campos, momento)
  select workspace_id, id, version, nombre, uso, obligatoria, campos, updated_at from public.fichas_tecnicas;

create function public.ficha_versionar() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_when = 'BEFORE' then
    if tg_op = 'INSERT' then new.version := 1;
    elsif (new.nombre, new.uso, new.obligatoria, new.campos) is distinct from (old.nombre, old.uso, old.obligatoria, old.campos) then new.version := old.version + 1;
    else new.version := old.version;
    end if;
    return new;
  end if;
  insert into ficha_versiones(workspace_id, ficha_id, version, nombre, uso, obligatoria, campos, autor_id)
  values (new.workspace_id, new.id, new.version, new.nombre, new.uso, new.obligatoria, new.campos, auth.uid()) on conflict do nothing;
  return null;
end $$;
create trigger versionar before insert or update on public.fichas_tecnicas for each row execute function public.ficha_versionar();
create trigger versionada after insert or update on public.fichas_tecnicas for each row execute function public.ficha_versionar();

create function public.orden_ficha_version() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  select uso, version into new.uso, new.version from fichas_tecnicas where id = new.ficha_id;
  return new;
end $$;
create trigger version_aplicada before insert on public.orden_fichas for each row execute function public.orden_ficha_version();

-- Revisión de oficina -------------------------------------------------------------------------------------------------------------------
create table public.orden_revisiones (
  work_order_id uuid primary key references public.work_orders(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  estado text not null default 'pendiente' check (estado in ('pendiente', 'devuelta', 'aprobada')),
  motivo text, -- de la última devolución o reapertura
  actualizada_en timestamptz not null default now()
);
create index orden_revisiones_cola on public.orden_revisiones (workspace_id, estado, actualizada_en);
create table public.orden_revision_historial (
  id bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  work_order_id uuid not null references public.work_orders(id), -- sin cascada: una orden con historial no se borra
  accion text not null check (accion in ('recibida', 'devuelta', 'entregada', 'corregida', 'aprobada', 'reabierta')),
  motivo text,
  datos jsonb not null, -- cómo estaba el parte en ese momento
  autor_id uuid references public.users(id),
  momento timestamptz not null default clock_timestamp()
);
create index orden_revision_historial_orden on public.orden_revision_historial (work_order_id, id);

-- Foto del parte y del material de la orden, para el historial. MR-031 puede ampliarla.
create function public.revision_foto(p_orden uuid) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'fichas', coalesce((select jsonb_agg(jsonb_build_object('nombre', nombre, 'uso', uso, 'version', version, 'estado', estado, 'respuestas', respuestas) order by nombre) from orden_fichas where work_order_id = p_orden), '[]'),
    'material', coalesce((select jsonb_agg(jsonb_build_object('articulo', inventory_item_id, 'tipo', movement_type, 'cantidad', quantity)) from inventory_stock_movements where work_order_id = p_orden), '[]')) $$;

create function public.revision_anotar(p_orden uuid, p_accion text, p_motivo text default null) returns void
language sql security definer set search_path = public, pg_temp as $$
  insert into orden_revision_historial(workspace_id, work_order_id, accion, motivo, datos, autor_id)
  select workspace_id, id, p_accion, p_motivo, revision_foto(id), auth.uid() from work_orders where id = p_orden $$;

create function public.orden_a_revision() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'UPDATE' and old.status = 'completed' then
    if new.status = 'completed' then return null; end if;
    -- Reabrir la orden anula la aprobación; el historial se conserva.
    update orden_revisiones set estado = 'pendiente', motivo = 'La orden se ha reabierto', actualizada_en = clock_timestamp() where work_order_id = new.id;
    if found then perform revision_anotar(new.id, 'reabierta', 'La orden se ha reabierto'); end if;
    return null;
  end if;
  insert into orden_revisiones(work_order_id, workspace_id) values (new.id, new.workspace_id)
  on conflict (work_order_id) do update set estado = 'pendiente', motivo = null, actualizada_en = clock_timestamp();
  perform revision_anotar(new.id, 'recibida');
  return null;
end $$;
create trigger a_revision after insert or update of status on public.work_orders for each row when (new.status = 'completed') execute function public.orden_a_revision();
create trigger reapertura after update of status on public.work_orders for each row when (old.status = 'completed' and new.status <> 'completed') execute function public.orden_a_revision();
-- Las órdenes que ya estaban terminadas entran en la cola.
insert into public.orden_revisiones(work_order_id, workspace_id, actualizada_en) select id, workspace_id, coalesce(completed_at, updated_at) from public.work_orders where status = 'completed';

-- Cuando se vuelve a entregar todo lo devuelto, la orden regresa a la cola.
create function public.revision_reentrada() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update orden_revisiones set estado = 'pendiente', actualizada_en = clock_timestamp() where work_order_id = new.work_order_id and estado = 'devuelta'
    and not exists (select 1 from orden_fichas f where f.work_order_id = new.work_order_id and f.estado <> 'entregada' and (f.obligatoria or f.motivo_devolucion is not null));
  if found then perform revision_anotar(new.work_order_id, 'entregada'); end if;
  return null;
end $$;
create trigger revision_reentrada after update of estado on public.orden_fichas for each row when (new.estado = 'entregada') execute function public.revision_reentrada();

-- actualizada_en es la marca de lo que la oficina ha leído: cualquier cambio en lo revisado la mueve.
create function public.revision_marcar() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update orden_revisiones set actualizada_en = clock_timestamp() where work_order_id = new.work_order_id;
  return null;
end $$;
create trigger revision_marca after insert or update on public.orden_fichas for each row execute function public.revision_marcar();
create trigger revision_marca after insert on public.orden_notas for each row execute function public.revision_marcar();
create trigger revision_marca after insert on public.inventory_stock_movements for each row execute function public.revision_marcar();

-- Como en 20261224180000, más: una orden terminada y devuelta por la oficina admite corregir lo devuelto.
create or replace function public.ficha_guardar(p_ficha uuid, p_orden work_orders, p_respuestas jsonb, p_entregar boolean, p_visto timestamptz, p_momento timestamptz) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare f orden_fichas; c jsonb; v jsonb; r jsonb := '{}'; bien boolean;
begin
  select * into f from orden_fichas where id = p_ficha and work_order_id = p_orden.id for update;
  if not found then raise exception 'Esa ficha ya no está en la orden' using errcode = '23514';
  elsif p_orden.status not in ('issued', 'in_progress', 'on_hold')
      and not exists (select 1 from orden_revisiones where work_order_id = p_orden.id and estado = 'devuelta') then
    raise exception 'La orden ya no admite cambios en sus fichas' using errcode = '23514';
  elsif f.estado = 'entregada' then raise exception 'La ficha «%» ya está entregada', f.nombre using errcode = '23514';
  elsif f.guardada_en is not null and f.guardada_por is distinct from auth.uid() and f.guardada_en is distinct from p_visto then
    raise exception 'Otra persona ha cambiado la ficha «%» mientras tanto', f.nombre using errcode = '23514';
  elsif jsonb_typeof(p_respuestas) is distinct from 'object' or p_entregar is null then raise exception 'Faltan datos' using errcode = '23514';
  elsif exists (select 1 from jsonb_object_keys(p_respuestas) k where not f.campos @> jsonb_build_array(jsonb_build_object('clave', k))) then
    raise exception 'La ficha no tiene ese dato' using errcode = '23514';
  end if;
  for c in select * from jsonb_array_elements(f.campos) loop
    v := p_respuestas->(c->>'clave');
    if jsonb_typeof(v) = 'string' and btrim(v #>> '{}') = '' or v in ('null', '[]') then v := null; end if;
    if v is not null then
      bien := case c->>'clase' when 'numero' then jsonb_typeof(v) = 'number' when 'si_no' then jsonb_typeof(v) = 'boolean' when 'texto' then jsonb_typeof(v) = 'string' and length(v #>> '{}') <= 5000
        when 'opcion' then jsonb_typeof(v) = 'string' and c->'opciones' @> v else jsonb_typeof(v) = 'array' and jsonb_array_length(v) <= 50 end;
      if not bien then raise exception 'El valor de «%» no es válido', c->>'texto' using errcode = '23514'; end if;
      if p_entregar and c->>'clase' = 'foto' and exists (select 1 from jsonb_array_elements(v) x
          where not exists (select 1 from storage.objects s where s.bucket_id = 'ordenes' and s.name = f.workspace_id || '/' || f.work_order_id || '/' || (x #>> '{}') || '.jpg')) then
        raise exception 'Falta por llegar una foto de «%»', c->>'texto' using errcode = '23514';
      end if;
      r := r || jsonb_build_object(c->>'clave', v);
    elsif p_entregar and (c->>'obligatorio')::boolean then raise exception 'Falta «%»', c->>'texto' using errcode = '23514';
    end if;
  end loop;
  insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, autor_id, momento)
  values (f.workspace_id, f.id, case when p_entregar then 'entregada' else 'borrador' end, r, auth.uid(), p_momento);
  update orden_fichas set respuestas = r, estado = case when p_entregar then 'entregada' else 'borrador' end, guardada_por = auth.uid(), guardada_en = p_momento,
    motivo_devolucion = case when p_entregar then null else motivo_devolucion end where id = f.id;
end $$;

create function public.revision_para_gestionar(p_orden uuid) returns public.orden_revisiones
language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones;
begin
  -- Primero la orden y después la revisión, el mismo orden que sigue el envío desde campo.
  perform 1 from work_orders where id = p_orden for update;
  select * into x from orden_revisiones where work_order_id = p_orden for update;
  if not found or not coalesce(gestiona_incidencias(x.workspace_id), false) then raise exception 'Revisión no disponible' using errcode = '42501'; end if;
  return x;
end $$;

-- La oficina devuelve partes o fichas de una orden terminada. Lo entregado queda en el historial.
create function public.revision_devolver(p_orden uuid, p_fichas uuid[], p_motivo text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones := revision_para_gestionar(p_orden); motivo_ text := nullif(btrim(p_motivo), ''); n int; o work_orders;
begin
  if x.estado = 'aprobada' then raise exception 'La orden ya está aprobada. Reábrela primero' using errcode = '23514';
  elsif motivo_ is null then raise exception 'Indica el motivo' using errcode = '23514';
  elsif coalesce(cardinality(p_fichas), 0) = 0 then raise exception 'Elige qué hay que corregir' using errcode = '23514';
  end if;
  perform revision_anotar(p_orden, 'devuelta', motivo_);
  insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, motivo, autor_id, momento)
  select workspace_id, id, 'devuelta', respuestas, motivo_, auth.uid(), clock_timestamp() from orden_fichas where work_order_id = p_orden and id = any (p_fichas) and estado = 'entregada';
  get diagnostics n = row_count;
  if n <> cardinality(p_fichas) then raise exception 'Solo se devuelve lo que está entregado en esta orden' using errcode = '23514'; end if;
  update orden_fichas set estado = 'borrador', motivo_devolucion = motivo_, guardada_por = auth.uid(), guardada_en = clock_timestamp() where id = any (p_fichas);
  update orden_revisiones set estado = 'devuelta', motivo = motivo_, actualizada_en = clock_timestamp() where work_order_id = p_orden;
  select * into o from work_orders where id = p_orden;
  insert into notifications(user_id, workspace_id, type, title, body, metadata)
  select distinct p, o.workspace_id, 'orden_asignada', 'Parte devuelto: orden ' || o.number, motivo_, jsonb_build_object('route', '/work-orders/' || o.id)
  from (select o.assigned_to union select user_id from cuadrilla_miembros where cuadrilla_id = o.cuadrilla_id) y(p) where p is not null and p is distinct from auth.uid();
end $$;

-- La oficina corrige ella misma una ficha, con motivo. La versión anterior queda en el historial.
create function public.revision_corregir(p_ficha uuid, p_respuestas jsonb, p_motivo text, p_visto timestamptz default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare f orden_fichas; x orden_revisiones; o work_orders; motivo_ text := nullif(btrim(p_motivo), '');
begin
  select * into f from orden_fichas where id = p_ficha;
  if not found then raise exception 'Ficha no disponible' using errcode = '42501'; end if;
  x := revision_para_gestionar(f.work_order_id);
  select * into f from orden_fichas where id = p_ficha for update;
  if x.estado = 'aprobada' then raise exception 'La orden ya está aprobada. Reábrela primero' using errcode = '23514';
  elsif motivo_ is null then raise exception 'Indica el motivo' using errcode = '23514';
  elsif f.guardada_en is distinct from p_visto then raise exception 'La ficha «%» ha cambiado mientras tanto', f.nombre using errcode = '23514';
  end if;
  select * into o from work_orders where id = f.work_order_id;
  o.status := 'in_progress'; -- solo para la comprobación de ficha_guardar: la orden sigue terminada
  update orden_fichas set estado = 'borrador', guardada_por = auth.uid() where id = f.id;
  perform ficha_guardar(f.id, o, p_respuestas, true, p_visto, clock_timestamp());
  insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, motivo, autor_id, momento)
  select workspace_id, id, 'corregida', respuestas, motivo_, auth.uid(), clock_timestamp() from orden_fichas where id = f.id;
  perform revision_anotar(f.work_order_id, 'corregida', motivo_);
end $$;

create function public.revision_aprobar(p_orden uuid, p_visto timestamptz) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones := revision_para_gestionar(p_orden);
begin
  if x.estado <> 'pendiente' then raise exception 'Solo se aprueba una orden pendiente de revisión' using errcode = '23514';
  elsif x.actualizada_en is distinct from p_visto then raise exception 'La orden ha cambiado desde que la leíste. Actualiza y revísala de nuevo' using errcode = '23514';
  elsif not exists (select 1 from work_orders where id = p_orden and status = 'completed') then raise exception 'La orden no está terminada' using errcode = '23514';
  elsif exists (select 1 from orden_fichas where work_order_id = p_orden and estado <> 'entregada' and (obligatoria or motivo_devolucion is not null)) then
    raise exception 'Quedan partes o fichas sin entregar' using errcode = '23514';
  end if;
  update orden_revisiones set estado = 'aprobada', motivo = null, actualizada_en = clock_timestamp() where work_order_id = p_orden;
  perform revision_anotar(p_orden, 'aprobada');
end $$;

create function public.revision_reabrir(p_orden uuid, p_motivo text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones := revision_para_gestionar(p_orden); motivo_ text := nullif(btrim(p_motivo), '');
begin
  if x.estado <> 'aprobada' then raise exception 'La orden no está aprobada' using errcode = '23514';
  elsif motivo_ is null then raise exception 'Indica el motivo' using errcode = '23514';
  end if;
  update orden_revisiones set estado = 'pendiente', motivo = motivo_, actualizada_en = clock_timestamp() where work_order_id = p_orden;
  perform revision_anotar(p_orden, 'reabierta', motivo_);
end $$;

-- Permisos ------------------------------------------------------------------------------------------------------------------------------
do $$ declare t text; f regprocedure; begin
  foreach t in array array['ficha_versiones', 'orden_revisiones', 'orden_revision_historial'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ficha_versionar', 'orden_ficha_version',
    'revision_foto', 'revision_anotar', 'orden_a_revision', 'revision_marcar', 'revision_reentrada', 'revision_para_gestionar', 'revision_devolver', 'revision_corregir', 'revision_aprobar', 'revision_reabrir') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.revision_devolver(uuid, uuid[], text), public.revision_corregir(uuid, jsonb, text, timestamptz), public.revision_aprobar(uuid, timestamptz), public.revision_reabrir(uuid, text) to authenticated;
create policy lectura on public.ficha_versiones for select to authenticated using (public.permiso_interno(workspace_id, 'work_orders', 'read'));
create policy lectura on public.orden_revisiones for select to authenticated using (not public.is_external_portal_user(workspace_id) and exists (select 1 from public.work_orders w where w.id = work_order_id));
create policy lectura on public.orden_revision_historial for select to authenticated using (not public.is_external_portal_user(workspace_id) and exists (select 1 from public.work_orders w where w.id = work_order_id));
