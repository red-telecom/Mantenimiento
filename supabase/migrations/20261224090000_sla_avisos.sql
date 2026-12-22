-- MR-042. Avisos y escalado de los plazos. Los calcula la base cada minuto, sin navegador.
-- Los umbrales y los destinatarios los decide la empresa: no se crea ninguno por defecto.
create table public.sla_avisos (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  objetivo text check (objetivo in ('respuesta', 'en_sitio', 'restablecimiento', 'definitivo')), -- vacío: todos
  minutos int not null check (minutos between -43200 and 43200), -- positivo: antes de vencer; negativo: después
  rol_id uuid references public.workspace_role_templates(id) on delete cascade,
  persona_id uuid references public.users(id) on delete cascade, -- sin rol ni persona: quien responde de la incidencia
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (num_nonnulls(rol_id, persona_id) <= 1),
  unique nulls not distinct (workspace_id, objetivo, minutos, rol_id, persona_id)
);
-- Lo ya avisado. Si una pausa mueve el vencimiento es otro plazo y se vuelve a avisar.
create table public.sla_avisos_enviados (
  aviso_id uuid not null references public.sla_avisos(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  incidencia_id uuid not null,
  objetivo text not null,
  vence_en timestamptz not null,
  enviado_en timestamptz not null default now(),
  destinatarios int not null,
  primary key (aviso_id, incidencia_id, objetivo, vence_en),
  foreign key (workspace_id, incidencia_id) references public.incidencias(workspace_id, id) on delete cascade
);
create index sla_avisos_enviados_incidencia on public.sla_avisos_enviados (incidencia_id);

create function public.sla_aviso_valido() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.rol_id is not null and not exists (select 1 from workspace_role_templates where id = new.rol_id and workspace_id = new.workspace_id) then
    raise exception 'El rol no es de esta empresa' using errcode = '23514';
  elsif new.persona_id is not null and not exists (select 1 from workspace_members where user_id = new.persona_id and workspace_id = new.workspace_id) then
    raise exception 'La persona no es de esta empresa' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger valido before insert or update on public.sla_avisos for each row execute function public.sla_aviso_valido();
create trigger actualizado before update on public.sla_avisos for each row execute function public.update_updated_at_column();
create trigger auditoria after insert or update or delete on public.sla_avisos for each row execute function public.auditar_configuracion();

insert into public.notification_types(code, description, email_pref_key, push_pref_key) values
  ('sla_aviso', 'Plazo de una incidencia próximo a vencer o vencido', 'taskAssignmentsEmail', 'taskAssignmentsPush');

-- Quien responde: la persona de la incidencia; si no hay, la de esa infraestructura en su zona o en la superior más
-- cercana; y si tampoco, quien es titular de la empresa. Un aviso nunca se queda sin destinatario.
create function public.incidencia_responsable(i public.incidencias) returns uuid
language sql stable security definer set search_path = public, pg_temp as $$
  with recursive sup as (
    select z.id, z.superior_id, 0 as n from zonas z where z.id = i.zona_id
    union all select z.id, z.superior_id, s.n + 1 from zonas z join sup s on z.id = s.superior_id)
  select coalesce(i.responsable_id,
    (select a.responsable_id from sup join zona_infraestructuras a on a.zona_id = sup.id
      where a.responsable_id is not null and current_date between a.vigente_desde and coalesce(a.vigente_hasta, 'infinity')
        and (a.tipo_id = i.tipo_id or a.tipo_id = (select superior_id from tipos_infraestructura where id = i.tipo_id))
      order by sup.n, a.tipo_id <> i.tipo_id limit 1),
    (select owner_id from workspaces where id = i.workspace_id)) $$;

create function public.sla_avisar(p_ahora timestamptz default now()) returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare a record; i incidencias; n int; total int := 0;
begin
  if not pg_try_advisory_xact_lock(hashtextextended('sla_avisar', 0)) then return 0; end if;
  for a in
    select v.id, v.rol_id, v.persona_id, v.minutos, p.incidencia_id, p.objetivo, p.vence_en
    from sla_avisos v join incidencias x on x.workspace_id = v.workspace_id and x.estado in ('abierta', 'en_curso', 'restablecida')
    join incidencia_plazos p on p.incidencia_id = x.id and p.cumplido_en is null and p.vence_en is not null and (v.objetivo is null or v.objetivo = p.objetivo)
    where v.activo and p.vence_en - make_interval(mins => v.minutos) <= p_ahora
      -- un aviso previo que llega tarde ya no sirve: ese caso es de los avisos de vencido
      and (v.minutos <= 0 or p.vence_en > p_ahora)
      and not exists (select 1 from sla_avisos_enviados e where e.aviso_id = v.id and e.incidencia_id = p.incidencia_id and e.objetivo = p.objetivo and e.vence_en = p.vence_en)
  loop
    begin -- cada aviso va aparte: si uno falla se reintenta al minuto siguiente sin arrastrar a los demás
      select * into strict i from incidencias where id = a.incidencia_id;
      insert into sla_avisos_enviados(aviso_id, workspace_id, incidencia_id, objetivo, vence_en, destinatarios) values (a.id, i.workspace_id, i.id, a.objetivo, a.vence_en, 0);
      insert into notifications(user_id, workspace_id, type, title, body, metadata)
      select d.persona, i.workspace_id, 'sla_aviso',
        'Incidencia ' || i.numero || ': ' || case a.objetivo when 'respuesta' then 'respuesta' when 'en_sitio' then 'llegada al lugar'
          when 'restablecimiento' then 'restablecimiento del servicio' else 'reparación definitiva' end || case when a.vence_en <= p_ahora then ' fuera de plazo' else ' a punto de vencer' end,
        i.titulo || ' · vence el ' || to_char(a.vence_en at time zone (select timezone from workspaces where id = i.workspace_id), 'DD/MM/YYYY HH24:MI'),
        jsonb_build_object('route', '/incidents/' || i.id)
      from (select m.user_id as persona from workspace_members m where m.workspace_id = i.workspace_id and m.role_template_id = a.rol_id
            union select a.persona_id where a.persona_id is not null
            union select incidencia_responsable(i) where not exists (select 1 from workspace_members m where m.workspace_id = i.workspace_id and (m.role_template_id = a.rol_id or m.user_id = a.persona_id))) d
      where d.persona is not null;
      get diagnostics n = row_count;
      update sla_avisos_enviados set destinatarios = n where aviso_id = a.id and incidencia_id = i.id and objetivo = a.objetivo and vence_en = a.vence_en;
      insert into incidencia_eventos(workspace_id, incidencia_id, suceso, detalle)
      values (i.workspace_id, i.id, 'aviso', jsonb_build_object('objetivo', a.objetivo, 'vence_en', a.vence_en, 'personas', n));
      total := total + 1;
    exception when others then
      raise warning 'Aviso % de la incidencia % sin enviar: %', a.id, a.incidencia_id, sqlerrm;
    end;
  end loop;
  return total;
end $$;

alter table public.sla_avisos enable row level security;
alter table public.sla_avisos_enviados enable row level security;
revoke all on public.sla_avisos, public.sla_avisos_enviados from anon, authenticated;
grant select, insert, update, delete on public.sla_avisos to authenticated;
grant select on public.sla_avisos_enviados to authenticated;
grant all on public.sla_avisos, public.sla_avisos_enviados to service_role;
create policy lectura on public.sla_avisos for select to authenticated using (public.has_workspace_module_permission(workspace_id, 'work_orders', 'read') and not public.is_external_portal_user(workspace_id));
create policy alta on public.sla_avisos for insert to authenticated with check (public.has_workspace_module_permission(workspace_id, 'settings', 'write') and not public.is_external_portal_user(workspace_id));
create policy cambio on public.sla_avisos for update to authenticated using (public.has_workspace_module_permission(workspace_id, 'settings', 'write') and not public.is_external_portal_user(workspace_id)) with check (public.has_workspace_module_permission(workspace_id, 'settings', 'write') and not public.is_external_portal_user(workspace_id));
create policy baja on public.sla_avisos for delete to authenticated using (public.has_workspace_module_permission(workspace_id, 'settings', 'write') and not public.is_external_portal_user(workspace_id));
create policy lectura on public.sla_avisos_enviados for select to authenticated using (public.ve_incidencia(workspace_id, incidencia_id));
revoke all on function public.sla_aviso_valido(), public.incidencia_responsable(public.incidencias), public.sla_avisar(timestamptz) from public, anon, authenticated;

select cron.schedule('sla_avisos', '* * * * *', 'select public.sla_avisar()');
-- El registro de pg_cron crece con cada ejecución y nadie lo recortaba.
select cron.schedule('limpiar_registro_cron', '17 3 * * *', $$delete from cron.job_run_details where end_time < now() - interval '14 days'$$);
