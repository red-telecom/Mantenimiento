-- MR-016. Qué datos se guardan de cada activo según su tipo de infraestructura. Los define quien administra; no se siembra ninguno.
-- Un subtipo hereda los de su tipo. Mismo formato que las fichas técnicas, sin fotos.
alter table public.tipos_infraestructura add column atributos jsonb not null default '[]';
alter table public.activos_red add column atributos jsonb not null default '{}' check (jsonb_typeof(atributos) = 'object');

create function public.campos_validos(p_campos jsonb, p_minimo int) returns void language plpgsql immutable set search_path = public, pg_temp as $$
declare c jsonb; claves text[] := '{}';
begin
  if jsonb_typeof(p_campos) is distinct from 'array' or jsonb_array_length(p_campos) not between p_minimo and 100 then
    raise exception 'Se admiten entre % y 100 datos', p_minimo using errcode = '23514';
  end if;
  for c in select * from jsonb_array_elements(p_campos) loop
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
end $$;
create or replace function public.ficha_valida() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform campos_validos(new.campos, 1);
  return new;
end $$;

create function public.tipo_atributos_validos() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform campos_validos(new.atributos, 0);
  if new.atributos @> '[{"clase": "foto"}]' then raise exception 'Las fotos van en las fichas de los trabajos, no en el inventario' using errcode = '23514'; end if;
  return new;
end $$;
create trigger atributos before insert or update of atributos on public.tipos_infraestructura for each row execute function public.tipo_atributos_validos();

-- Al cambiar de tipo se quedan solo los datos que el tipo nuevo también tiene.
create function public.activo_atributos_validos() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare c jsonb; v jsonb; r jsonb := '{}';
begin
  for c in select x from tipos_infraestructura t left join tipos_infraestructura s on s.id = t.superior_id
      cross join lateral jsonb_array_elements(coalesce(s.atributos, '[]') || t.atributos) x where t.id = new.tipo_id loop
    v := new.atributos->(c->>'clave');
    continue when v is null or v = 'null';
    if jsonb_typeof(v) <> (case c->>'clase' when 'numero' then 'number' when 'si_no' then 'boolean' else 'string' end)
       or length(v #>> '{}') > 2000 or (c->>'clase' = 'opcion' and not (c->'opciones') @> v) then
      raise exception 'El valor de «%» no es válido', c->>'texto' using errcode = '23514';
    end if;
    r := r || jsonb_build_object(c->>'clave', v);
  end loop;
  new.atributos := r;
  return new;
end $$;
create trigger atributos before insert or update of atributos, tipo_id on public.activos_red for each row execute function public.activo_atributos_validos();
revoke all on function public.campos_validos(jsonb, int), public.tipo_atributos_validos(), public.activo_atributos_validos() from public, anon, authenticated;
