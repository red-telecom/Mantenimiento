-- MR-032 y MR-033. Catálogos de partidas de origen y de destino, con versiones, y reglas para pasar de unas a otras. No contiene ningún código,
-- precio ni regla real: se cargan cuando Fibraport los facilite.
create table public.partida_catalogos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  nombre text not null check (btrim(nombre) <> ''),
  lado text not null check (lado in ('origen', 'destino')),
  vendor_id uuid references public.vendors(id) on delete restrict, -- de qué contrata es; vacío: común
  created_at timestamptz not null default now(),
  unique (workspace_id, nombre), check (lado = 'origen' or vendor_id is null)
);
create table public.partida_versiones (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  catalogo_id uuid not null references public.partida_catalogos(id) on delete restrict,
  numero int not null,
  vigente_desde date not null, vigente_hasta date,
  publicada_en timestamptz, publicada_por uuid references public.users(id),
  created_at timestamptz not null default now(),
  unique (catalogo_id, numero), check (vigente_hasta >= vigente_desde),
  exclude using gist (catalogo_id with =, daterange(vigente_desde, vigente_hasta, '[]') with &&) where (publicada_en is not null)
);
create unique index partida_versiones_borrador on public.partida_versiones (catalogo_id) where publicada_en is null;
create table public.partidas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  version_id uuid not null references public.partida_versiones(id) on delete cascade,
  codigo text not null check (codigo = btrim(codigo) and codigo <> '' and length(codigo) <= 100),
  descripcion text not null check (btrim(descripcion) <> ''),
  unidad text not null check (unidad = btrim(unidad) and unidad <> '' and length(unidad) <= 30),
  precio numeric(14,4) check (precio >= 0), -- vacío: no se conoce
  unique (version_id, codigo)
);
-- Equivalencias entre un catálogo de origen y uno de destino.
create table public.equivalencias (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  origen_id uuid not null references public.partida_catalogos(id) on delete restrict,
  destino_id uuid not null references public.partida_catalogos(id) on delete restrict,
  numero int not null,
  vigente_desde date not null, vigente_hasta date,
  publicada_en timestamptz, publicada_por uuid references public.users(id),
  created_at timestamptz not null default now(),
  unique (origen_id, destino_id, numero), check (vigente_hasta >= vigente_desde),
  exclude using gist (origen_id with =, destino_id with =, daterange(vigente_desde, vigente_hasta, '[]') with &&) where (publicada_en is not null)
);
create unique index equivalencias_borrador on public.equivalencias (origen_id, destino_id) where publicada_en is null;
-- Una regla toma un conjunto de partidas de origen y da otro de destino, tantas veces como quepa. Un conjunto de una sola partida es una
-- equivalencia simple o un desglose; varias, una agrupación. Lo que sobra pasa a la regla siguiente.
create table public.equivalencia_reglas (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  equivalencia_id uuid not null references public.equivalencias(id) on delete cascade,
  orden int not null check (orden > 0),
  origen jsonb not null, destino jsonb not null, -- [{"codigo": "A", "cantidad": 1}, ...]
  enteros boolean not null default false, -- solo conjuntos completos
  tipo_id uuid references public.tipos_infraestructura(id) on delete restrict, zona_id uuid references public.zonas(id) on delete restrict,
  minimo numeric check (minimo > 0), maximo numeric check (maximo > 0), -- número de conjuntos para que se aplique
  nota text,
  unique (equivalencia_id, orden) deferrable initially immediate, check (maximo >= minimo)
);

create function public.partidas_coherentes() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare n jsonb := to_jsonb(coalesce(new, old)); v jsonb := to_jsonb(new); lado_ text;
begin
  if tg_table_name = 'partida_catalogos' then
    if new.vendor_id is not null and not exists (select 1 from vendors where id = new.vendor_id and workspace_id = new.workspace_id) then raise exception 'Contrata no disponible' using errcode = '23514'; end if;
    if tg_op = 'UPDATE' and new.lado <> old.lado and exists (select 1 from equivalencias where old.id in (origen_id, destino_id)) then raise exception 'El catálogo ya se usa en equivalencias' using errcode = '23514'; end if;
  elsif tg_table_name in ('partida_versiones', 'equivalencias') then
    if tg_op = 'DELETE' then
      if old.publicada_en is not null and exists (select 1 from workspaces where id = old.workspace_id) then raise exception 'Una versión publicada no se borra' using errcode = '23514'; end if;
      return old;
    end if;
    -- De una versión publicada solo se puede cerrar la vigencia.
    if tg_op = 'UPDATE' and old.publicada_en is not null and (to_jsonb(new) - 'vigente_hasta') <> (to_jsonb(old) - 'vigente_hasta') then raise exception 'Una versión publicada no se cambia: crea otra' using errcode = '23514'; end if;
    if tg_table_name = 'partida_versiones' then
      if not exists (select 1 from partida_catalogos where id = new.catalogo_id and workspace_id = new.workspace_id) then raise exception 'Catálogo no disponible' using errcode = '23514'; end if;
    elsif not exists (select 1 from partida_catalogos where id = new.origen_id and workspace_id = new.workspace_id and lado = 'origen') or not exists (select 1 from partida_catalogos where id = new.destino_id and workspace_id = new.workspace_id and lado = 'destino') then
      raise exception 'Hace falta un catálogo de origen y otro de destino' using errcode = '23514';
    end if;
  else
    if tg_table_name = 'partidas' then
      perform 1 from partida_versiones where id = (n->>'version_id')::uuid and workspace_id = (n->>'workspace_id')::uuid and publicada_en is null for share;
    else
      perform 1 from equivalencias where id = (n->>'equivalencia_id')::uuid and workspace_id = (n->>'workspace_id')::uuid and publicada_en is null for share;
    end if;
    -- Al borrar la versión en borrador, sus líneas caen detrás y ya no la encuentran.
    if not found and not (tg_op = 'DELETE' and pg_trigger_depth() > 1) then raise exception 'Una versión publicada no se cambia: crea otra' using errcode = '23514'; end if;
    if tg_op = 'DELETE' then return old; end if;
    if tg_table_name = 'equivalencia_reglas' then
      foreach lado_ in array array['origen', 'destino'] loop
        if jsonb_typeof(v->lado_) <> 'array' or jsonb_array_length(v->lado_) not between 1 and 50 or exists (select 1 from jsonb_array_elements(v->lado_) x where jsonb_typeof(x->'cantidad') is distinct from 'number'
            or (x->>'cantidad')::numeric <= 0 or btrim(coalesce(x->>'codigo', '')) = '') or (select count(*) <> count(distinct x->>'codigo') from jsonb_array_elements(v->lado_) x) then
          raise exception 'Cada lado necesita al menos una partida, sin repetir y con cantidad mayor que cero' using errcode = '23514';
        end if;
      end loop;
      if exists (select 1 from zonas where id = new.zona_id and workspace_id <> new.workspace_id) or exists (select 1 from tipos_infraestructura where id = new.tipo_id and workspace_id <> new.workspace_id) then
        raise exception 'El ámbito no pertenece a este espacio' using errcode = '23514'; end if;
    end if;
  end if;
  return new;
end $$;

-- Catálogos ---------------------------------------------------------------------------------------------------------------------------------
-- Prepara la versión siguiente con las partidas de la última. La vigente no se toca.
create function public.catalogo_nueva_version(p_catalogo uuid, p_desde date) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare c partida_catalogos; u partida_versiones; r uuid;
begin
  select * into c from partida_catalogos where id = p_catalogo for update;
  if not found or not permiso_interno(c.workspace_id, 'budget', 'write') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if exists (select 1 from partida_versiones where catalogo_id = c.id and publicada_en is null) then raise exception 'Ya hay una versión en preparación' using errcode = '23514'; end if;
  select * into u from partida_versiones where catalogo_id = c.id order by numero desc limit 1;
  insert into partida_versiones(workspace_id, catalogo_id, numero, vigente_desde) values (c.workspace_id, c.id, coalesce(u.numero, 0) + 1, p_desde) returning id into r;
  insert into partidas(workspace_id, version_id, codigo, descripcion, unidad, precio) select workspace_id, r, codigo, descripcion, unidad, precio from partidas where version_id = u.id;
  return r;
end $$;

-- Carga revisable en un borrador: dice qué pasaría con cada fila y solo aplica si no hay errores. Lo que no viene en el fichero se avisa, no se borra.
create function public.partidas_importar(p_version uuid, p_filas jsonb, p_aplicar boolean) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare v partida_versiones; r jsonb;
begin
  select * into v from partida_versiones where id = p_version for update;
  if not found or not permiso_interno(v.workspace_id, 'budget', 'write') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if v.publicada_en is not null then raise exception 'Una versión publicada no se cambia: crea otra' using errcode = '23514'; end if;
  if jsonb_typeof(p_filas) <> 'array' or jsonb_array_length(p_filas) not between 1 and 20000 then raise exception 'El fichero debe tener entre 1 y 20 000 partidas' using errcode = '23514'; end if;
  create temp table if not exists filas_ (n int, codigo text, descripcion text, unidad text, precio numeric, fallo text) on commit drop;
  truncate filas_;
  insert into filas_ select n, btrim(f->>'codigo'), btrim(f->>'descripcion'), btrim(f->>'unidad'),
      case when f->>'precio' ~ '^\d{1,10}(\.\d{1,4})?$' then (f->>'precio')::numeric end,
      case when btrim(coalesce(f->>'codigo', '')) = '' then 'Falta el código' when length(btrim(f->>'codigo')) > 100 then 'Código demasiado largo' when btrim(coalesce(f->>'descripcion', '')) = '' then 'Falta la descripción'
        when btrim(coalesce(f->>'unidad', '')) = '' then 'Falta la unidad' when length(btrim(f->>'unidad')) > 30 then 'Unidad demasiado larga' when btrim(coalesce(f->>'precio', '')) <> '' and f->>'precio' !~ '^\d{1,10}(\.\d{1,4})?$' then 'Precio no válido' end
    from jsonb_array_elements(p_filas) with ordinality x(f, n);
  update filas_ set fallo = 'Código repetido en el fichero' where fallo is null and codigo in (select codigo from filas_ where codigo <> '' group by codigo having count(*) > 1);
  select jsonb_build_object('filas', jsonb_agg(jsonb_build_object('fila', f.n, 'codigo', f.codigo, 'resultado', case when f.fallo is not null then 'error' when p.id is null then 'nueva'
      when (p.descripcion, p.unidad, p.precio) is not distinct from (f.descripcion, f.unidad, f.precio) then 'igual' else 'cambia' end, 'motivo', f.fallo) order by f.n)) into r
    from filas_ f left join partidas p on p.version_id = v.id and p.codigo = f.codigo;
  r := r || jsonb_build_object('ausentes', (select coalesce(jsonb_agg(codigo order by codigo), '[]') from partidas where version_id = v.id and codigo not in (select codigo from filas_ where codigo is not null)));
  if p_aplicar then
    if exists (select 1 from filas_ where fallo is not null) then raise exception 'Hay filas con errores: no se ha cargado nada' using errcode = '23514'; end if;
    insert into partidas(workspace_id, version_id, codigo, descripcion, unidad, precio) select v.workspace_id, v.id, codigo, descripcion, unidad, precio from filas_
      on conflict (version_id, codigo) do update set descripcion = excluded.descripcion, unidad = excluded.unidad, precio = excluded.precio;
  end if;
  return r || jsonb_build_object('aplicada', p_aplicar);
end $$;

create function public.catalogo_publicar(p_version uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare v partida_versiones;
begin
  select * into v from partida_versiones where id = p_version for update;
  if not found or not permiso_interno(v.workspace_id, 'budget', 'write') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if v.publicada_en is not null then raise exception 'Ya está publicada' using errcode = '23514'; end if;
  if not exists (select 1 from partidas where version_id = v.id) then raise exception 'La versión no tiene partidas' using errcode = '23514'; end if;
  if exists (select 1 from partida_versiones where catalogo_id = v.catalogo_id and publicada_en is not null and vigente_desde >= v.vigente_desde) then raise exception 'Debe empezar después de la versión anterior' using errcode = '23514'; end if;
  update partida_versiones set vigente_hasta = v.vigente_desde - 1 where catalogo_id = v.catalogo_id and publicada_en is not null and (vigente_hasta is null or vigente_hasta >= v.vigente_desde);
  update partida_versiones set publicada_en = now(), publicada_por = auth.uid() where id = v.id;
end $$;

create function public.catalogo_vigente(p_catalogo uuid, p_fecha date) returns uuid language sql stable set search_path = public, pg_temp as $$
  select id from partida_versiones where catalogo_id = p_catalogo and publicada_en is not null and p_fecha between vigente_desde and coalesce(vigente_hasta, 'infinity') $$;

-- Equivalencias -----------------------------------------------------------------------------------------------------------------------------
create function public.equivalencia_nueva(p_origen uuid, p_destino uuid, p_desde date) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare w uuid; u equivalencias; r uuid;
begin
  select workspace_id into w from partida_catalogos where id = p_origen for update;
  if w is null or not permiso_interno(w, 'budget', 'write') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if exists (select 1 from equivalencias where origen_id = p_origen and destino_id = p_destino and publicada_en is null) then raise exception 'Ya hay una versión en preparación' using errcode = '23514'; end if;
  select * into u from equivalencias where origen_id = p_origen and destino_id = p_destino order by numero desc limit 1;
  insert into equivalencias(workspace_id, origen_id, destino_id, numero, vigente_desde) values (w, p_origen, p_destino, coalesce(u.numero, 0) + 1, p_desde) returning id into r;
  insert into equivalencia_reglas(workspace_id, equivalencia_id, orden, origen, destino, enteros, tipo_id, zona_id, minimo, maximo, nota)
    select workspace_id, r, orden, origen, destino, enteros, tipo_id, zona_id, minimo, maximo, nota from equivalencia_reglas where equivalencia_id = u.id;
  return r;
end $$;

-- Códigos de las reglas que no están en los catálogos vigentes ese día.
create function public.equivalencia_faltas(p_id uuid, p_fecha date default null) returns table (orden int, lado text, codigo text) language sql stable set search_path = public, pg_temp as $$
  select r.orden, l.lado, x->>'codigo' from equivalencias e join equivalencia_reglas r on r.equivalencia_id = e.id
    cross join lateral (values ('origen', r.origen, e.origen_id), ('destino', r.destino, e.destino_id)) l(lado, lineas, catalogo) cross join lateral jsonb_array_elements(l.lineas) x
  where e.id = p_id and not exists (select 1 from partidas p where p.version_id = catalogo_vigente(l.catalogo, coalesce(p_fecha, e.vigente_desde)) and p.codigo = x->>'codigo') order by 1, 2, 3 $$;

create function public.equivalencia_publicar(p_id uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare e equivalencias; f text;
begin
  select * into e from equivalencias where id = p_id for update;
  if not found or not permiso_interno(e.workspace_id, 'budget', 'write') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if e.publicada_en is not null then raise exception 'Ya está publicada' using errcode = '23514'; end if;
  if not exists (select 1 from equivalencia_reglas where equivalencia_id = e.id) then raise exception 'No hay ninguna regla' using errcode = '23514'; end if;
  select string_agg(distinct codigo, ', ') into f from (select codigo from equivalencia_faltas(e.id) limit 10) x;
  if f is not null then raise exception 'Códigos que no están en los catálogos vigentes: %', f using errcode = '23514'; end if;
  if exists (select 1 from equivalencias where origen_id = e.origen_id and destino_id = e.destino_id and publicada_en is not null and vigente_desde >= e.vigente_desde) then raise exception 'Debe empezar después de la versión anterior' using errcode = '23514'; end if;
  update equivalencias set vigente_hasta = e.vigente_desde - 1 where origen_id = e.origen_id and destino_id = e.destino_id and publicada_en is not null and (vigente_hasta is null or vigente_hasta >= e.vigente_desde);
  update equivalencias set publicada_en = now(), publicada_por = auth.uid() where id = e.id;
end $$;

-- Aplica las reglas a unas líneas [{"linea": 1, "codigo", "unidad", "cantidad"}]. No guarda nada: con la misma versión y las mismas líneas da siempre
-- lo mismo. Cada resultado dice de qué líneas y regla sale; lo que no encaja vuelve como excepción y nunca se rellena por aproximación.
create function public.equivalencia_aplicar(p_id uuid, p_lineas jsonb, p_fecha date, p_tipo uuid default null, p_zona uuid default null) returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare e equivalencias; vo uuid; vd uuid; pend jsonb := '[]'; exc jsonb := '[]'; sal jsonb := '[]'; l jsonb; p partidas; g equivalencia_reglas; k numeric; tomado jsonb; falta numeric; usa numeric; x jsonb; i int;
begin
  select * into e from equivalencias where id = p_id;
  if not found then raise exception 'Equivalencia no disponible' using errcode = '42501'; end if;
  if e.publicada_en is not null and not (p_fecha between e.vigente_desde and coalesce(e.vigente_hasta, 'infinity')) then raise exception 'Esta versión no estaba vigente ese día' using errcode = '23514'; end if;
  if jsonb_typeof(p_lineas) is distinct from 'array' or jsonb_array_length(p_lineas) > 2000 then raise exception 'Líneas no admitidas' using errcode = '23514'; end if;
  vo := catalogo_vigente(e.origen_id, p_fecha); vd := catalogo_vigente(e.destino_id, p_fecha);
  if vo is null or vd is null then raise exception 'Falta un catálogo vigente ese día' using errcode = '23514'; end if;
  for l in select t.v || jsonb_build_object('linea', coalesce(t.v->'linea', to_jsonb(t.n))) from jsonb_array_elements(p_lineas) with ordinality t(v, n) order by t.n loop
    select * into p from partidas where version_id = vo and codigo = btrim(l->>'codigo');
    if p.id is null then exc := exc || (l || '{"motivo": "codigo_desconocido"}');
    elsif jsonb_typeof(l->'cantidad') is distinct from 'number' or (l->>'cantidad')::numeric <= 0 then exc := exc || (l || '{"motivo": "cantidad_no_valida"}');
    elsif lower(btrim(coalesce(l->>'unidad', ''))) <> lower(p.unidad) then exc := exc || (l || jsonb_build_object('motivo', 'unidad_distinta', 'esperada', p.unidad));
    else pend := pend || jsonb_build_object('linea', l->'linea', 'codigo', p.codigo, 'unidad', p.unidad, 'queda', (l->>'cantidad')::numeric); end if;
  end loop;
  for g in select * from equivalencia_reglas r where r.equivalencia_id = e.id
      and (r.tipo_id is null or r.tipo_id = p_tipo or r.tipo_id = (select superior_id from tipos_infraestructura where id = p_tipo)) and (r.zona_id is null or p_zona in (select zonas_incluidas(r.zona_id))) order by r.orden loop
    select min(coalesce((select sum((q->>'queda')::numeric) from jsonb_array_elements(pend) q where q->>'codigo' = o->>'codigo'), 0) / (o->>'cantidad')::numeric) into k from jsonb_array_elements(g.origen) o;
    if g.enteros then k := floor(k); end if;
    continue when k <= 0 or k < g.minimo or k > g.maximo;
    tomado := '[]';
    for x in select * from jsonb_array_elements(g.origen) loop
      falta := round(k * (x->>'cantidad')::numeric, 6);
      for i in 0 .. jsonb_array_length(pend) - 1 loop
        exit when falta <= 0;
        continue when pend->i->>'codigo' <> x->>'codigo' or (pend->i->>'queda')::numeric <= 0;
        usa := least(falta, (pend->i->>'queda')::numeric); falta := falta - usa;
        pend := jsonb_set(pend, array[i::text, 'queda'], to_jsonb((pend->i->>'queda')::numeric - usa));
        tomado := tomado || jsonb_build_object('linea', pend->i->'linea', 'codigo', x->>'codigo', 'cantidad', trim_scale(usa));
      end loop;
    end loop;
    for x in select * from jsonb_array_elements(g.destino) loop
      select * into p from partidas where version_id = vd and codigo = x->>'codigo';
      if p.id is null then exc := exc || jsonb_build_object('codigo', x->>'codigo', 'motivo', 'destino_desconocido', 'regla', g.orden, 'origen', tomado);
      else sal := sal || jsonb_build_object('codigo', p.codigo, 'descripcion', p.descripcion, 'unidad', p.unidad, 'cantidad', trim_scale(round(k * (x->>'cantidad')::numeric, 6)), 'regla', g.orden, 'regla_id', g.id, 'origen', tomado); end if;
    end loop;
  end loop;
  -- Un resto por debajo de la precisión no es una partida sin equivalencia.
  select exc || coalesce(jsonb_agg(jsonb_build_object('linea', q->'linea', 'codigo', q->>'codigo', 'unidad', q->>'unidad', 'cantidad', trim_scale((q->>'queda')::numeric), 'motivo', 'sin_regla')), '[]') into exc
    from jsonb_array_elements(pend) q where (q->>'queda')::numeric > 0.000001;
  return jsonb_build_object('equivalencia', e.id, 'numero', e.numero, 'catalogo_origen', vo, 'catalogo_destino', vd, 'fecha', p_fecha, 'lineas', sal, 'excepciones', exc);
end $$;

-- Permisos: el módulo de costes. Técnicos, contratas y clientes no ven ni las partidas ni los precios. -------------------------------------
do $$ declare t text; f regprocedure; begin
  foreach t in array array['partida_catalogos', 'partida_versiones', 'partidas', 'equivalencias', 'equivalencia_reglas'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy lectura on public.%I for select to authenticated using (public.permiso_interno(workspace_id, ''budget'', ''read''))', t);
    execute format('create trigger coherencia before insert or update or delete on public.%I for each row execute function public.partidas_coherentes()', t);
    -- Las versiones nacen y se publican con las funciones de arriba; aquí solo se descarta un borrador.
    execute format('grant delete on public.%I to authenticated', t);
    execute format('create policy baja on public.%I for delete to authenticated using (public.permiso_interno(workspace_id, ''budget'', ''write''))', t);
    if t in ('partida_catalogos', 'partidas', 'equivalencia_reglas') then
      execute format('grant insert, update on public.%I to authenticated', t);
      execute format('create policy alta on public.%I for insert to authenticated with check (public.permiso_interno(workspace_id, ''budget'', ''write''))', t);
      execute format('create policy cambio on public.%I for update to authenticated using (public.permiso_interno(workspace_id, ''budget'', ''write'')) with check (public.permiso_interno(workspace_id, ''budget'', ''write''))', t);
    end if;
    if t <> 'partidas' then execute format('create trigger auditoria after insert or update or delete on public.%I for each row execute function public.auditar_configuracion()', t); end if;
  end loop;
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname in ('partidas_coherentes', 'catalogo_nueva_version', 'partidas_importar', 'catalogo_publicar', 'catalogo_vigente', 'equivalencia_nueva',
    'equivalencia_faltas', 'equivalencia_publicar', 'equivalencia_aplicar') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
    if f::text !~ 'partidas_coherentes' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;
