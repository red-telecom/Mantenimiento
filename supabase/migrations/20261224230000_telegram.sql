-- MR-062. El agente de ingeniería por Telegram: la misma biblioteca, permisos, instrucciones y registro que en la aplicación.
create table public.telegram_bot (
  unico boolean primary key default true check (unico), usuario text not null, ultimo bigint not null default 0
);
comment on table public.telegram_bot is 'Nombre del bot y último mensaje recibido. La clave del bot está en el .env del servidor (telegram.sh).';
create table public.telegram_ajustes (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade, autorizado boolean not null
);
create table public.telegram_vinculos (
  user_id uuid primary key references public.users(id) on delete cascade, workspace_id uuid not null references public.workspaces(id) on delete cascade,
  chat_id bigint unique, codigo bytea, caduca timestamptz, vinculado_en timestamptz
);
create trigger auditoria after insert or update or delete on public.telegram_ajustes for each row execute function public.ia_auditar();
alter table public.agente_consultas add column canal text not null default 'aplicacion' check (canal in ('aplicacion', 'telegram'));

do $$ declare t text; begin
  foreach t in array array['telegram_bot', 'telegram_ajustes', 'telegram_vinculos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- Lo que usa cada persona desde la aplicación
create function public.telegram_estado(p_workspace uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not permiso_interno(p_workspace, 'knowledge', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  return jsonb_build_object('bot', (select usuario from telegram_bot), 'administra', permiso_interno(p_workspace, 'ai_admin', 'write'),
    'autorizado', coalesce((select autorizado from telegram_ajustes where workspace_id = p_workspace), false),
    'vinculado', exists (select 1 from telegram_vinculos where user_id = auth.uid() and workspace_id = p_workspace and chat_id is not null));
end $$;
create function public.telegram_autorizar(p_workspace uuid, p_autorizado boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform ia_exigir(p_workspace, 'administrar');
  insert into telegram_ajustes values (p_workspace, p_autorizado) on conflict (workspace_id) do update set autorizado = excluded.autorizado;
end $$;
-- Código de un solo uso; solo se guarda su huella. Vincular otro teléfono sustituye al anterior.
create function public.telegram_codigo(p_workspace uuid) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare r text := replace(gen_random_uuid()::text, '-', '');
begin
  if not permiso_interno(p_workspace, 'knowledge', 'read') then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if not exists (select 1 from telegram_bot) or not exists (select 1 from telegram_ajustes where workspace_id = p_workspace and autorizado) then raise exception 'Telegram no está activado' using errcode = '23514'; end if;
  insert into telegram_vinculos(user_id, workspace_id, codigo, caduca) values (auth.uid(), p_workspace, sha256(r::bytea), now() + interval '10 minutes')
  on conflict (user_id) do update set workspace_id = excluded.workspace_id, codigo = excluded.codigo, caduca = excluded.caduca,
    chat_id = case when telegram_vinculos.workspace_id = excluded.workspace_id then telegram_vinculos.chat_id end;
  return r;
end $$;
create function public.telegram_desvincular() returns void language sql security definer set search_path = public, pg_temp as $$ delete from telegram_vinculos where user_id = auth.uid() $$;

-- Lo que usa el servidor
-- Cada mensaje se atiende una vez como mucho: es preferible repetir la pregunta a pagarla dos veces.
create function public.telegram_recibido(p_mensaje bigint) returns boolean language sql set search_path = public, pg_temp as $$
  with x as (update telegram_bot set ultimo = p_mensaje where ultimo < p_mensaje returning 1) select exists (select 1 from x) $$;
create function public.telegram_vincular(p_codigo text, p_chat bigint) returns boolean language plpgsql set search_path = public, pg_temp as $$
declare v telegram_vinculos;
begin
  select * into v from telegram_vinculos where codigo = sha256(p_codigo::bytea) and caduca > now() for update;
  if not found then return false; end if;
  delete from telegram_vinculos where chat_id = p_chat and user_id <> v.user_id;
  update telegram_vinculos set chat_id = p_chat, codigo = null, caduca = null, vinculado_en = now() where user_id = v.user_id;
  return true;
end $$;
create function public.telegram_olvidar(p_chat bigint) returns void language sql set search_path = public, pg_temp as $$ delete from telegram_vinculos where chat_id = p_chat $$;
-- Pregunta con la identidad y los permisos actuales de la persona vinculada. Lo restringido no sale por este canal aunque esa persona pueda verlo.
create function public.telegram_consultar(p_chat bigint, p_pregunta text) returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare v telegram_vinculos; antes text := current_setting('request.jwt.claims', true); c uuid; r jsonb;
begin
  select t.* into v from telegram_vinculos t join telegram_ajustes a on a.workspace_id = t.workspace_id and a.autorizado where t.chat_id = p_chat;
  if not found then raise exception 'Sin vincular' using errcode = '42501'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v.user_id, 'role', 'authenticated')::text, true);
  c := (agente_consultar(v.workspace_id, p_pregunta)->>'id')::uuid;
  update agente_consultas set canal = 'telegram' where id = c;
  r := agente_contexto(c, v.user_id) - 'reglas' - 'instrucciones' || jsonb_build_object('id', c, 'usuario', v.user_id, 'ia', to_jsonb(ia_disponibles(v.workspace_id)));
  perform set_config('request.jwt.claims', coalesce(antes, ''), true);
  return r;
end $$;

do $$ declare f regprocedure; begin
  for f in select oid::regprocedure from pg_proc where pronamespace = 'public'::regnamespace and proname like 'telegram\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
    if f::text ~ '^telegram_(estado|autorizar|codigo|desvincular)\(' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;
