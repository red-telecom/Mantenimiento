-- MR-063. El correo como otro canal de la misma bandeja, y vínculos con tickets además de incidencias y órdenes.
-- El remitente de un correo se puede falsificar: una dirección de correo no se verifica nunca, así que ni identifica ni recibe información,
-- y el agente no contesta por correo. La cuenta del buzón está en el servidor (variables BUZON_*), no en la base de datos.

-- 1. El canal «correo» ----------------------------------------------------------------------------------------------------------------------
alter table public.com_canales drop constraint com_canales_tipo_check, add constraint com_canales_tipo_check check (tipo in ('whatsapp', 'telegram', 'correo')),
  add constraint com_canales_correo_sin_agente check (tipo <> 'correo' or not agente),
  add column validez bigint, -- numeración del buzón (UIDVALIDITY); «ultimo» es el último correo leído
  add column consultado_en timestamptz,
  add column desde_en timestamptz not null default now(); -- desde cuándo se importa el correo: la conexión
alter table public.com_identidades drop constraint com_identidades_canal_check, add constraint com_identidades_canal_check check (canal in ('whatsapp', 'telegram', 'correo')),
  add constraint com_identidades_correo_sin_verificar check (canal <> 'correo' or verificada_en is null);
alter table public.com_mensajes drop constraint com_mensajes_canal_check, add constraint com_mensajes_canal_check check (canal in ('whatsapp', 'telegram', 'correo')),
  add column correo jsonb; -- asunto, identificador, hilo y destinatarios; solo en correos

-- La respuesta sigue el hilo del último correo recibido en la conversación.
create function public.com_hilo_correo() returns trigger language plpgsql set search_path = public, pg_temp as $$
declare a jsonb;
begin
  select correo into a from com_mensajes where conversacion_id = new.conversacion_id and canal = 'correo' and direccion = 'entrante' order by creado_en desc limit 1;
  new.correo := jsonb_strip_nulls(jsonb_build_object('asunto', regexp_replace('Re: ' || coalesce(nullif(a->>'asunto', ''), 'Sin asunto'), '^(Re:\s*)+', 'Re: ', 'i'),
    'responde_a', a->>'mensaje_id', 'referencias', nullif(btrim(concat_ws(' ', a->>'referencias', a->>'mensaje_id')), '')));
  return new;
end $$;
create trigger hilo_correo before insert on public.com_mensajes for each row when (new.canal = 'correo' and new.direccion = 'saliente') execute function public.com_hilo_correo();

create or replace function public.com_hilo(p_conversacion uuid, p_antes timestamptz default null) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform com_exigir(p_conversacion, 'read');
  return (select coalesce(jsonb_agg(x.fila order by x.creado_en), '[]') from (select m.creado_en, jsonb_build_object('id', m.id, 'direccion', m.direccion, 'canal', m.canal, 'autor', m.autor, 'persona', com_nombre(m.autor_id), 'texto', m.texto,
      'estado', m.estado, 'error', m.error, 'creado_en', m.creado_en, 'enviado_en', m.enviado_en, 'entregado_en', m.entregado_en, 'leido_en', m.leido_en, 'agente', m.agente, 'correo', m.correo,
      'adjuntos', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'nombre', a.nombre, 'mime', a.mime, 'tamano', a.tamano, 'ruta', a.ruta, 'estado', a.estado, 'transcripcion', a.transcripcion)), '[]') from com_adjuntos a where a.mensaje_id = m.id)) fila
    from com_mensajes m where m.conversacion_id = p_conversacion and (p_antes is null or m.creado_en < p_antes) order by m.creado_en desc limit 60) x);
end $$;

create or replace function public.com_recibir(p_canal text, p jsonb) returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare c com_canales; i com_identidades; v com_conversaciones; m uuid; conocida boolean; estado_ text; a jsonb;
begin
  select * into c from com_canales where tipo = p_canal and activo;
  if not found then return null; end if;
  perform pg_advisory_xact_lock(hashtextextended('com' || p_canal || (p->>'externo'), 0));
  if exists (select 1 from com_mensajes where canal = p_canal and externo_id = p->>'id') then return null; end if;
  select * into i from com_identidades where canal = p_canal and externo = p->>'externo' and activa;
  if not found then
    with k as (insert into com_contactos(workspace_id) values (c.workspace_id) returning id) insert into com_identidades(contacto_id, canal, externo, telefono, alias) select id, p_canal, p->>'externo', p->>'telefono', left(p->>'alias', 200) from k returning * into i;
  else update com_identidades set alias = coalesce(left(p->>'alias', 200), alias), telefono = coalesce(p->>'telefono', telefono) where id = i.id; end if;
  conocida := com_persona(i.id) is not null;
  -- Un desconocido no puede llenar la bandeja. Por correo todos lo son, también el sistema que avisa a ráfagas: el margen es mayor (el original sigue en el buzón).
  if not conocida and (select count(*) from com_mensajes x where x.identidad_id = i.id and x.direccion = 'entrante' and x.creado_en > now() - interval '1 hour') >= (case when p_canal = 'correo' then 200 else 30 end) then return null; end if;
  insert into com_conversaciones(workspace_id, contacto_id) values (c.workspace_id, i.contacto_id) on conflict (contacto_id) do nothing;
  select * into v from com_conversaciones where contacto_id = i.contacto_id for update;
  estado_ := case when v.atencion in ('asignada', 'persona') then v.atencion when v.sin_agente then 'persona' when v.atencion <> 'revision' and c.agente and conocida then 'agente' else 'revision' end;
  insert into com_mensajes(conversacion_id, direccion, canal, identidad_id, autor, autor_id, texto, externo_id, agente, correo)
  values (v.id, 'entrante', p_canal, i.id, 'contacto', com_persona(i.id), left(coalesce(p->>'texto', ''), 8000), p->>'id', case when estado_ = 'agente' and p->>'orden' is null then 'pendiente' else 'no' end, p->'correo') returning id into m;
  for a in select * from jsonb_array_elements(coalesce(p->'adjuntos', '[]')) loop
    insert into com_adjuntos(mensaje_id, nombre, mime, tamano, referencia, estado) values (m, left(coalesce(a->>'nombre', 'fichero'), 200), coalesce(a->>'mime', 'application/octet-stream'), (a->>'tamano')::int, a->'referencia', coalesce(a->>'estado', 'pendiente'));
  end loop;
  update com_conversaciones set atencion = estado_, pendiente = estado_ <> 'agente', ultimo_en = clock_timestamp(), responsable_id = case when v.atencion = 'resuelta' then null else responsable_id end where id = v.id;
  -- Por correo no se contesta solo nunca: respondería a direcciones falsificadas o a otros contestadores.
  if p_canal <> 'correo' and not conocida and estado_ = 'revision' and p->>'orden' is null and btrim(c.respuesta_desconocidos) <> '' and not exists (select 1 from com_mensajes where conversacion_id = v.id and autor = 'sistema' and creado_en > now() - interval '1 day') then
    insert into com_mensajes(conversacion_id, direccion, canal, identidad_id, autor, texto, estado) values (v.id, 'saliente', p_canal, i.id, 'sistema', c.respuesta_desconocidos, 'pendiente');
  end if;
  return jsonb_build_object('mensaje', m, 'conversacion', v.id);
end $$;

create or replace function public.com_salida_reservar(p_canal text) returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare c com_canales; m com_mensajes; i com_identidades;
begin
  perform pg_advisory_xact_lock(hashtextextended('com_salida' || p_canal, 0));
  update com_mensajes set estado = 'desconocido', error = 'No se sabe si ha llegado' where canal = p_canal and estado = 'enviando' and reservado_en < now() - interval '5 minutes';
  update com_mensajes set estado = 'cancelado', error = 'No ha salido en 24 horas' where canal = p_canal and estado = 'pendiente' and creado_en < now() - interval '1 day';
  select * into c from com_canales where tipo = p_canal and activo and estado = 'conectado';
  if not found or (select count(*) filter (where reservado_en > now() - interval '1 minute') >= c.por_minuto or count(*) filter (where reservado_en > now() - interval '1 hour') >= c.por_hora or count(*) >= c.por_dia
    from com_mensajes where canal = p_canal and reservado_en > now() - interval '1 day') then return null; end if;
  loop
    select x.* into m from com_mensajes x where x.canal = p_canal and x.estado = 'pendiente' and x.siguiente_en <= now()
      and not exists (select 1 from com_mensajes y where y.conversacion_id = x.conversacion_id and y.canal = p_canal and y.estado in ('pendiente', 'enviando') and y.creado_en < x.creado_en) order by x.creado_en limit 1 for update skip locked;
    if not found then return null; end if;
    select * into i from com_identidades where id = m.identidad_id and activa;
    exit when found;
    update com_mensajes set estado = 'cancelado', error = 'El contacto ya no tiene este canal' where id = m.id;
  end loop;
  update com_mensajes set estado = 'enviando', reservado_en = now(), intentos = intentos + 1 where id = m.id;
  return jsonb_build_object('id', m.id, 'externo', i.externo, 'texto', m.texto, 'intentos', m.intentos + 1, 'correo', m.correo,
    'adjunto', (select jsonb_build_object('ruta', a.ruta, 'nombre', a.nombre, 'mime', a.mime) from com_adjuntos a where a.mensaje_id = m.id limit 1));
end $$;

-- Desde dónde leer el buzón. Devuelve null si está apagado o si se acaba de mirar: un proveedor no admite entrar cada pocos segundos.
create function public.com_buzon() returns jsonb language sql set search_path = public, pg_temp as $$
  update com_canales set consultado_en = now() where tipo = 'correo' and activo and coalesce(consultado_en, '-infinity') < now() - interval '1 minute'
  returning jsonb_build_object('desde', ultimo + 1, 'validez', validez, 'conectado', desde_en) $$;
create function public.com_buzon_avanzar(p_validez bigint, p_uid bigint) returns void language sql set search_path = public, pg_temp as $$
  update com_canales set ultimo = case when validez is distinct from p_validez then p_uid else greatest(ultimo, p_uid) end, validez = p_validez, ultimo_en = now() where tipo = 'correo' $$;

create or replace function public.com_canales_panel(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not permiso_interno(p_workspace, 'channels_admin', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return jsonb_build_object('administra', permiso_interno(p_workspace, 'channels_admin', 'write'), 'ia', to_jsonb(array(select funcion from ia_funciones where workspace_id = p_workspace and ia_lista(p_workspace, funcion))),
    'canales', (select jsonb_agg(coalesce(to_jsonb(c) - 'clave_cifrada' - 'ultimo' - 'ultimo_en' - 'validez' - 'consultado_en' - 'desde_en' || jsonb_build_object('vinculadas', (select count(*) from com_identidades i join com_contactos k on k.id = i.contacto_id where i.canal = c.tipo and k.workspace_id = p_workspace and com_persona(i.id) is not null),
        'hoy', (select count(*) from com_mensajes m where m.canal = c.tipo and m.creado_en > now() - interval '1 day'), 'en_cola', (select count(*) from com_mensajes m where m.canal = c.tipo and m.estado = 'pendiente'),
        'fallidos', (select count(*) from com_mensajes m where m.canal = c.tipo and m.estado in ('fallido', 'desconocido') and m.creado_en > now() - interval '7 days')), jsonb_build_object('tipo', t, 'estado', 'sin_configurar', 'activo', false)) order by n)
      from unnest(array['whatsapp', 'telegram', 'correo']) with ordinality u(t, n) left join com_canales c on c.tipo = t and c.workspace_id = p_workspace));
end $$;

-- El correo no se vincula a una persona: no hay código ni aparece en «Mis canales».
create or replace function public.com_codigo(p_workspace uuid, p_canal text) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare r text := replace(gen_random_uuid()::text, '-', '');
begin
  if not is_workspace_member(p_workspace) or is_external_portal_user(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_canal = 'correo' then raise exception 'El correo no se puede vincular: el remitente se puede falsificar' using errcode = '23514'; end if;
  if not exists (select 1 from com_canales where workspace_id = p_workspace and tipo = p_canal and activo) then raise exception 'Este canal está desactivado' using errcode = '23514'; end if;
  insert into com_codigos values (auth.uid(), p_canal, p_workspace, sha256(r::bytea), now() + interval '10 minutes')
  on conflict (user_id, canal) do update set workspace_id = excluded.workspace_id, codigo = excluded.codigo, caduca = excluded.caduca;
  return r;
end $$;
create or replace function public.com_mis_canales(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not is_workspace_member(p_workspace) or is_external_portal_user(p_workspace) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('tipo', c.tipo, 'cuenta', c.cuenta, 'agente', c.agente, 'vinculado', i.alias_, 'desde', i.verificada_en) order by c.tipo desc), '[]') from com_canales c
    left join lateral (select coalesce(i.telefono, i.alias, 'vinculado') alias_, i.verificada_en from com_identidades i join com_contactos k on k.id = i.contacto_id where i.canal = c.tipo and i.activa and i.verificada_en is not null and k.user_id = auth.uid() and k.workspace_id = p_workspace limit 1) i on true
    where c.workspace_id = p_workspace and c.tipo <> 'correo' and c.activo and c.cuenta is not null);
end $$;

-- 2. Ficheros que no se descargaron: volver a pedirlos al canal -----------------------------------------------------------------------------
create function public.com_reintentar_adjunto(p_adjunto uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform com_exigir((select m.conversacion_id from com_adjuntos a join com_mensajes m on m.id = a.mensaje_id where a.id = p_adjunto), 'write');
  update com_adjuntos set estado = 'pendiente', intentos = 0, reservado_en = null where id = p_adjunto and estado = 'fallido' and referencia is not null;
end $$;

-- 3. Vínculos con tickets -------------------------------------------------------------------------------------------------------------------
alter table public.com_vinculos add column ticket_id uuid references public.tickets(id) on delete cascade,
  drop constraint com_vinculos_check, add constraint com_vinculos_check check (num_nonnulls(incidencia_id, orden_id, ticket_id) = 1),
  add unique (conversacion_id, ticket_id);
create index com_vinculos_ticket on public.com_vinculos (ticket_id);
-- La misma regla que la política de lectura de «tickets».
create function public.com_ve_ticket(t public.tickets) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select has_workspace_module_permission(t.workspace_id, 'work_orders', 'read') and not solo_trabajo_asignado(t.workspace_id) and not is_external_portal_user(t.workspace_id) $$;

create or replace function public.com_vincular(p_conversacion uuid, p_tipo text, p_entidad uuid, p_quitar boolean default false) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare ws uuid := com_exigir(p_conversacion, 'write'); nombre text;
begin
  if p_tipo = 'incidencia' then select 'INC-' || numero into nombre from incidencias where id = p_entidad and workspace_id = ws and ve_incidencia(ws, id);
  elsif p_tipo = 'orden' then select number into nombre from work_orders o where id = p_entidad and workspace_id = ws and com_ve_orden(o);
  elsif p_tipo = 'ticket' then select 'Ticket ' || coalesce(id_externo, left(asunto, 60)) into nombre from tickets t where id = p_entidad and workspace_id = ws and com_ve_ticket(t); end if;
  if nombre is null then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_quitar then delete from com_vinculos where conversacion_id = p_conversacion and p_entidad in (incidencia_id, orden_id, ticket_id);
  else insert into com_vinculos(conversacion_id, incidencia_id, orden_id, ticket_id) values (p_conversacion, case when p_tipo = 'incidencia' then p_entidad end, case when p_tipo = 'orden' then p_entidad end, case when p_tipo = 'ticket' then p_entidad end) on conflict do nothing; end if;
  if found then insert into com_eventos(conversacion_id, suceso, detalle) values (p_conversacion, case when p_quitar then 'desvincular' else 'vincular' end, nombre); end if;
end $$;

create or replace function public.com_historial(p_workspace uuid, p_tipo text, p_entidad uuid) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(com_fila(v) order by v.ultimo_en desc), '[]') from com_conversaciones v where v.workspace_id = p_workspace and com_ve(v.id, 'read') and case p_tipo
    when 'persona' then exists (select 1 from com_contactos c where c.id = v.contacto_id and c.user_id = p_entidad)
    when 'incidencia' then ve_incidencia(p_workspace, p_entidad) and exists (select 1 from com_vinculos x where x.conversacion_id = v.id
      and (x.incidencia_id = p_entidad or x.orden_id in (select id from work_orders where incidencia_id = p_entidad) or x.ticket_id = (select ticket_id from incidencias where id = p_entidad)))
    when 'ticket' then exists (select 1 from com_vinculos x join tickets t on t.id = x.ticket_id where x.conversacion_id = v.id and t.id = p_entidad and com_ve_ticket(t))
    else exists (select 1 from com_vinculos x join work_orders o on o.id = x.orden_id where x.conversacion_id = v.id and o.id = p_entidad and com_ve_orden(o)) end $$;

create or replace function public.com_conversacion(p_conversacion uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v com_conversaciones; c com_contactos;
begin
  perform com_exigir(p_conversacion, 'read');
  select * into v from com_conversaciones where id = p_conversacion; select * into c from com_contactos where id = v.contacto_id;
  return com_fila(v) || jsonb_build_object('escribe', com_ve(v.id, 'write'), 'alias', c.nombre, 'vendor_id', c.vendor_id, 'sin_agente', v.sin_agente,
    'correo', (select email from users where id = c.user_id), 'telefono', (select phone_number from users where id = c.user_id),
    'rol', (select coalesce(t.name, m.role::text) from workspace_members m left join workspace_role_templates t on t.id = m.role_template_id where m.workspace_id = v.workspace_id and m.user_id = c.user_id),
    'identidades', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'canal', i.canal, 'telefono', i.telefono, 'alias', i.alias, 'verificada', com_persona(i.id) is not null, 'activa', i.activa,
      'disponible', i.activa and exists (select 1 from com_canales k where k.tipo = i.canal and k.workspace_id = v.workspace_id and k.activo)) order by i.activa desc, i.canal), '[]') from com_identidades i where i.contacto_id = c.id),
    'agente_disponible', exists (select 1 from com_identidades i join com_canales k on k.tipo = i.canal and k.workspace_id = v.workspace_id and k.activo and k.agente where i.contacto_id = c.id and com_persona(i.id) is not null),
    'cuadrillas', (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'nombre', k.nombre, 'contrata', (select company_name from vendors where id = k.vendor_id),
      'zonas', (select coalesce(jsonb_agg(z.nombre order by z.nombre), '[]') from cuadrilla_zonas cz join zonas z on z.id = cz.zona_id where cz.cuadrilla_id = k.id)) order by k.nombre), '[]')
      from cuadrilla_miembros m join cuadrillas k on k.id = m.cuadrilla_id where m.user_id = c.user_id and k.workspace_id = v.workspace_id and k.activa),
    'contrata', (select company_name from vendors where id = c.vendor_id),
    'vinculos', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'tipo', case when i.id is not null then 'incidencia' when o.id is not null then 'orden' else 'ticket' end, 'entidad', coalesce(i.id, o.id, t.id),
        'numero', coalesce('INC-' || i.numero, o.number, t.id_externo, 'Ticket'), 'titulo', coalesce(i.titulo, o.title, t.asunto), 'estado', coalesce(i.estado, o.status::text, t.estado)) order by x.creado_en desc), '[]')
      from com_vinculos x left join incidencias i on i.id = x.incidencia_id and ve_incidencia(i.workspace_id, i.id) left join work_orders o on o.id = x.orden_id and com_ve_orden(o)
        left join tickets t on t.id = x.ticket_id and com_ve_ticket(t) where x.conversacion_id = v.id and (i.id is not null or o.id is not null or t.id is not null)),
    'trabajos', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'numero', o.number, 'titulo', o.title, 'estado', o.status, 'incidencia_id', o.incidencia_id) order by o.created_at desc), '[]') from (select * from work_orders o where c.user_id is not null and o.workspace_id = v.workspace_id
      and o.status not in ('completed', 'cancelled') and (o.assigned_to = c.user_id or o.cuadrilla_id in (select cuadrilla_id from cuadrilla_miembros where user_id = c.user_id)) and com_ve_orden(o) order by o.created_at desc limit 10) o),
    'eventos', (select coalesce(jsonb_agg(jsonb_build_object('momento', e.momento, 'persona', com_nombre(e.autor_id), 'suceso', e.suceso, 'detalle', e.detalle) order by e.momento desc), '[]') from (select * from com_eventos where conversacion_id = v.id order by momento desc limit 30) e),
    'personas', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'nombre', com_nombre(p.id)) order by com_nombre(p.id)), '[]') from users p where com_puede_atender(v.workspace_id, p.id)));
end $$;

-- «create or replace» conserva los permisos; solo hay que dárselos a lo nuevo.
do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('com_hilo_correo', 'com_buzon', 'com_buzon_avanzar', 'com_reintentar_adjunto', 'com_ve_ticket') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $$;
grant execute on function public.com_reintentar_adjunto(uuid) to authenticated;
