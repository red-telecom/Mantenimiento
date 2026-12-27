-- MR-029, MR-033, MR-034, MR-036 y MR-045. Partidas ejecutadas de cada orden, con la propuesta del mapeo versionado y lo que queda sin
-- correspondencia. Cada cambio es una versión nueva: no se edita ni se borra. No hay importes ni columnas de ningún fichero.
-- Puntos de extensión: un importador del parte de contrata entrega sus líneas por orden_partidas_guardar, y el exportador del fichero final
-- (MR-035) parte de orden_partidas.resultado. Ninguno existe hasta tener las muestras.
create table public.orden_partidas (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  work_order_id uuid not null references public.work_orders(id), -- sin cascada: una orden con historial no se borra
  numero int not null,
  equivalencia_id uuid not null references public.equivalencias(id),
  fecha date not null, -- día de ejecución con el que se eligieron las vigencias
  declaradas jsonb not null, -- [{"linea", "codigo", "descripcion", "unidad", "cantidad"}]
  resultado jsonb not null, -- lo que devolvió equivalencia_aplicar ese momento: líneas propuestas y excepciones
  motivo text, -- obligatorio al rectificar
  autor_id uuid references public.users(id),
  momento timestamptz not null default clock_timestamp(),
  primary key (work_order_id, numero)
);
alter table public.orden_partidas enable row level security;
revoke all on public.orden_partidas from anon, authenticated;
grant select on public.orden_partidas to authenticated;
grant all on public.orden_partidas to service_role;
-- Como los catálogos: solo con el módulo de costes.
create policy lectura on public.orden_partidas for select to authenticated using (public.permiso_interno(workspace_id, 'budget', 'read'));
-- Quien aprueba tiene que haber visto la última versión.
create trigger revision_marca after insert on public.orden_partidas for each row execute function public.revision_marcar();

-- El historial de la revisión anota qué versión de las partidas había, sin códigos: lo ve gente sin permiso de costes.
create or replace function public.revision_foto(p_orden uuid) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'fichas', coalesce((select jsonb_agg(jsonb_build_object('nombre', nombre, 'uso', uso, 'version', version, 'estado', estado, 'respuestas', respuestas) order by nombre) from orden_fichas where work_order_id = p_orden), '[]'),
    'material', coalesce((select jsonb_agg(jsonb_build_object('articulo', inventory_item_id, 'tipo', movement_type, 'cantidad', quantity)) from inventory_stock_movements where work_order_id = p_orden), '[]'),
    'partidas', (select max(numero) from orden_partidas where work_order_id = p_orden)) $$;

-- Con p_guardar falso solo enseña el resultado. p_vista es la última versión que se ha leído (0 si no había ninguna).
create function public.orden_partidas_guardar(p_orden uuid, p_equivalencia uuid, p_lineas jsonb, p_vista int, p_motivo text default null, p_guardar boolean default true)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare x orden_revisiones := revision_para_gestionar(p_orden); o work_orders; e equivalencias; u orden_partidas; dia date; vo uuid; lineas_ jsonb; r jsonb;
  motivo_ text := nullif(btrim(p_motivo), '');
begin
  if not coalesce(permiso_interno(x.workspace_id, 'budget', 'write'), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  select * into o from work_orders where id = p_orden;
  if o.status <> 'completed' then raise exception 'La orden no está terminada' using errcode = '23514'; end if;
  select * into e from equivalencias where id = p_equivalencia and workspace_id = x.workspace_id and publicada_en is not null;
  if not found then raise exception 'Equivalencia no disponible' using errcode = '23514'; end if;
  if jsonb_typeof(p_lineas) is distinct from 'array' or jsonb_array_length(p_lineas) > 500 or exists (select 1 from jsonb_array_elements(p_lineas) l
      where btrim(coalesce(l->>'codigo', '')) = '' or length(l->>'codigo') > 100 or jsonb_typeof(l->'cantidad') is distinct from 'number') then
    raise exception 'Cada línea necesita código y cantidad, hasta 500 líneas' using errcode = '23514';
  end if;
  select (coalesce(o.completed_at, o.updated_at) at time zone coalesce(timezone, 'Europe/Madrid'))::date into dia from workspaces where id = x.workspace_id;
  vo := catalogo_vigente(e.origen_id, dia);
  -- Sin unidad, la del catálogo; un código que no está llega tal cual y sale como excepción.
  select coalesce(jsonb_agg(jsonb_build_object('linea', t.n, 'codigo', btrim(t.l->>'codigo'), 'descripcion', p.descripcion,
      'unidad', coalesce(nullif(btrim(t.l->>'unidad'), ''), p.unidad), 'cantidad', t.l->'cantidad') order by t.n), '[]') into lineas_
    from jsonb_array_elements(p_lineas) with ordinality t(l, n) left join partidas p on p.version_id = vo and p.codigo = btrim(t.l->>'codigo');
  r := equivalencia_aplicar(e.id, lineas_, dia, o.tipo_id, o.zona_id);
  if not p_guardar then return jsonb_build_object('declaradas', lineas_, 'resultado', r); end if;

  if x.estado = 'aprobada' then raise exception 'La orden ya está aprobada. Reábrela primero' using errcode = '23514'; end if;
  select * into u from orden_partidas where work_order_id = p_orden order by numero desc limit 1;
  -- Repetir el envío no crea otra versión; si la propuesta ha cambiado (día, infraestructura o zona), sí.
  if u.numero is not null and u.declaradas = lineas_ and u.fecha = dia and u.resultado = r then return jsonb_build_object('numero', u.numero); end if;
  if p_vista is distinct from coalesce(u.numero, 0) then raise exception 'Otra persona ha cambiado las partidas. Actualiza y repite el cambio' using errcode = '23514'; end if;
  if u.numero is not null and motivo_ is null then raise exception 'Indica el motivo' using errcode = '23514'; end if;
  if u.numero is null and jsonb_array_length(lineas_) = 0 then raise exception 'Anota al menos una partida' using errcode = '23514'; end if;
  insert into orden_partidas(workspace_id, work_order_id, numero, equivalencia_id, fecha, declaradas, resultado, motivo, autor_id)
  values (x.workspace_id, p_orden, coalesce(u.numero, 0) + 1, e.id, dia, lineas_, r, motivo_, auth.uid());
  return jsonb_build_object('numero', coalesce(u.numero, 0) + 1);
end $$;
revoke all on function public.orden_partidas_guardar(uuid, uuid, jsonb, int, text, boolean) from public, anon, authenticated;
grant execute on function public.orden_partidas_guardar(uuid, uuid, jsonb, int, text, boolean) to authenticated;

-- No se aprueba una propuesta que ya no es la que saldría hoy de la orden (reabierta y cambiada de día, infraestructura o zona).
create function public.orden_partidas_al_dia() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare u orden_partidas; o work_orders; dia date; r jsonb;
begin
  select * into u from orden_partidas where work_order_id = new.work_order_id order by numero desc limit 1;
  if not found then return new; end if;
  select * into o from work_orders where id = new.work_order_id;
  select (coalesce(o.completed_at, o.updated_at) at time zone coalesce(timezone, 'Europe/Madrid'))::date into dia from workspaces where id = new.workspace_id;
  begin
    r := equivalencia_aplicar(u.equivalencia_id, u.declaradas, dia, o.tipo_id, o.zona_id);
  exception when check_violation then r := null; -- la equivalencia ya no vale ese día
  end;
  if r is distinct from u.resultado then
    raise exception 'La propuesta de partidas ha cambiado con la orden. Rectifica las partidas antes de aprobar' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function public.orden_partidas_al_dia() from public, anon, authenticated;
create trigger partidas_al_dia before update of estado on public.orden_revisiones for each row
  when (new.estado = 'aprobada') execute function public.orden_partidas_al_dia();

-- Una versión en filas sumadas: lo declarado, lo que propone el mapeo y lo que no tiene correspondencia.
create function public.partidas_filas(p_declaradas jsonb, p_resultado jsonb) returns table (seccion text, codigo text, unidad text, causa text, descripcion text, cantidad numeric)
language sql immutable set search_path = public, pg_temp as $$
  select s, l->>'codigo', coalesce(l->>'unidad', ''), coalesce(l->>'motivo', ''), max(l->>'descripcion'),
      trim_scale(sum(case when jsonb_typeof(l->'cantidad') = 'number' then (l->>'cantidad')::numeric end))
  from (values ('declarada', p_declaradas), ('propuesta', p_resultado->'lineas'), ('sin_correspondencia', p_resultado->'excepciones')) v(s, filas)
    cross join lateral jsonb_array_elements(v.filas) l
  group by 1, 2, 3, 4 $$;

-- Conciliación de las órdenes terminadas en el periodo: última versión frente a la anterior. Con los permisos de quien pregunta.
create function public.informe_partidas(p_workspace uuid, p_desde date, p_hasta date, p_contrata uuid default null, p_zona uuid default null)
returns jsonb language plpgsql stable set search_path = public, pg_temp as $$
declare tz text; zonas_ uuid[] := case when p_zona is not null then array(select zonas_incluidas(p_zona)) end; r jsonb;
begin
  if not coalesce(permiso_interno(p_workspace, 'reports', 'read') and permiso_interno(p_workspace, 'work_orders', 'read') and permiso_interno(p_workspace, 'budget', 'read'), false) then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 366 then raise exception 'El periodo va de 1 a 367 días' using errcode = '23514'; end if;
  select coalesce(timezone, 'Europe/Madrid') into tz from workspaces where id = p_workspace;

  with ot as (
    select w.id as orden_id, w.number as orden, w.title as titulo, w.vendor_id, w.zona_id, coalesce(w.completed_at, w.updated_at) as terminada,
      i.numero as incidencia, t.id_externo as ticket, v.estado as revision
    from work_orders w left join incidencias i on i.id = w.incidencia_id left join tickets t on t.id = i.ticket_id
      left join orden_revisiones v on v.work_order_id = w.id
    where w.workspace_id = p_workspace and w.status = 'completed' and (p_contrata is null or w.vendor_id = p_contrata) and (zonas_ is null or w.zona_id = any (zonas_))
      and coalesce(w.completed_at, w.updated_at) >= p_desde::timestamp at time zone tz and coalesce(w.completed_at, w.updated_at) < (p_hasta + 1)::timestamp at time zone tz
  ), ultima as (
    select distinct on (p.work_order_id) p.* from orden_partidas p join ot on ot.orden_id = p.work_order_id order by p.work_order_id, p.numero desc
  ), ahora as (
    select u.work_order_id as orden_id, f.* from ultima u cross join lateral partidas_filas(u.declaradas, u.resultado) f
  ), antes as (
    select u.work_order_id as orden_id, f.* from ultima u join orden_partidas p on p.work_order_id = u.work_order_id and p.numero = u.numero - 1
      cross join lateral partidas_filas(p.declaradas, p.resultado) f
  ), filas as (
    select coalesce(a.orden_id, b.orden_id) as orden_id, coalesce(a.seccion, b.seccion) as seccion, coalesce(a.codigo, b.codigo) as codigo,
      coalesce(a.unidad, b.unidad) as unidad, coalesce(a.causa, b.causa) as causa, coalesce(a.descripcion, b.descripcion) as descripcion,
      a.cantidad, b.cantidad as anterior
    from ahora a full join antes b on (a.orden_id, a.seccion, a.codigo, a.unidad, a.causa) = (b.orden_id, b.seccion, b.codigo, b.unidad, b.causa)
  )
  select jsonb_agg(to_jsonb(ot) || jsonb_build_object('version', u.numero, 'equivalencia', e.numero, 'fecha', u.fecha, 'rectificacion', u.motivo, 'momento', u.momento, 'autor_id', u.autor_id,
      'seccion', coalesce(f.seccion, 'sin_anotar'), 'codigo', f.codigo, 'descripcion', f.descripcion, 'unidad', nullif(f.unidad, ''), 'causa', nullif(f.causa, ''),
      'cantidad', f.cantidad, 'anterior', f.anterior, 'diferencia', case when u.numero > 1 then trim_scale(coalesce(f.cantidad, 0) - coalesce(f.anterior, 0)) end)
    order by ot.terminada desc, ot.orden, f.seccion, f.codigo) into r
  from ot left join ultima u on u.work_order_id = ot.orden_id left join equivalencias e on e.id = u.equivalencia_id left join filas f on f.orden_id = ot.orden_id;
  return coalesce(r, '[]');
end $$;
revoke all on function public.partidas_filas(jsonb, jsonb), public.informe_partidas(uuid, date, date, uuid, uuid) from public, anon, authenticated;
grant execute on function public.partidas_filas(jsonb, jsonb), public.informe_partidas(uuid, date, date, uuid, uuid) to authenticated, service_role;
