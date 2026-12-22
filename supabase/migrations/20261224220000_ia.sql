-- MR-058 a MR-061. Administración de inteligencia artificial: conexiones con proveedores, modelos por función, límites, consumo y tarifa.
-- Las tablas no se leen desde la aplicación: todo pasa por funciones que comprueban quién pregunta. Llamar a un proveedor es cosa de la función «ia».
-- El coste de adquisición y el multiplicador solo los ve quien está en ia_operadores, que se nombra desde el servidor.

-- 1. Permiso propio --------------------------------------------------------------------------------------------------------------------------
alter function public.seed_default_workspace_role_templates(uuid, uuid) rename to plantillas_ingenieria;
create function public.seed_default_workspace_role_templates(p_workspace_id uuid, p_created_by uuid default null) returns void language plpgsql set search_path = public, pg_temp as $$
begin
  perform plantillas_ingenieria(p_workspace_id, p_created_by);
  update workspace_role_templates set module_permissions = module_permissions || jsonb_build_object('ai_admin', case when name in ('Administrador principal', 'Administrador') then 'write' else 'none' end)
  where workspace_id = p_workspace_id and is_system;
end $$;
select public.seed_default_workspace_role_templates(id, owner_id) from public.workspaces;

-- 2. Tablas ----------------------------------------------------------------------------------------------------------------------------------
create table public.ia_operadores (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  primary key (workspace_id, user_id)
);
comment on table public.ia_operadores is 'Quién presta el servicio de IA y ve costes y tarifa. Se nombra solo desde el servidor (operador-ia.sh).';

create table public.ia_conexiones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  tipo text not null check (tipo in ('openrouter', 'opencode_go', 'openai', 'anthropic', 'gemini', 'deepseek', 'compatible')),
  gestion text not null check (gestion in ('operador', 'propia')), -- de quien presta el servicio o con clave del cliente
  nombre text not null check (btrim(nombre) <> '' and length(nombre) <= 100),
  url text check (length(url) <= 300 and url ~ '^https?://'),
  clave_cifrada text, clave_pista text, -- cifrada por la función «ia» con una clave que no está en la base de datos
  estado text not null default 'sin_verificar' check (estado in ('sin_verificar', 'correcta', 'error')), error text, comprobada_en timestamptz, catalogo_en timestamptz,
  activa boolean not null default false,
  autorizada boolean not null default false, autorizada_por uuid references public.users(id), autorizada_en timestamptz, -- puede recibir información de la red
  sin_retencion boolean not null default true, proveedores text[] not null default '{}', -- solo OpenRouter: qué proveedores finales admite
  condiciones text, condiciones_por uuid references public.users(id), condiciones_en timestamptz,
  created_at timestamptz not null default now(),
  check ((tipo = 'compatible') = (url is not null)),
  constraint activa_con_clave check (not activa or (clave_cifrada is not null and estado <> 'sin_verificar')),
  constraint condiciones_verificadas check (not activa or tipo <> 'opencode_go' or condiciones_en is not null)
);
create index ia_conexiones_empresa on public.ia_conexiones (workspace_id);

create table public.ia_modelos (
  id uuid primary key default gen_random_uuid(),
  conexion_id uuid not null references public.ia_conexiones(id) on delete cascade,
  modelo text not null, nombre text not null,
  habilitado boolean not null default false, disponible boolean not null default true,
  contexto int, salida_max int, capacidades text[] not null default '{}' check (capacidades <@ '{texto,imagen,json,vectores}'),
  -- Dólares por unidad publicados o anotados a mano. Sirven para reservar y limitar; nunca se dan por coste cobrado.
  precio_entrada numeric check (precio_entrada >= 0), precio_salida numeric check (precio_salida >= 0), precio_peticion numeric not null default 0 check (precio_peticion >= 0),
  gratuito boolean generated always as (coalesce(precio_entrada = 0 and precio_salida = 0 and precio_peticion = 0, false)) stored,
  actualizado_en timestamptz not null default now(),
  unique (conexion_id, modelo)
);

create table public.ia_funciones (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  funcion text not null check (funcion in ('consulta', 'diagnostico', 'vision', 'clasificacion', 'busqueda', 'documental', 'informes')),
  activa boolean not null default false,
  gratuitos_primero boolean not null default true, permite_pago boolean not null default false,
  capacidades text[] not null check (capacidades <@ '{texto,imagen,json,vectores}'),
  max_entrada int not null check (max_entrada between 100 and 1000000), max_salida int not null check (max_salida between 0 and 64000), -- tokens
  max_segundos int not null check (max_segundos between 5 and 120),
  max_coste numeric check (max_coste > 0), max_mes numeric check (max_mes > 0), -- euros
  similitud numeric not null default 0.5 check (similitud between 0 and 1), -- solo búsqueda por significado
  primary key (workspace_id, funcion)
);
create table public.ia_candidatos (
  workspace_id uuid not null, funcion text not null,
  modelo_id uuid not null references public.ia_modelos(id) on delete cascade,
  prioridad int not null,
  primary key (workspace_id, funcion, modelo_id),
  foreign key (workspace_id, funcion) references public.ia_funciones(workspace_id, funcion) on delete cascade
);
create table public.ia_presupuestos (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade,
  limite_mes numeric not null check (limite_mes >= 0), avisos int[] not null default '{50,80,100}' check (array_length(avisos, 1) <= 10 and 0 < all (avisos) and 100 >= all (avisos))
);
create table public.ia_avisos_enviados (
  workspace_id uuid not null references public.workspaces(id) on delete cascade, mes date not null, limite numeric not null, umbral int not null,
  primary key (workspace_id, mes, limite, umbral)
);
-- Cada cambio de tarifa es una fila nueva: lo ya consumido conserva la suya.
create table public.ia_tarifas (
  id bigint generated always as identity primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  multiplicador numeric not null check (multiplicador between 0 and 100), nota text check (length(nota) <= 500),
  desde timestamptz not null default clock_timestamp(), autor_id uuid references public.users(id)
);
create table public.ia_cambios (moneda text not null, fecha date not null, euros numeric not null check (euros > 0), primary key (moneda, fecha));
comment on table public.ia_cambios is 'Euros por unidad, del tipo de referencia diario del Banco Central Europeo.';

create table public.ia_operaciones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  peticion uuid not null, intento int not null, -- una petición puede probar varios modelos
  usuario_id uuid references public.users(id), -- vacío: tarea del servidor
  funcion text not null, gestion text not null, tipo text not null,
  conexion_id uuid references public.ia_conexiones(id) on delete set null, modelo_id uuid references public.ia_modelos(id) on delete set null,
  modelo text not null, -- el que ha respondido; hasta entonces, el pedido
  proveedor text, id_externo text,
  estado text not null default 'en_curso' check (estado in ('en_curso', 'correcta', 'fallida')), error text,
  tokens_entrada int, tokens_salida int,
  coste_estado text not null default 'pendiente' check (coste_estado in ('pendiente', 'definitivo', 'proveedor', 'sin_cargo')), -- proveedor: lo factura directamente al cliente
  coste numeric check (coste >= 0), moneda text, cambio numeric, cambio_fecha date, coste_euros numeric, coste_fuente text check (coste_fuente in ('respuesta', 'consulta', 'manual')),
  consumo_incluido numeric, -- lo que cuenta dentro de una suscripción; no es dinero cobrado
  multiplicador numeric, importe numeric,
  computo numeric not null check (computo >= 0), -- euros que cuentan para los límites: la reserva y, al terminar, el importe o la estimación
  gratuito boolean not null,
  duracion_ms int, created_at timestamptz not null default now(), terminada_en timestamptz, conciliada_en timestamptz,
  unique (peticion, intento),
  check (coste_estado <> 'definitivo' or (coste is not null and coste_euros is not null and importe is not null))
);
create unique index ia_operaciones_en_curso on public.ia_operaciones (peticion) where estado = 'en_curso';
create index ia_operaciones_empresa on public.ia_operaciones (workspace_id, created_at desc);
create index ia_operaciones_pendientes on public.ia_operaciones (created_at) where coste_estado = 'pendiente';

create extension if not exists vector with schema extensions;
create table public.conocimiento_vectores (
  fragmento_id uuid primary key references public.conocimiento_fragmentos(id) on delete cascade,
  modelo_id uuid not null references public.ia_modelos(id) on delete cascade, vector extensions.vector not null
);

do $$ declare t text; begin
  foreach t in array array['ia_operadores', 'ia_conexiones', 'ia_modelos', 'ia_funciones', 'ia_candidatos', 'ia_presupuestos', 'ia_avisos_enviados', 'ia_tarifas', 'ia_cambios', 'ia_operaciones', 'conocimiento_vectores'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- La auditoría la ven los administradores: sin la clave cifrada y sin la tarifa.
create function public.ia_auditar() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare a jsonb := to_jsonb(old) - 'clave_cifrada'; n jsonb := to_jsonb(new) - 'clave_cifrada'; f jsonb := coalesce(to_jsonb(new), to_jsonb(old));
begin
  if auth.uid() is not null and a is distinct from n and exists (select 1 from workspaces where id = (f->>'workspace_id')::uuid) then
    insert into settings_audit_events(workspace_id, actor_user_id, target_type, target_id, event_type, before_data, after_data)
    values ((f->>'workspace_id')::uuid, auth.uid(), tg_table_name, coalesce(f->>'id', f->>'funcion', f->>'workspace_id'), lower(tg_op), a, n);
  end if;
  return null;
end $$;
create trigger auditoria after insert or update or delete on public.ia_conexiones for each row execute function public.ia_auditar();
create trigger auditoria after insert or update or delete on public.ia_funciones for each row execute function public.ia_auditar();
create trigger auditoria after insert or update or delete on public.ia_presupuestos for each row execute function public.ia_auditar();

-- 3. Quién puede qué -------------------------------------------------------------------------------------------------------------------------
create function public.ia_opera(p_workspace uuid) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select is_workspace_member(p_workspace) and exists (select 1 from ia_operadores where workspace_id = p_workspace and user_id = auth.uid()) $$;
create function public.ia_exigir(p_workspace uuid, p_que text) returns void language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not coalesce(case p_que when 'ver' then permiso_interno(p_workspace, 'ai_admin', 'read') or ia_opera(p_workspace) when 'administrar' then permiso_interno(p_workspace, 'ai_admin', 'write')
      when 'operar' then ia_opera(p_workspace) end, false) then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
end $$;
-- La conexión de quien presta el servicio la configura esa persona; las demás, quien administra.
create function public.ia_exigir_conexion(p_id uuid) returns void language plpgsql stable security definer set search_path = public, pg_temp as $$
declare c ia_conexiones;
begin
  select * into c from ia_conexiones where id = p_id;
  perform ia_exigir(c.workspace_id, case c.gestion when 'operador' then 'operar' else 'administrar' end);
end $$;

-- 4. Cálculos comunes ------------------------------------------------------------------------------------------------------------------------
create function public.ia_mes(p timestamptz) returns date language sql stable set search_path = public, pg_temp as $$ select date_trunc('month', p at time zone 'Europe/Madrid')::date $$;
-- El BCE no publica en fin de semana ni festivos: vale el último, si no tiene más de diez días.
create function public.ia_cambio(p_moneda text) returns setof public.ia_cambios language sql stable set search_path = public, pg_temp as $$
  select * from ia_cambios where moneda = p_moneda and fecha between hoy() - 10 and hoy() order by fecha desc limit 1 $$;
create function public.ia_multiplicador(p_workspace uuid) returns numeric language sql stable set search_path = public, pg_temp as $$
  select multiplicador from ia_tarifas where workspace_id = p_workspace and desde <= clock_timestamp() order by desde desc, id desc limit 1 $$;
create function public.ia_gastado(p_workspace uuid, p_funcion text default null) returns numeric language sql stable set search_path = public, pg_temp as $$
  select coalesce(sum(computo), 0) from ia_operaciones where workspace_id = p_workspace and (p_funcion is null or funcion = p_funcion)
    and created_at >= ia_mes(now())::timestamp at time zone 'Europe/Madrid' $$;

-- Modelos de una función en el orden en que se prueban. «motivo» explica por qué uno no se puede usar.
create function public.ia_candidatas(p_workspace uuid, p_funcion text) returns table (modelo_id uuid, orden bigint, motivo text) language sql stable set search_path = public, pg_temp as $$
  select m.id, row_number() over (order by (f.gratuitos_primero and m.gratuito) desc, k.prioridad), case
    when not c.activa then 'La conexión está desactivada'
    when c.estado = 'error' then 'La última comprobación de la conexión falló'
    when not c.autorizada then 'La conexión no está autorizada para recibir información de la red'
    when not m.habilitado then 'El modelo no está habilitado'
    when not m.disponible then 'El proveedor ya no ofrece este modelo'
    when not f.capacidades <@ m.capacidades then 'Le faltan capacidades: ' || (select string_agg(x, ', ') from unnest(f.capacidades) x where x <> all (m.capacidades))
    when m.gratuito then null
    when not f.permite_pago then 'La función no admite modelos de pago'
    when m.precio_entrada is null or m.precio_salida is null then 'No tiene precio de referencia y no se puede limitar su gasto'
    when not exists (select 1 from ia_presupuestos where workspace_id = p_workspace) then 'Falta el presupuesto mensual'
    when c.gestion = 'operador' and ia_multiplicador(p_workspace) is null then 'Falta la tarifa del servicio'
    when not exists (select 1 from ia_cambio('USD')) then 'Falta el cambio de moneda del día'
  end from ia_funciones f join ia_candidatos k using (workspace_id, funcion) join ia_modelos m on m.id = k.modelo_id join ia_conexiones c on c.id = m.conexion_id and c.workspace_id = f.workspace_id
  where f.workspace_id = p_workspace and f.funcion = p_funcion $$;
create function public.ia_lista(p_workspace uuid, p_funcion text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from ia_funciones where workspace_id = p_workspace and funcion = p_funcion and activa) and exists (select 1 from ia_candidatas(p_workspace, p_funcion) where motivo is null) $$;
-- Funciones que puede usar cualquiera del equipo: la aplicación solo enseña lo que funciona.
create function public.ia_disponibles(p_workspace uuid) returns text[] language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(array_agg(funcion), '{}') from ia_funciones where workspace_id = p_workspace and permiso_interno(p_workspace, 'projects', 'read') and ia_lista(p_workspace, funcion) $$;

create function public.ia_avisar(p_workspace uuid) returns void language plpgsql set search_path = public, pg_temp as $$
declare p ia_presupuestos; g numeric; u int;
begin
  select * into p from ia_presupuestos where workspace_id = p_workspace;
  if not found then return; end if;
  g := ia_gastado(p_workspace);
  if g = 0 then return; end if;
  for u in select x from unnest(p.avisos) x where g * 100 >= p.limite_mes * x order by x loop
    insert into ia_avisos_enviados values (p_workspace, ia_mes(now()), p.limite_mes, u) on conflict do nothing;
    if not found then continue; end if;
    insert into notifications(user_id, workspace_id, type, title, body, metadata)
    select d.persona, p_workspace, 'ia_presupuesto', format('Inteligencia artificial: %s %% del presupuesto del mes', u),
      format('Consumido o reservado: %s € de %s €', replace(round(g, 2)::text, '.', ','), replace(round(p.limite_mes, 2)::text, '.', ',')), '{"route": "/settings/ai"}'
    from (select m.user_id persona from workspace_members m join workspace_role_templates t on t.id = m.role_template_id where m.workspace_id = p_workspace and t.module_permissions->>'ai_admin' = 'write'
      union select owner_id from workspaces where id = p_workspace) d where d.persona is not null;
  end loop;
end $$;
insert into public.notification_types(code, description, email_pref_key, push_pref_key)
  select 'ia_presupuesto', 'El consumo de inteligencia artificial se acerca al presupuesto', email_pref_key, push_pref_key from public.notification_types where code = 'sla_aviso';

-- 5. Reservar, liquidar y conciliar: solo el servidor ----------------------------------------------------------------------------------------
create function public.ia_reservar(p_workspace uuid, p_usuario uuid, p_peticion uuid, p_funcion text, p_modelo uuid, p_entrada int, p_salida int) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare f ia_funciones; m ia_modelos; c ia_conexiones; motivo_ text; cambio_ ia_cambios; mult numeric; reserva numeric := 0; previo record; r uuid; salida int;
begin
  perform pg_advisory_xact_lock(hashtextextended('ia' || p_workspace, 0));
  select * into f from ia_funciones where workspace_id = p_workspace and funcion = p_funcion;
  if not found or not f.activa then raise exception 'Esta función de inteligencia artificial está desactivada' using errcode = '23514'; end if;
  select x.motivo into motivo_ from ia_candidatas(p_workspace, p_funcion) x where x.modelo_id = p_modelo;
  if not found or motivo_ is not null then raise exception '%', coalesce(motivo_, 'Modelo no asignado a esta función') using errcode = '23514'; end if;
  select * into m from ia_modelos where id = p_modelo; select * into c from ia_conexiones where id = m.conexion_id;
  select count(*) n, bool_or(estado = 'en_curso') en_curso, bool_or(estado = 'correcta') hecha, bool_or(usuario_id is distinct from p_usuario or workspace_id <> p_workspace) ajena, coalesce(sum(computo), 0) computo
    into previo from ia_operaciones where peticion = p_peticion;
  if previo.ajena then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if previo.en_curso then raise exception 'La petición ya está en curso' using errcode = '23514'; end if;
  if previo.hecha then raise exception 'Esa petición ya se ha completado. Haz una nueva' using errcode = '23514'; end if; -- repetirla sería pagar dos veces
  if previo.n >= 20 then raise exception 'Demasiados intentos para la misma petición' using errcode = '23514'; end if;
  if p_usuario is not null and (select count(*) from ia_operaciones where usuario_id = p_usuario and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'Demasiadas peticiones seguidas. Espera un minuto' using errcode = '23514';
  end if;
  if p_entrada > f.max_entrada then raise exception 'La petición supera el límite de entrada de esta función' using errcode = '23514'; end if;
  salida := least(p_salida, f.max_salida, m.salida_max);
  if p_entrada + salida > m.contexto then raise exception 'La petición no cabe en el contexto del modelo' using errcode = '23514'; end if;
  if c.gestion = 'operador' then mult := ia_multiplicador(p_workspace); end if;
  select * into cambio_ from ia_cambio('USD');
  if not m.gratuito then
    reserva := (p_entrada * m.precio_entrada + salida * m.precio_salida + m.precio_peticion) * cambio_.euros * coalesce(mult, 1);
    if previo.computo + reserva > f.max_coste then raise exception 'La petición puede superar el coste máximo de esta función' using errcode = '23514'; end if;
    if ia_gastado(p_workspace, p_funcion) + reserva > f.max_mes then raise exception 'La función ha agotado su límite del mes' using errcode = '23514'; end if;
    if ia_gastado(p_workspace) + reserva > (select limite_mes from ia_presupuestos where workspace_id = p_workspace) then raise exception 'El presupuesto del mes no alcanza para esta petición' using errcode = '23514'; end if;
  end if;
  insert into ia_operaciones(workspace_id, peticion, intento, usuario_id, funcion, gestion, tipo, conexion_id, modelo_id, modelo, cambio, cambio_fecha, multiplicador, computo, gratuito)
  values (p_workspace, p_peticion, previo.n + 1, p_usuario, p_funcion, c.gestion, c.tipo, c.id, m.id, m.modelo, cambio_.euros, cambio_.fecha, mult, reserva, m.gratuito) returning id into r;
  perform ia_avisar(p_workspace);
  return jsonb_build_object('operacion', r, 'conexion', c.id, 'tipo', c.tipo, 'url', c.url, 'clave', c.clave_cifrada, 'sin_retencion', c.sin_retencion, 'proveedores', to_jsonb(c.proveedores),
    'modelo', m.modelo, 'max_salida', salida, 'precio_entrada', m.precio_entrada, 'precio_salida', m.precio_salida, 'precio_peticion', m.precio_peticion);
end $$;

-- Anota el coste comunicado y, si el consumo es de quien presta el servicio, el importe con la tarifa que tenía la operación.
create function public.ia_anotar_coste(p_id uuid, p_coste numeric, p_moneda text, p_fuente text) returns void language plpgsql set search_path = public, pg_temp as $$
declare o ia_operaciones; k numeric; f date;
begin
  select * into o from ia_operaciones where id = p_id;
  if p_coste is null or p_coste < 0 then return; end if;
  if p_moneda = 'EUR' then k := 1; f := hoy();
  elsif p_moneda = 'USD' then k := o.cambio; f := o.cambio_fecha;
    if k is null then select euros, fecha into k, f from ia_cambio('USD'); end if;
  end if;
  if p_coste = 0 then k := coalesce(k, 1); end if;
  if k is null or (o.gestion = 'operador' and p_coste > 0 and coalesce(o.multiplicador, ia_multiplicador(o.workspace_id)) is null) then
    update ia_operaciones set coste = p_coste, moneda = p_moneda, coste_fuente = p_fuente where id = p_id; -- falta el cambio o la tarifa: sigue pendiente
    return;
  end if;
  update ia_operaciones set coste = p_coste, moneda = p_moneda, cambio = k, cambio_fecha = f, coste_euros = p_coste * k, coste_fuente = p_fuente, coste_estado = 'definitivo', conciliada_en = now(),
    multiplicador = case when gestion = 'operador' then coalesce(multiplicador, ia_multiplicador(workspace_id)) end,
    importe = case when gestion = 'operador' and p_coste > 0 then p_coste * k * coalesce(multiplicador, ia_multiplicador(workspace_id)) else 0 end,
    computo = p_coste * k * case when gestion = 'operador' and p_coste > 0 then coalesce(multiplicador, ia_multiplicador(workspace_id)) else 1 end where id = p_id;
end $$;

-- p_estado: correcta, fallida (el proveedor la rechazó y no cobra) o dudosa (se envió y no se sabe si se ha cobrado).
create function public.ia_liquidar(p_id uuid, p_estado text, p jsonb) returns void language plpgsql set search_path = public, pg_temp as $$
declare o ia_operaciones; m ia_modelos;
begin
  select * into o from ia_operaciones where id = p_id for update;
  if not found or o.estado <> 'en_curso' then return; end if; -- repetir no cambia nada
  update ia_operaciones set estado = case p_estado when 'correcta' then 'correcta' else 'fallida' end, modelo = coalesce(nullif(p->>'modelo', ''), modelo), proveedor = left(p->>'proveedor', 100), id_externo = left(p->>'id', 200),
    tokens_entrada = (p->>'entrada')::int, tokens_salida = (p->>'salida')::int, consumo_incluido = (p->>'incluido')::numeric, error = left(p->>'error', 300),
    duracion_ms = extract(epoch from clock_timestamp() - created_at) * 1000, terminada_en = clock_timestamp() where id = p_id returning * into o;
  if p_estado = 'fallida' and p->>'coste' is null then
    update ia_operaciones set coste_estado = 'sin_cargo', importe = 0, computo = 0 where id = p_id;
  elsif p->>'coste' is not null then
    perform ia_anotar_coste(p_id, (p->>'coste')::numeric, coalesce(p->>'moneda', 'USD'), 'respuesta');
  elsif o.gestion = 'propia' then
    -- Lo factura el proveedor al cliente. Para los límites cuenta una estimación con el precio de referencia, o la reserva si no hay tokens.
    select * into m from ia_modelos where id = o.modelo_id;
    update ia_operaciones set coste_estado = 'proveedor', importe = 0,
      computo = coalesce(case when p_estado = 'correcta' then (tokens_entrada * m.precio_entrada + tokens_salida * m.precio_salida + m.precio_peticion) * cambio end, computo) where id = p_id;
  end if; -- consumo de quien presta el servicio sin coste comunicado: queda pendiente con su reserva
  perform ia_avisar(o.workspace_id);
end $$;

create function public.ia_conciliar(p_id uuid, p_coste numeric, p_moneda text, p_fuente text) returns void language plpgsql set search_path = public, pg_temp as $$
begin
  perform 1 from ia_operaciones where id = p_id and coste_estado = 'pendiente' and estado <> 'en_curso' for update;
  if found then perform ia_anotar_coste(p_id, p_coste, p_moneda, p_fuente); end if;
end $$;
-- Lo que haya quedado a medias por un reinicio no se da por gratuito.
create function public.ia_pendientes() returns table (id uuid, tipo text, conexion_id uuid, clave text, id_externo text) language plpgsql set search_path = public, pg_temp as $$
begin
  update ia_operaciones o set estado = 'fallida', error = 'Interrumpida', terminada_en = now(), coste_estado = case when o.gestion = 'propia' then 'proveedor' else 'pendiente' end,
    importe = case when o.gestion = 'propia' then 0 end where o.estado = 'en_curso' and o.created_at < now() - interval '10 minutes';
  perform ia_anotar_coste(o.id, o.coste, o.moneda, o.coste_fuente) from ia_operaciones o where o.coste_estado = 'pendiente' and o.coste is not null;
  return query select o.id, o.tipo, c.id, c.clave_cifrada, o.id_externo from ia_operaciones o join ia_conexiones c on c.id = o.conexion_id
    where o.coste_estado = 'pendiente' and o.estado <> 'en_curso' and o.id_externo is not null and o.tipo = 'openrouter' and o.created_at > now() - interval '30 days' order by o.created_at limit 50;
end $$;

create function public.ia_catalogo_guardar(p_conexion uuid, p_modelos jsonb) returns int language plpgsql set search_path = public, pg_temp as $$
declare n int;
begin
  update ia_modelos set disponible = false where conexion_id = p_conexion and modelo not in (select x->>'modelo' from jsonb_array_elements(p_modelos) x);
  insert into ia_modelos(conexion_id, modelo, nombre, contexto, salida_max, capacidades, precio_entrada, precio_salida, precio_peticion)
  select distinct on (x->>'modelo') p_conexion, x->>'modelo', coalesce(nullif(x->>'nombre', ''), x->>'modelo'), (x->>'contexto')::int, (x->>'salida_max')::int,
    coalesce(array(select jsonb_array_elements_text(x->'capacidades')), '{}'), (x->>'precio_entrada')::numeric, (x->>'precio_salida')::numeric, coalesce((x->>'precio_peticion')::numeric, 0)
  from jsonb_array_elements(p_modelos) x where x->>'modelo' <> '' order by x->>'modelo'
  on conflict (conexion_id, modelo) do update set nombre = excluded.nombre, disponible = true, actualizado_en = now(), contexto = coalesce(excluded.contexto, ia_modelos.contexto), salida_max = coalesce(excluded.salida_max, ia_modelos.salida_max),
    capacidades = case when excluded.capacidades = '{}' then ia_modelos.capacidades else excluded.capacidades end, -- lo que el proveedor no dice se conserva como se anotó
    precio_entrada = coalesce(excluded.precio_entrada, ia_modelos.precio_entrada), precio_salida = coalesce(excluded.precio_salida, ia_modelos.precio_salida),
    precio_peticion = case when excluded.precio_entrada is null then ia_modelos.precio_peticion else excluded.precio_peticion end;
  get diagnostics n = row_count;
  update ia_conexiones set catalogo_en = now() where id = p_conexion;
  return n;
end $$;

-- 6. Panel de administración -----------------------------------------------------------------------------------------------------------------
create function public.ia_guardar_conexion(p_workspace uuid, p_id uuid, p jsonb) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare r uuid;
begin
  if p_id is null then
    perform ia_exigir(p_workspace, case p->>'gestion' when 'operador' then 'operar' else 'administrar' end);
    insert into ia_conexiones(workspace_id, tipo, gestion, nombre, url, sin_retencion, proveedores)
    values (p_workspace, p->>'tipo', p->>'gestion', btrim(p->>'nombre'), case when p->>'tipo' = 'compatible' then rtrim(btrim(p->>'url'), '/') end, coalesce((p->>'sin_retencion')::boolean, true),
      array(select btrim(x) from jsonb_array_elements_text(coalesce(p->'proveedores', '[]')) x where btrim(x) <> '')) returning id into r;
    return r;
  end if;
  perform ia_exigir_conexion(p_id);
  -- La autorización vale para las condiciones de privacidad que se vieron: si las cambia quien no administra, hay que volver a darla.
  update ia_conexiones set autorizada = false where id = p_id and autorizada and not permiso_interno(workspace_id, 'ai_admin', 'write')
    and (coalesce((p->>'sin_retencion')::boolean, sin_retencion) is distinct from sin_retencion
      or array(select btrim(x) from jsonb_array_elements_text(coalesce(p->'proveedores', '[]')) x where btrim(x) <> '') is distinct from proveedores);
  -- Con otra dirección hay que volver a escribir la clave: así nadie la manda a un sitio distinto de aquel para el que se dio.
  update ia_conexiones set nombre = btrim(p->>'nombre'), sin_retencion = coalesce((p->>'sin_retencion')::boolean, sin_retencion),
    proveedores = array(select btrim(x) from jsonb_array_elements_text(coalesce(p->'proveedores', '[]')) x where btrim(x) <> '') where id = p_id;
  update ia_conexiones set url = rtrim(btrim(p->>'url'), '/'), clave_cifrada = null, clave_pista = null, activa = false, autorizada = false, estado = 'sin_verificar', error = null
  where id = p_id and tipo = 'compatible' and url is distinct from rtrim(btrim(p->>'url'), '/');
  return p_id;
end $$;
create function public.ia_cambiar_conexion(p_id uuid, p_activa boolean, p_autorizada boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c ia_conexiones;
begin
  select * into c from ia_conexiones where id = p_id for update;
  -- Autorizar el envío de información de la red es decisión de quien administra, no de quien presta el servicio.
  if p_autorizada is distinct from c.autorizada or not ia_opera(c.workspace_id) then perform ia_exigir(c.workspace_id, 'administrar'); end if;
  if p_activa and c.clave_cifrada is null then raise exception 'Escribe primero la clave' using errcode = '23514';
  elsif p_activa and not c.activa and c.estado <> 'correcta' then raise exception 'Comprueba primero la conexión' using errcode = '23514';
  elsif p_activa and c.tipo = 'opencode_go' and c.condiciones_en is null then raise exception 'OpenCode Go no se puede activar hasta verificar que su suscripción permite este uso' using errcode = '23514';
  end if;
  update ia_conexiones set activa = p_activa, autorizada = p_autorizada, autorizada_por = case when p_autorizada then case when c.autorizada then autorizada_por else auth.uid() end end,
    autorizada_en = case when p_autorizada then case when c.autorizada then autorizada_en else now() end end where id = p_id;
end $$;
create function public.ia_condiciones(p_id uuid, p_nota text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir((select workspace_id from ia_conexiones where id = p_id), 'operar');
  update ia_conexiones set condiciones = nullif(btrim(p_nota), ''), condiciones_por = case when btrim(p_nota) <> '' then auth.uid() end, condiciones_en = case when btrim(p_nota) <> '' then now() end,
    activa = activa and btrim(p_nota) <> '' where id = p_id and tipo = 'opencode_go';
end $$;
create function public.ia_borrar_conexion(p_id uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir_conexion(p_id);
  if exists (select 1 from ia_operaciones where conexion_id = p_id and coste_estado = 'pendiente') then raise exception 'Tiene operaciones pendientes de coste. Desactívala mientras tanto' using errcode = '23514'; end if;
  delete from ia_conexiones where id = p_id;
end $$;

-- Precio en euros por millón de tokens, con la tarifa si la conexión es de quien presta el servicio.
create function public.ia_modelo_fila(m public.ia_modelos) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object('id', m.id, 'conexion_id', m.conexion_id, 'modelo', m.modelo, 'nombre', m.nombre, 'habilitado', m.habilitado, 'disponible', m.disponible, 'contexto', m.contexto, 'capacidades', m.capacidades,
    'gratuito', m.gratuito, 'con_precio', m.precio_entrada is not null and m.precio_salida is not null, 'entrada', round(m.precio_entrada * k, 4), 'salida', round(m.precio_salida * k, 4))
  from (select 1000000 * (select euros from ia_cambio('USD')) * case when c.gestion = 'operador' then ia_multiplicador(c.workspace_id) else 1 end k from ia_conexiones c where c.id = m.conexion_id) x $$;
create function public.ia_buscar_modelos(p_conexion uuid, p_texto text, p_gratuitos boolean default false) returns setof jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir((select workspace_id from ia_conexiones where id = p_conexion), 'ver');
  return query select ia_modelo_fila(m) from ia_modelos m where m.conexion_id = p_conexion and (m.disponible or m.habilitado) and (not p_gratuitos or m.gratuito)
    and (coalesce(p_texto, '') = '' or position(lower(p_texto) in lower(m.nombre || ' ' || m.modelo)) > 0) order by m.habilitado desc, m.nombre limit 200;
end $$;
-- Precios (dólares por millón) y capacidades solo se anotan cuando el proveedor no los publica en su catálogo.
create function public.ia_cambiar_modelo(p_id uuid, p_habilitado boolean, p_datos jsonb default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c ia_conexiones;
begin
  select c2.* into c from ia_modelos m join ia_conexiones c2 on c2.id = m.conexion_id where m.id = p_id;
  -- Qué modelos se usan lo decide quien administra; precio y capacidades los anota quien lleva la conexión.
  if p_datos is null or p_habilitado is distinct from (select habilitado from ia_modelos where id = p_id) then perform ia_exigir(c.workspace_id, 'administrar'); end if;
  update ia_modelos set habilitado = p_habilitado where id = p_id;
  if p_datos is not null then
    if c.tipo in ('openrouter', 'opencode_go') then raise exception 'Este proveedor publica sus precios: se toman del catálogo' using errcode = '23514'; end if;
    perform ia_exigir_conexion(c.id);
    update ia_modelos set precio_entrada = (p_datos->>'entrada')::numeric / 1000000, precio_salida = (p_datos->>'salida')::numeric / 1000000, contexto = (p_datos->>'contexto')::int,
      capacidades = array(select jsonb_array_elements_text(p_datos->'capacidades')) where id = p_id;
  end if;
end $$;

create function public.ia_funciones_base() returns table (funcion text, capacidades text[], max_entrada int, max_salida int, max_segundos int) language sql immutable set search_path = pg_catalog, pg_temp as $$
  values ('consulta', '{texto}'::text[], 30000, 1500, 60), ('diagnostico', '{texto}', 60000, 4000, 110), ('vision', '{texto,imagen}', 60000, 1500, 60), ('clasificacion', '{texto}', 10000, 1000, 30),
    ('busqueda', '{vectores}', 30000, 0, 20), ('documental', '{texto}', 60000, 2500, 90), ('informes', '{texto}', 30000, 2500, 60) $$;
create function public.ia_guardar_funcion(p_workspace uuid, p_funcion text, p jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare b record; antes uuid; despues uuid;
begin
  perform ia_exigir(p_workspace, 'administrar');
  select * into b from ia_funciones_base() x where x.funcion = p_funcion;
  if not found then raise exception 'Función desconocida' using errcode = '23514'; end if;
  if exists (select 1 from jsonb_array_elements_text(p->'modelos') x where not exists (select 1 from ia_modelos m join ia_conexiones c on c.id = m.conexion_id where m.id = x::uuid and c.workspace_id = p_workspace)) then
    raise exception 'Modelo no disponible' using errcode = '23514';
  end if;
  insert into ia_funciones(workspace_id, funcion, activa, gratuitos_primero, permite_pago, capacidades, max_entrada, max_salida, max_segundos, max_coste, max_mes, similitud)
  values (p_workspace, p_funcion, (p->>'activa')::boolean, (p->>'gratuitos_primero')::boolean, (p->>'permite_pago')::boolean,
    array(select unnest(b.capacidades) union select jsonb_array_elements_text(coalesce(p->'capacidades', '[]'))), -- las propias de la función no se pueden quitar
    (p->>'max_entrada')::int, (p->>'max_salida')::int, (p->>'max_segundos')::int, (p->>'max_coste')::numeric, (p->>'max_mes')::numeric, coalesce((p->>'similitud')::numeric, 0.5))
  on conflict (workspace_id, funcion) do update set activa = excluded.activa, gratuitos_primero = excluded.gratuitos_primero, permite_pago = excluded.permite_pago, capacidades = excluded.capacidades,
    max_entrada = excluded.max_entrada, max_salida = excluded.max_salida, max_segundos = excluded.max_segundos, max_coste = excluded.max_coste, max_mes = excluded.max_mes, similitud = excluded.similitud;
  delete from ia_candidatos where workspace_id = p_workspace and funcion = p_funcion;
  insert into ia_candidatos(workspace_id, funcion, modelo_id, prioridad) select p_workspace, p_funcion, x::uuid, n from jsonb_array_elements_text(p->'modelos') with ordinality t(x, n) on conflict do nothing;
end $$;
create function public.ia_guardar_presupuesto(p_workspace uuid, p_limite numeric, p_avisos int[]) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, 'administrar');
  insert into ia_presupuestos values (p_workspace, p_limite, p_avisos) on conflict (workspace_id) do update set limite_mes = excluded.limite_mes, avisos = excluded.avisos;
end $$;

create function public.ia_panel(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, 'ver');
  return jsonb_build_object(
    'administra', permiso_interno(p_workspace, 'ai_admin', 'write'), 'opera', ia_opera(p_workspace),
    'conexiones', (select coalesce(jsonb_agg(to_jsonb(c) - 'clave_cifrada' || jsonb_build_object('con_clave', c.clave_cifrada is not null,
      'modelos', (select count(*) from ia_modelos m where m.conexion_id = c.id and m.disponible), 'habilitados', (select count(*) from ia_modelos m where m.conexion_id = c.id and m.habilitado)) order by c.created_at), '[]') from ia_conexiones c where c.workspace_id = p_workspace),
    'modelos', (select coalesce(jsonb_agg(ia_modelo_fila(m) order by m.nombre), '[]') from ia_modelos m join ia_conexiones c on c.id = m.conexion_id where c.workspace_id = p_workspace and (m.habilitado or exists (select 1 from ia_candidatos k where k.modelo_id = m.id))),
    'funciones', (select jsonb_agg(jsonb_build_object('activa', false, 'gratuitos_primero', true, 'permite_pago', false, 'similitud', 0.5) || to_jsonb(b) || coalesce(to_jsonb(f), '{}') || jsonb_build_object('gastado', ia_gastado(p_workspace, b.funcion),
      'candidatos', (select coalesce(jsonb_agg(jsonb_build_object('id', x.modelo_id, 'orden', x.orden, 'motivo', x.motivo) order by k.prioridad), '[]') from ia_candidatas(p_workspace, b.funcion) x
        join ia_candidatos k on k.workspace_id = p_workspace and k.funcion = b.funcion and k.modelo_id = x.modelo_id))) from ia_funciones_base() b left join ia_funciones f on f.workspace_id = p_workspace and f.funcion = b.funcion),
    'presupuesto', (select to_jsonb(p) from ia_presupuestos p where p.workspace_id = p_workspace), 'gastado', ia_gastado(p_workspace));
end $$;

-- 7. Consumo ---------------------------------------------------------------------------------------------------------------------------------
-- Una fila por operación. Los costes y la tarifa solo se añaden para quien presta el servicio.
create function public.ia_detalle(p_workspace uuid, p_desde date, p_hasta date, p_economia boolean default false) returns setof jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, case when p_economia then 'operar' else 'ver' end);
  return query select jsonb_build_object('id', o.id, 'fecha', o.created_at, 'dia', (o.created_at at time zone 'Europe/Madrid')::date, 'usuario_id', o.usuario_id, 'persona', coalesce(nullif(btrim(u.display_name), ''), u.email), 'funcion', o.funcion, 'gestion', o.gestion, 'tipo', o.tipo,
      'proveedor', o.proveedor, 'modelo', o.modelo, 'entrada', o.tokens_entrada, 'salida', o.tokens_salida, 'gratuito', o.gratuito, 'estado', o.estado, 'coste_estado', o.coste_estado, 'importe', o.importe,
      'estimado', case when o.gestion = 'propia' then o.computo end, 'incluido', case when o.gestion = 'propia' or p_economia then o.consumo_incluido end, 'duracion_ms', o.duracion_ms, 'intento', o.intento, 'peticion', o.peticion)
    || case when p_economia then jsonb_build_object('coste', o.coste, 'moneda', o.moneda, 'cambio', o.cambio, 'cambio_fecha', o.cambio_fecha, 'coste_euros', o.coste_euros, 'multiplicador', o.multiplicador, 'coste_fuente', o.coste_fuente, 'id_externo', o.id_externo) else '{}' end
  from ia_operaciones o left join users u on u.id = o.usuario_id
  where o.workspace_id = p_workspace and o.created_at >= p_desde::timestamp at time zone 'Europe/Madrid' and o.created_at < (p_hasta + 1)::timestamp at time zone 'Europe/Madrid' order by o.created_at desc, o.id;
end $$;
create function public.ia_consumo(p_workspace uuid, p_desde date, p_hasta date) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare d text; r jsonb := '{}'; x jsonb; expr text;
begin
  perform ia_exigir(p_workspace, 'ver');
  for d, expr in values ('total', 'null::text'), ('dia', '(created_at at time zone ''Europe/Madrid'')::date::text'), ('mes', 'ia_mes(created_at)::text'), ('modelo', 'tipo || '' · '' || modelo'),
    ('persona', '(select coalesce(nullif(btrim(u.display_name), ''''), u.email) from users u where u.id = usuario_id)'), ('funcion', 'funcion') loop
    execute format('select coalesce(jsonb_agg(to_jsonb(s) order by %s), ''[]'') from (select %s clave, count(*) operaciones, count(*) filter (where gratuito) gratuitas, count(*) filter (where estado = ''fallida'') fallidas,
        coalesce(sum(tokens_entrada), 0) entrada, coalesce(sum(tokens_salida), 0) salida, coalesce(sum(importe), 0) importe, coalesce(sum(computo) filter (where gestion = ''propia''), 0) estimado,
        count(*) filter (where coste_estado = ''pendiente'') pendientes
      from ia_operaciones where workspace_id = $1 and created_at >= $2::timestamp at time zone ''Europe/Madrid'' and created_at < ($3 + 1)::timestamp at time zone ''Europe/Madrid'' group by 1) s',
      case when d in ('dia', 'mes') then 's.clave' else 's.importe desc, s.operaciones desc, s.clave' end, expr) into x using p_workspace, p_desde, p_hasta;
    r := r || jsonb_build_object(d, x);
  end loop;
  return r;
end $$;
-- Informe facturable de un mes. Es definitivo cuando el mes ha terminado y no queda ningún coste por conocer.
create function public.ia_informe(p_workspace uuid, p_mes date) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare m date := date_trunc('month', p_mes)::date; r jsonb;
begin
  perform ia_exigir(p_workspace, 'ver');
  with o as (select * from ia_operaciones where workspace_id = p_workspace and gestion = 'operador' and created_at >= m::timestamp at time zone 'Europe/Madrid' and created_at < (m + interval '1 month') at time zone 'Europe/Madrid')
  select jsonb_build_object('mes', m, 'pendientes', (select count(*) from o where coste_estado = 'pendiente'), 'total', (select round(coalesce(sum(importe), 0), 2) from o),
    'definitivo', now() >= (m + interval '1 month') at time zone 'Europe/Madrid' and not exists (select 1 from o where coste_estado = 'pendiente'),
    'lineas', (select coalesce(jsonb_agg(to_jsonb(l) order by l.importe desc, l.modelo), '[]') from (select tipo, modelo, funcion, count(*) operaciones, coalesce(sum(tokens_entrada), 0) entrada, coalesce(sum(tokens_salida), 0) salida,
      coalesce(sum(importe), 0) importe from o where estado = 'correcta' or coalesce(importe, 1) > 0 group by 1, 2, 3) l)) into r;
  return r;
end $$;

-- 8. Vista económica de quien presta el servicio ---------------------------------------------------------------------------------------------
create function public.ia_economia(p_workspace uuid, p_desde date, p_hasta date) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, 'operar');
  return (select jsonb_build_object('multiplicador', ia_multiplicador(p_workspace),
    'tarifas', (select coalesce(jsonb_agg(jsonb_build_object('multiplicador', t.multiplicador, 'desde', t.desde, 'nota', t.nota) order by t.id desc), '[]') from ia_tarifas t where t.workspace_id = p_workspace),
    'coste', coalesce(sum(coste_euros), 0), 'importe', coalesce(sum(importe), 0), 'operaciones', count(*), 'pendientes', count(*) filter (where coste_estado = 'pendiente'),
    'modelos', (select coalesce(jsonb_agg(to_jsonb(x) order by x.importe desc), '[]') from (select tipo, modelo, count(*) operaciones, coalesce(sum(coste_euros), 0) coste, coalesce(sum(importe), 0) importe from ia_operaciones
      where workspace_id = p_workspace and gestion = 'operador' and created_at >= p_desde::timestamp at time zone 'Europe/Madrid' and created_at < (p_hasta + 1)::timestamp at time zone 'Europe/Madrid' group by 1, 2) x))
  from ia_operaciones where workspace_id = p_workspace and gestion = 'operador' and created_at >= p_desde::timestamp at time zone 'Europe/Madrid' and created_at < (p_hasta + 1)::timestamp at time zone 'Europe/Madrid');
end $$;
create function public.ia_fijar_tarifa(p_workspace uuid, p_multiplicador numeric, p_nota text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, 'operar');
  insert into ia_tarifas(workspace_id, multiplicador, nota, autor_id) values (p_workspace, p_multiplicador, nullif(btrim(p_nota), ''), auth.uid());
end $$;
create function public.ia_conciliar_a_mano(p_id uuid, p_coste numeric, p_moneda text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir((select workspace_id from ia_operaciones where id = p_id), 'operar');
  if p_moneda not in ('USD', 'EUR') or p_coste is null or p_coste < 0 then raise exception 'Escribe el coste cobrado por el proveedor, en dólares o euros' using errcode = '23514'; end if;
  if not exists (select 1 from ia_operaciones where id = p_id and coste_estado = 'pendiente' and estado <> 'en_curso') then raise exception 'Esta operación ya tiene su coste' using errcode = '23514'; end if;
  perform ia_conciliar(p_id, p_coste, p_moneda, 'manual');
end $$;

-- 9. Agente de ingeniería --------------------------------------------------------------------------------------------------------------------
alter table public.agente_consultas add column funcion text not null default 'consulta', add column respuesta text, add column citas int[], add column operacion_id uuid references public.ia_operaciones(id) on delete set null,
  add column modelo text, add column respondida_en timestamptz;

-- La misma búsqueda de antes; con un vector añade lo que se parece por significado aunque use otras palabras.
drop function public.conocimiento_buscar(uuid, text, uuid, uuid, int);
create function public.conocimiento_buscar(p_workspace uuid, p_pregunta text, p_zona uuid default null, p_tipo uuid default null, p_limite int default 8, p_modelo uuid default null, p_vector text default null)
returns table (fragmento_id uuid, conocimiento_id uuid, serie uuid, numero int, clase text, titulo text, ubicacion text, texto text, global boolean, zona_id uuid, tipo_id uuid, vigente_hasta date, cubre numeric)
language sql stable security definer set search_path = public, pg_temp as $$
  with p as (select array_agg(lexeme) palabras, string_agg(quote_literal(lexeme), ' | ')::tsquery consulta, count(*) n from unnest(vector_texto(left(p_pregunta, 2000))))
  , a as (select permiso_interno(p_workspace, 'knowledge', 'read') lee, permiso_interno(p_workspace, 'knowledge', 'write') or permiso_interno(p_workspace, 'knowledge_review', 'write') todo)
  , f as (
    select f.*, c.serie, c.numero, c.clase, c.titulo, c.global, c.zona_id, c.tipo_id, c.vigente_hasta, coalesce(ts_rank_cd(f.busca, p.consulta, 1), 0) peso,
      (select count(*) from unnest(p.palabras) l where f.busca @@ quote_literal(l)::tsquery)::numeric / nullif(p.n, 0) palabras,
      case when p_vector is not null and extensions.vector_dims(v.vector) = extensions.vector_dims(p_vector::extensions.vector) then (1 - (v.vector operator(extensions.<=>) p_vector::extensions.vector))::numeric end parecido
    from a cross join p join conocimiento_fragmentos f on f.workspace_id = p_workspace join conocimientos c on c.id = f.conocimiento_id
    left join conocimiento_vectores v on p_vector is not null and v.fragmento_id = f.id and v.modelo_id = p_modelo
    where a.lee and (a.todo or not c.restringido) and (f.busca @@ p.consulta or v.fragmento_id is not null) and c.estado = 'publicada' and hoy() between coalesce(c.vigente_desde, '-infinity') and coalesce(c.vigente_hasta, 'infinity')
      and (p_zona is null or c.zona_id is null or p_zona in (select zonas_incluidas(c.zona_id)))
      and (p_tipo is null or c.tipo_id is null or p_tipo = c.tipo_id or exists (select 1 from tipos_infraestructura t where t.id = p_tipo and t.superior_id = c.tipo_id)))
  select id, conocimiento_id, serie, numero, clase, titulo, ubicacion, texto, global, zona_id, tipo_id, vigente_hasta, round(greatest(coalesce(palabras, 0), coalesce(parecido, 0)), 2) from f
  where palabras >= 0.5 or parecido >= (select similitud from ia_funciones x where x.workspace_id = p_workspace and x.funcion = 'busqueda' and x.activa)
  order by greatest(coalesce(palabras, 0), coalesce(parecido, 0)) desc, (clase = 'pregunta') desc, peso desc, titulo, orden limit least(greatest(p_limite, 1), 20) $$;

drop function public.agente_consultar(uuid, text, uuid, uuid);
create function public.agente_consultar(p_workspace uuid, p_pregunta text, p_zona uuid default null, p_tipo uuid default null, p_modelo uuid default null, p_vector text default null, p_documento uuid default null) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare fuentes jsonb; r uuid;
begin
  if not permiso_interno(p_workspace, 'knowledge', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if (select count(*) from agente_consultas where autor_id = auth.uid() and created_at > now() - interval '1 minute') >= 20 then raise exception 'Demasiadas consultas seguidas. Espera un minuto' using errcode = '23514'; end if;
  if p_documento is null then
    select coalesce(jsonb_agg(to_jsonb(b) order by b.o), '[]') into fuentes from conocimiento_buscar(p_workspace, p_pregunta, p_zona, p_tipo, 8, p_modelo, p_vector) with ordinality
      b(fragmento_id, conocimiento_id, serie, numero, clase, titulo, ubicacion, texto, global, zona_id, tipo_id, vigente_hasta, cubre, o);
  else -- preguntas sobre un documento: sus fragmentos más cercanos a la pregunta y, después, los primeros
    select coalesce(jsonb_agg(to_jsonb(x) - 'orden' order by x.orden), '[]') into fuentes from (
      select f.id fragmento_id, c.id conocimiento_id, c.serie, c.numero, c.clase, c.titulo, f.ubicacion, f.texto, c.global, c.zona_id, c.tipo_id, c.vigente_hasta, null::numeric cubre, f.orden
      from conocimientos c join conocimiento_fragmentos f on f.conocimiento_id = c.id
      where c.id = p_documento and c.workspace_id = p_workspace and c.estado = 'publicada' and hoy() between coalesce(c.vigente_desde, '-infinity') and coalesce(c.vigente_hasta, 'infinity')
        and (not c.restringido or permiso_interno(p_workspace, 'knowledge', 'write') or permiso_interno(p_workspace, 'knowledge_review', 'write'))
      order by coalesce(ts_rank_cd(f.busca, (select string_agg(quote_literal(lexeme), ' | ')::tsquery from unnest(vector_texto(p_pregunta))), 1), 0) desc, f.orden limit 24) x;
  end if;
  insert into agente_consultas(workspace_id, autor_id, pregunta, zona_id, tipo_id, funcion, fuentes, reglas, instrucciones)
  values (p_workspace, auth.uid(), btrim(p_pregunta), (select id from zonas where id = p_zona and workspace_id = p_workspace), (select id from tipos_infraestructura where id = p_tipo and workspace_id = p_workspace),
    case when p_documento is null then 'consulta' else 'documental' end, agente_citas(fuentes), md5(agente_reglas_protegidas()), array(select i.id from agente_instrucciones i where i.workspace_id = p_workspace and i.estado = 'publicada'
      and (i.tipo_id is null or i.tipo_id = p_tipo or i.tipo_id = (select superior_id from tipos_infraestructura where id = p_tipo)) order by i.tipo_id nulls first)) returning id into r;
  return jsonb_build_object('id', r, 'fuentes', fuentes, 'generacion', to_jsonb(ia_disponibles(p_workspace)));
end $$;

-- Lo que recibe el modelo para una consulta ya registrada. Solo la persona que la hizo. Lo restringido o retirado mientras tanto no sale de aquí.
create function public.agente_contexto(p_consulta uuid, p_usuario uuid) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object('empresa', q.workspace_id, 'pregunta', q.pregunta, 'funcion', q.funcion, 'respuesta', q.respuesta, 'citas', q.citas, 'modelo', q.modelo, 'reglas', agente_reglas_protegidas(),
    'instrucciones', (select coalesce(jsonb_agg(i.texto order by i.tipo_id nulls first), '[]') from agente_instrucciones i where i.id = any (q.instrucciones)),
    'fuentes', (select coalesce(jsonb_agg(jsonb_build_object('n', x.n, 'titulo', c.titulo, 'version', c.numero, 'ubicacion', f.ubicacion, 'texto', f.texto) order by x.n), '[]')
      from jsonb_array_elements(q.fuentes) with ordinality x(v, n) join conocimiento_fragmentos f on f.id = (x.v->>'fragmento')::uuid join conocimientos c on c.id = f.conocimiento_id
      where c.estado = 'publicada' and not c.restringido and hoy() between coalesce(c.vigente_desde, '-infinity') and coalesce(c.vigente_hasta, 'infinity')),
    'restringidas', exists (select 1 from jsonb_array_elements(q.fuentes) v join conocimientos c on c.id = (v->>'id')::uuid where c.restringido))
  from agente_consultas q where q.id = p_consulta and q.autor_id = p_usuario $$;
create function public.agente_responder(p_consulta uuid, p_funcion text, p_operacion uuid, p_modelo text, p_texto text, p_citas int[]) returns void language sql set search_path = public, pg_temp as $$
  update agente_consultas set funcion = p_funcion, respuesta = p_texto, citas = p_citas, operacion_id = p_operacion, modelo = p_modelo, respondida_en = now() where id = p_consulta and respuesta is null $$;

-- Fragmentos publicados que todavía no tienen vector del primer modelo de búsqueda. Lo restringido no se envía.
create function public.ia_por_vectorizar() returns table (workspace_id uuid, modelo_id uuid, fragmento_id uuid, texto text) language sql stable set search_path = public, pg_temp as $$
  select e.id, m.modelo_id, f.id, c.titulo || E'\n' || f.texto from workspaces e cross join lateral (select x.modelo_id from ia_candidatas(e.id, 'busqueda') x where x.motivo is null order by x.orden limit 1) m
  join conocimiento_fragmentos f on f.workspace_id = e.id join conocimientos c on c.id = f.conocimiento_id left join conocimiento_vectores v on v.fragmento_id = f.id
  where ia_lista(e.id, 'busqueda') and c.estado = 'publicada' and not c.restringido and v.modelo_id is distinct from m.modelo_id order by e.id, c.id, f.orden limit 40 $$;
create function public.ia_vectorizar(p_modelo uuid, p_vectores jsonb) returns void language sql set search_path = public, extensions, pg_temp as $$
  insert into conocimiento_vectores select (x->>'id')::uuid, p_modelo, (x->>'vector')::vector from jsonb_array_elements(p_vectores) x where exists (select 1 from conocimiento_fragmentos where id = (x->>'id')::uuid)
  on conflict (fragmento_id) do update set modelo_id = excluded.modelo_id, vector = excluded.vector $$;
create function public.ia_modelo_busqueda(p_workspace uuid) returns uuid language sql stable set search_path = public, pg_temp as $$
  select modelo_id from ia_candidatas(p_workspace, 'busqueda') where motivo is null and ia_lista(p_workspace, 'busqueda') order by orden limit 1 $$;

-- El BCE publica cuántos dólares vale un euro.
create function public.ia_guardar_cambio(p_moneda text, p_fecha date, p_por_euro numeric) returns void language sql set search_path = public, pg_temp as $$
  insert into ia_cambios values (p_moneda, p_fecha, 1 / p_por_euro) on conflict (moneda, fecha) do nothing $$;
-- Datos de una incidencia para redactar su informe. Con la sesión de quien lo pide: solo lo que puede ver, y sin nombres de personas.
create function public.ia_datos_incidencia(p_id uuid) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object('empresa', i.workspace_id, 'numero', i.numero, 'titulo', i.titulo, 'descripcion', i.descripcion, 'estado', i.estado, 'prioridad', i.prioridad, 'afectacion', i.afectacion, 'realidad_observada', i.realidad_observada,
    'inicio', i.inicio_en, 'zona', (select nombre from zonas where id = i.zona_id), 'infraestructura', (select nombre from tipos_infraestructura where id = i.tipo_id),
    'activos', (select coalesce(jsonb_agg(concat_ws(' ', a.codigo, a.nombre)), '[]') from incidencia_activos x join activos_red a on a.id = x.activo_id where x.incidencia_id = i.id),
    'plazos', (select coalesce(jsonb_agg(jsonb_build_object('objetivo', p.objetivo, 'vence', p.vence_en, 'cumplido', p.cumplido_en)), '[]') from incidencia_plazos p where p.incidencia_id = i.id),
    'ordenes', (select coalesce(jsonb_agg(jsonb_build_object('numero', o.number, 'titulo', o.title, 'estado', o.status, 'empezada', o.started_at, 'terminada', o.completed_at,
      'notas', (select coalesce(jsonb_agg(jsonb_build_object('momento', n.momento, 'texto', n.texto) order by n.momento), '[]') from orden_notas n where n.work_order_id = o.id)) order by o.created_at), '[]') from work_orders o where o.incidencia_id = i.id))
  from incidencias i where i.id = p_id $$;

do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and (proname like 'ia\_%' or proname in ('conocimiento_buscar', 'agente_consultar', 'agente_contexto', 'agente_responder', 'plantillas_ingenieria', 'seed_default_workspace_role_templates')) loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
    if f::text ~ '^(ia_(opera|exigir_conexion|disponibles|guardar_conexion|cambiar_conexion|condiciones|borrar_conexion|buscar_modelos|cambiar_modelo|guardar_funcion|guardar_presupuesto|panel|detalle|consumo|informe|economia|datos_incidencia|fijar_tarifa|conciliar_a_mano)|agente_consultar|conocimiento_buscar|plantillas_ingenieria|seed_default_workspace_role_templates)\(' then
      execute format('grant execute on function %s to authenticated', f);
    end if;
  end loop;
end $$;
