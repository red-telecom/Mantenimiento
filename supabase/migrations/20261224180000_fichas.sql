-- MR-030. Fichas técnicas: qué hay que medir y fotografiar en cada trabajo. La oficina las define; no se supone ninguna exigencia.
-- Cada orden guarda su copia: cambiar la ficha después no altera lo que se pidió ni lo que se respondió.
create table public.fichas_tecnicas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> '' and length(nombre) <= 200),
  tipo_id uuid, -- también vale para sus subtipos; nulo: cualquier orden
  obligatoria boolean not null default true, -- la orden no se termina sin entregarla
  campos jsonb not null, -- [{"clave", "texto", "clase", "obligatorio", "unidad", "minimo", "maximo", "opciones"}]
  activa boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, id),
  foreign key (workspace_id, tipo_id) references public.tipos_infraestructura(workspace_id, id)
);
create unique index fichas_tecnicas_nombre on public.fichas_tecnicas (workspace_id, lower(btrim(nombre)));
create table public.orden_fichas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  work_order_id uuid not null references public.work_orders(id) on delete cascade,
  ficha_id uuid not null,
  nombre text not null,
  obligatoria boolean not null,
  campos jsonb not null,
  respuestas jsonb not null default '{}',
  estado text not null default 'borrador' check (estado in ('borrador', 'entregada')),
  motivo_devolucion text,
  guardada_por uuid references public.users(id),
  guardada_en timestamptz,
  created_at timestamptz not null default now(),
  unique (work_order_id, ficha_id),
  unique (workspace_id, id),
  foreign key (workspace_id, ficha_id) references public.fichas_tecnicas(workspace_id, id)
);
create table public.orden_ficha_historial (
  id bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  orden_ficha_id uuid not null,
  accion text not null check (accion in ('borrador', 'entregada', 'devuelta')),
  respuestas jsonb not null,
  motivo text,
  autor_id uuid references public.users(id),
  momento timestamptz not null,
  foreign key (workspace_id, orden_ficha_id) references public.orden_fichas(workspace_id, id) on delete cascade
);
create index orden_ficha_historial_ficha on public.orden_ficha_historial (orden_ficha_id, id);

create function public.ficha_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare c jsonb; claves text[] := '{}';
begin
  if jsonb_typeof(new.campos) is distinct from 'array' or jsonb_array_length(new.campos) not between 1 and 100 then
    raise exception 'La ficha necesita entre 1 y 100 datos' using errcode = '23514';
  end if;
  for c in select * from jsonb_array_elements(new.campos) loop
    if jsonb_typeof(c) <> 'object' or coalesce(c->>'clave', '') !~ '^[a-z0-9-]{1,40}$' or c->>'clave' = any (claves) or jsonb_typeof(c->'obligatorio') is distinct from 'boolean'
       or coalesce(c->>'clase', '') not in ('numero', 'texto', 'opcion', 'si_no', 'foto') then
      raise exception 'Hay un dato mal definido' using errcode = '23514';
    elsif length(btrim(coalesce(c->>'texto', ''))) not between 1 and 300 then raise exception 'Hay un dato sin nombre' using errcode = '23514';
    elsif c->>'clase' = 'opcion' and (jsonb_typeof(c->'opciones') is distinct from 'array' or jsonb_array_length(c->'opciones') < 2
       or exists (select 1 from jsonb_array_elements(c->'opciones') x where jsonb_typeof(x) <> 'string' or btrim(x #>> '{}') = '')) then
      raise exception '«%» necesita al menos dos opciones', c->>'texto' using errcode = '23514';
    elsif coalesce(jsonb_typeof(c->'minimo'), 'null') not in ('null', 'number') or coalesce(jsonb_typeof(c->'maximo'), 'null') not in ('null', 'number')
       or (c->>'minimo')::numeric > (c->>'maximo')::numeric then
      raise exception 'Los límites de «%» no son válidos', c->>'texto' using errcode = '23514';
    end if;
    claves := claves || (c->>'clave');
  end loop;
  return new;
end $$;
create trigger valida before insert or update on public.fichas_tecnicas for each row execute function public.ficha_valida();
create trigger actualizado before update on public.fichas_tecnicas for each row execute function public.update_updated_at_column();
create trigger auditoria after insert or update or delete on public.fichas_tecnicas for each row execute function public.auditar_configuracion();

-- Pone en la orden las fichas de su infraestructura. Si cambia el tipo, quita las que ya no tocan y nadie ha empezado.
create function public.orden_poner_fichas() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status in ('completed', 'cancelled') then return null; end if;
  if tg_op = 'UPDATE' then
    delete from orden_fichas o using fichas_tecnicas f where o.work_order_id = new.id and f.id = o.ficha_id and f.tipo_id is not null and o.guardada_en is null
      and f.tipo_id not in (with recursive t as (select id, superior_id from tipos_infraestructura where id = new.tipo_id union select s.id, s.superior_id from tipos_infraestructura s join t on s.id = t.superior_id) select id from t);
  end if;
  insert into orden_fichas(workspace_id, work_order_id, ficha_id, nombre, obligatoria, campos)
  select new.workspace_id, new.id, f.id, btrim(f.nombre), f.obligatoria, f.campos from fichas_tecnicas f where f.workspace_id = new.workspace_id and f.activa and (f.tipo_id is null
    or f.tipo_id in (with recursive t as (select id, superior_id from tipos_infraestructura where id = new.tipo_id union select s.id, s.superior_id from tipos_infraestructura s join t on s.id = t.superior_id) select id from t))
  on conflict (work_order_id, ficha_id) do nothing;
  return null;
end $$;
create trigger fichas_alta after insert on public.work_orders for each row execute function public.orden_poner_fichas();
create trigger fichas_cambio after update of tipo_id, incidencia_id on public.work_orders for each row when (new.tipo_id is distinct from old.tipo_id) execute function public.orden_poner_fichas();

-- La infraestructura se conoce a veces después de emitir la orden: la orden abierta sigue a su incidencia.
create function public.incidencia_tipo_a_ordenes() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update work_orders set tipo_id = new.tipo_id where incidencia_id = new.id and tipo_id is not distinct from old.tipo_id and status not in ('completed', 'cancelled');
  return null;
end $$;
create trigger tipo_a_ordenes after update of tipo_id on public.incidencias for each row when (new.tipo_id is distinct from old.tipo_id) execute function public.incidencia_tipo_a_ordenes();

create function public.orden_fichas_completas() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare n text;
begin
  select nombre into n from orden_fichas where work_order_id = new.id and obligatoria and estado <> 'entregada' order by created_at, nombre limit 1;
  if found then raise exception 'Falta entregar la ficha «%»', n using errcode = '23514'; end if;
  return new;
end $$;
create trigger fichas_completas before update of status on public.work_orders for each row
  when (new.status = 'completed' and old.status <> 'completed') execute function public.orden_fichas_completas();

-- Una medida fuera de los límites se admite: es lo que hay en la calle. La oficina la ve señalada.
create function public.ficha_guardar(p_ficha uuid, p_orden work_orders, p_respuestas jsonb, p_entregar boolean, p_visto timestamptz, p_momento timestamptz) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare f orden_fichas; c jsonb; v jsonb; r jsonb := '{}'; bien boolean;
begin
  select * into f from orden_fichas where id = p_ficha and work_order_id = p_orden.id for update;
  if not found then raise exception 'Esa ficha ya no está en la orden' using errcode = '23514';
  elsif p_orden.status not in ('issued', 'in_progress', 'on_hold') then raise exception 'La orden ya no admite cambios en sus fichas' using errcode = '23514';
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
  update orden_fichas set respuestas = r, estado = case when p_entregar then 'entregada' else 'borrador' end, guardada_por = auth.uid(), guardada_en = p_momento,
    motivo_devolucion = case when p_entregar then null else motivo_devolucion end where id = f.id;
  insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, autor_id, momento)
  values (f.workspace_id, f.id, case when p_entregar then 'entregada' else 'borrador' end, r, auth.uid(), p_momento);
end $$;

-- La oficina devuelve una ficha para corregirla. Lo entregado queda en el historial.
create function public.ficha_devolver(p_ficha uuid, p_motivo text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare f orden_fichas; o work_orders;
begin
  select * into f from orden_fichas where id = p_ficha;
  if not found or not coalesce(gestiona_incidencias(f.workspace_id), false) then raise exception 'Ficha no disponible' using errcode = '42501'; end if;
  select * into o from work_orders where id = f.work_order_id for update;
  select * into f from orden_fichas where id = p_ficha for update;
  if f.estado <> 'entregada' or o.status in ('completed', 'cancelled') then raise exception 'Solo se devuelve una ficha entregada de una orden abierta' using errcode = '23514';
  elsif nullif(btrim(p_motivo), '') is null then raise exception 'Indica el motivo' using errcode = '23514'; end if;
  update orden_fichas set estado = 'borrador', motivo_devolucion = btrim(p_motivo), guardada_por = auth.uid(), guardada_en = clock_timestamp() where id = f.id;
  insert into orden_ficha_historial(workspace_id, orden_ficha_id, accion, respuestas, motivo, autor_id, momento)
  values (f.workspace_id, f.id, 'devuelta', f.respuestas, btrim(p_motivo), auth.uid(), clock_timestamp());
end $$;

-- Igual que en 20261224140000, con la operación «ficha».
alter table public.campo_operaciones drop constraint campo_operaciones_tipo_check, add constraint campo_operaciones_tipo_check check (tipo in ('estado', 'responder', 'punto', 'nota', 'ficha'));
create or replace function public.campo_aplicar(p_clave uuid, p_orden uuid, p_tipo text, p_datos jsonb, p_momento timestamptz) returns text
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
  elsif p_tipo = 'ficha' then
    perform ficha_guardar((p_datos->>'ficha')::uuid, o, p_datos->'respuestas', (p_datos->>'entregar')::boolean, (p_datos->>'visto')::timestamptz, momento_);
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

do $$ declare t text; f regprocedure; begin
  foreach t in array array['fichas_tecnicas', 'orden_fichas', 'orden_ficha_historial'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('ficha_valida', 'orden_poner_fichas', 'incidencia_tipo_a_ordenes', 'orden_fichas_completas', 'ficha_guardar', 'ficha_devolver') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.ficha_devolver(uuid, text) to authenticated;
grant insert, update, delete on public.fichas_tecnicas to authenticated;
create policy lectura on public.fichas_tecnicas for select to authenticated using (public.permiso_interno(workspace_id, 'work_orders', 'read'));
create policy alta on public.fichas_tecnicas for insert to authenticated with check (public.gestiona_incidencias(workspace_id));
create policy cambio on public.fichas_tecnicas for update to authenticated using (public.gestiona_incidencias(workspace_id)) with check (public.gestiona_incidencias(workspace_id));
create policy baja on public.fichas_tecnicas for delete to authenticated using (public.gestiona_incidencias(workspace_id));
create policy lectura on public.orden_fichas for select to authenticated using (not public.is_external_portal_user(workspace_id) and exists (select 1 from public.work_orders w where w.id = work_order_id));
create policy lectura on public.orden_ficha_historial for select to authenticated using (exists (select 1 from public.orden_fichas f where f.id = orden_ficha_id));
