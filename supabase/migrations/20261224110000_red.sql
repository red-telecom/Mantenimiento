-- MR-038. Trazado de los tramos, puntos de entrada de la red, importación revisable y afectación por topología.
alter table public.activos_red
  add column trazado jsonb check (trazado is null or jsonb_typeof(trazado) = 'array' and jsonb_array_length(trazado) between 2 and 5000), -- [[lat, lon], ...]
  add column precision_m int check (precision_m between 0 and 100000), -- vacío: no se sabe
  add column cabecera boolean not null default false, -- por aquí entra el servicio
  add check (clase = 'tramo' or trazado is null),
  add check (clase = 'nodo' or not cabecera);

create function public.activo_trazado_valido() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if exists (select 1 from jsonb_array_elements(new.trazado) p where case when jsonb_typeof(p) = 'array' and jsonb_array_length(p) = 2 and jsonb_typeof(p->0) = 'number' and jsonb_typeof(p->1) = 'number'
      then abs((p->>0)::numeric) > 90 or abs((p->>1)::numeric) > 180 else true end) then
    raise exception 'El trazado tiene coordenadas no válidas' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger trazado_valido before insert or update of trazado on public.activos_red for each row when (new.trazado is not null) execute function public.activo_trazado_valido();

-- Qué queda sin servicio si falla un activo: lo que se alcanza desde las cabeceras con él y sin él. Solo cuenta lo que está en servicio.
create function public.activo_afectacion(p_activo uuid) returns table (activo_id uuid)
language sql stable set search_path = public, pg_temp as $$
  with recursive a as (select * from activos_red where id = p_activo),
  red as (select r.* from activos_red r join a on a.workspace_id = r.workspace_id where r.estado = 'en_servicio' or r.id = a.id),
  aristas as (select id, origen_id as de, destino_id as para from red where clase = 'tramo' and origen_id is not null and destino_id is not null
              union all select id, destino_id, origen_id from red where clase = 'tramo' and origen_id is not null and destino_id is not null),
  con as (select id from red where cabecera union select x.para from con join aristas x on x.de = con.id join red n on n.id = x.para),
  sin as (select id from red where cabecera and id <> p_activo
          union select x.para from sin join aristas x on x.de = sin.id and x.id <> p_activo join red n on n.id = x.para where x.para <> p_activo),
  nodos as (select id from con except select id from sin)
  select id from nodos where id <> p_activo
  union select r.id from red r where r.clase = 'elemento' and (r.superior_id = p_activo or r.superior_id in (select id from nodos))
$$;

create function public.zona_ruta(p_zona uuid) returns text language sql stable set search_path = public, pg_temp as $$
  with recursive s as (select nombre, superior_id, 0 as n from zonas where id = p_zona union all select z.nombre, z.superior_id, s.n + 1 from zonas z join s on z.id = s.superior_id)
  select string_agg(nombre, '/' order by n desc) from s $$;

-- Importa filas con las claves de activos_red; los demás activos, la zona y el tipo se citan por código o nombre.
-- Devuelve por fila [{linea, codigo, accion: nuevo|cambia|igual|error, mensaje}]. Con p_aplicar falso, o si alguna fila tiene un error, lo
-- deshace todo: la vista previa comprueba exactamente lo mismo que la importación. No borra nada ni vacía un dato que no venga.
create function public.activos_importar(p_workspace uuid, p_filas jsonb, p_aplicar boolean default false)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare f record; v jsonb; c text; hay activos_red; e text; aviso text; cambia boolean; salida jsonb[] := '{}'; pendientes jsonb := '[]';
  t uuid; z uuid; n int; clases jsonb := '{}'; vistos text[] := '{}';
begin
  if not coalesce(gestiona_incidencias(p_workspace), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if jsonb_typeof(p_filas) is distinct from 'array' or jsonb_array_length(p_filas) not between 1 and 5000 then
    raise exception 'Importa entre 1 y 5000 filas cada vez' using errcode = '23514';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('activos' || p_workspace, 0));
  select coalesce(jsonb_object_agg(upper(btrim(a.codigo)), a.clase), '{}') into clases from activos_red a where a.workspace_id = p_workspace;
  select clases || coalesce(jsonb_object_agg(upper(btrim(x->>'codigo')), x->>'clase') filter (where btrim(x->>'codigo') <> '' and x->>'clase' is not null), '{}') into clases from jsonb_array_elements(p_filas) x;
  begin

  for f in select x.fila, x.n from jsonb_array_elements(p_filas) with ordinality x(fila, n) loop
    -- una celda vacía es un dato que no se informa
    select coalesce(jsonb_object_agg(k.key, k.value), '{}') into v from jsonb_each(f.fila) k where k.value <> 'null' and k.value <> '""';
    c := btrim(v->>'codigo'); e := null; aviso := null; t := null; z := null;
    hay := null; select * into hay from activos_red a where a.workspace_id = p_workspace and upper(btrim(a.codigo)) = upper(c);
    if coalesce(c, '') = '' then e := 'Falta el código';
    elsif upper(c) = any (vistos) then e := 'El código está repetido en el fichero';
    elsif hay.id is null and (v->>'nombre' is null or v->>'clase' is null or v->>'tipo' is null) then e := 'Un activo nuevo necesita nombre, clase y tipo';
    elsif v ? 'clase' and v->>'clase' not in ('nodo', 'tramo', 'elemento') then e := 'La clase es nodo, tramo o elemento';
    elsif hay.id is not null and v ? 'clase' and v->>'clase' <> hay.clase then e := 'La clase de un activo no se cambia';
    elsif v ? 'estado' and v->>'estado' not in ('previsto', 'en_servicio', 'fuera_de_servicio', 'retirado') then e := 'El estado no es válido';
    elsif (v ? 'latitud') <> (v ? 'longitud') then e := 'Faltan la latitud o la longitud';
    end if;
    vistos := vistos || upper(c);
    if e is null and v ? 'tipo' then
      select max(y.id::text)::uuid, count(*) into t, n from tipos_infraestructura y where y.workspace_id = p_workspace and lower(y.nombre) = lower(btrim(v->>'tipo'));
      if n <> 1 then e := 'No hay un único tipo llamado «' || (v->>'tipo') || '»'; end if;
    end if;
    if e is null and v ? 'zona' then
      select max(y.id::text)::uuid, count(*) into z, n from zonas y where y.workspace_id = p_workspace
        and case when v->>'zona' like '%/%' then lower(zona_ruta(y.id)) = lower(btrim(v->>'zona')) else lower(y.nombre) = lower(btrim(v->>'zona')) end;
      if n = 0 then e := 'No existe la zona «' || (v->>'zona') || '»';
      elsif n > 1 then e := 'Hay varias zonas «' || (v->>'zona') || '»: escribe la ruta, por ejemplo Comunidad/Provincia/Localidad'; end if;
    end if;
    if e is null then
      select string_agg(r.valor, ', ') into e from (values (v->>'situado_en'), (v->>'origen'), (v->>'destino')) r(valor) where r.valor is not null and not clases ? upper(btrim(r.valor));
      if e is not null then e := 'No existe ' || e; end if;
    end if;
    if e is null and hay.id is null and v ? 'latitud' then
      begin -- dos altas a menos de unos 15 metros suelen ser la misma
        select 'Puede ser el mismo que ' || a.codigo || ': está a menos de 15 metros' into aviso from activos_red a
        where a.workspace_id = p_workspace and a.clase = v->>'clase' and a.estado <> 'retirado' and abs(a.latitud - (v->>'latitud')::numeric) < 0.000135
          and abs(a.longitud - (v->>'longitud')::numeric) * cos(radians((v->>'latitud')::numeric)) < 0.000135 limit 1;
      exception when others then e := 'Las coordenadas no son números'; end;
    end if;
    if e is null then
      begin
        cambia := hay.id is null or exists (
          select 1 from jsonb_each_text(v) k where k.key in ('nombre', 'estado', 'ubicacion', 'notas') and btrim(k.value) is distinct from to_jsonb(hay)->>k.key)
          or v ? 'tipo' and t is distinct from hay.tipo_id or v ? 'zona' and z is distinct from hay.zona_id
          or v ? 'latitud' and ((v->>'latitud')::numeric(9, 6), (v->>'longitud')::numeric(9, 6)) is distinct from (hay.latitud, hay.longitud)
          or v ? 'precision_m' and (v->>'precision_m')::int is distinct from hay.precision_m or v ? 'cabecera' and (v->>'cabecera')::boolean is distinct from hay.cabecera
          or v ? 'trazado' and v->'trazado' is distinct from hay.trazado
          or v ? 'situado_en' and upper(btrim(v->>'situado_en')) is distinct from (select upper(btrim(a.codigo)) from activos_red a where a.id = hay.superior_id)
          or v ? 'origen' and upper(btrim(v->>'origen')) is distinct from (select upper(btrim(a.codigo)) from activos_red a where a.id = hay.origen_id)
          or v ? 'destino' and upper(btrim(v->>'destino')) is distinct from (select upper(btrim(a.codigo)) from activos_red a where a.id = hay.destino_id);
        if hay.id is null then
          insert into activos_red(workspace_id, codigo, nombre, clase, tipo_id, zona_id, estado, ubicacion, latitud, longitud, notas, trazado, precision_m, cabecera)
          values (p_workspace, c, btrim(v->>'nombre'), v->>'clase', t, z, coalesce(v->>'estado', 'en_servicio'), v->>'ubicacion', (v->>'latitud')::numeric, (v->>'longitud')::numeric,
            v->>'notas', v->'trazado', (v->>'precision_m')::int, coalesce((v->>'cabecera')::boolean, false)) returning * into hay;
          salida[f.n] := jsonb_build_object('accion', 'nuevo', 'mensaje', aviso);
        elsif cambia then
          update activos_red a set nombre = coalesce(btrim(v->>'nombre'), a.nombre), tipo_id = coalesce(t, a.tipo_id), zona_id = coalesce(z, a.zona_id), estado = coalesce(v->>'estado', a.estado),
            ubicacion = coalesce(btrim(v->>'ubicacion'), a.ubicacion), notas = coalesce(btrim(v->>'notas'), a.notas), latitud = coalesce((v->>'latitud')::numeric, a.latitud), longitud = coalesce((v->>'longitud')::numeric, a.longitud),
            trazado = coalesce(v->'trazado', a.trazado), precision_m = coalesce((v->>'precision_m')::int, a.precision_m), cabecera = coalesce((v->>'cabecera')::boolean, a.cabecera) where a.id = hay.id;
          salida[f.n] := jsonb_build_object('accion', 'cambia');
        else
          salida[f.n] := jsonb_build_object('accion', 'igual');
        end if;
        if cambia and (v ? 'situado_en' or v ? 'origen' or v ? 'destino') then
          pendientes := pendientes || jsonb_build_object('n', f.n, 'id', hay.id, 'sup', v->>'situado_en', 'ori', v->>'origen', 'des', v->>'destino');
        end if;
      exception when check_violation then e := case when sqlerrm like '%violates%' then 'Algún dato no corresponde a su clase o está fuera de rango' else sqlerrm end;
        when invalid_text_representation or numeric_value_out_of_range then e := 'Hay un número o un valor mal escrito';
      end;
    end if;
    if e is not null then salida[f.n] := jsonb_build_object('accion', 'error', 'mensaje', e); end if;
    salida[f.n] := salida[f.n] || jsonb_build_object('linea', f.n, 'codigo', c);
  end loop;
  -- Las referencias se resuelven al final: pueden apuntar a otra fila del mismo fichero.
  for f in select * from jsonb_to_recordset(pendientes) as i(n int, id uuid, sup text, ori text, des text) loop
    begin
      update activos_red a set superior_id = coalesce((select x.id from activos_red x where x.workspace_id = p_workspace and upper(btrim(x.codigo)) = upper(btrim(f.sup))), a.superior_id),
        origen_id = coalesce((select x.id from activos_red x where x.workspace_id = p_workspace and upper(btrim(x.codigo)) = upper(btrim(f.ori))), a.origen_id),
        destino_id = coalesce((select x.id from activos_red x where x.workspace_id = p_workspace and upper(btrim(x.codigo)) = upper(btrim(f.des))), a.destino_id) where a.id = f.id;
    exception when check_violation then
      salida[f.n] := salida[f.n] || jsonb_build_object('accion', 'error', 'mensaje', case when sqlerrm like '%violates%' then 'Los extremos solo van en tramos' else sqlerrm end);
    end;
  end loop;
  if not p_aplicar or exists (select 1 from unnest(salida) s where s->>'accion' = 'error') then raise exception using errcode = 'MR001', message = 'deshacer'; end if;
  exception when sqlstate 'MR001' then null; -- lo escrito se deshace; el resultado por fila se conserva
  end;
  return to_jsonb(salida);
end $$;
revoke all on function public.activo_trazado_valido(), public.activo_afectacion(uuid), public.zona_ruta(uuid), public.activos_importar(uuid, jsonb, boolean) from public, anon, authenticated;
grant execute on function public.activo_afectacion(uuid), public.zona_ruta(uuid), public.activos_importar(uuid, jsonb, boolean) to authenticated;
