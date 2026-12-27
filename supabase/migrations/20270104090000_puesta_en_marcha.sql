-- MR-047. Centro de puesta en marcha: qué falta para empezar a trabajar, comprobado sobre la configuración que ya existe.
-- Solo lee: no crea ajustes, no activa canales ni proveedores y no tiene casillas que marcar. Lo que la base de datos no
-- puede saber sale como «manual», nunca como cumplido.

-- Lo que hacen las tareas del servidor y la aplicación no vería: copia, prueba de restauración y correo de prueba.
create table public.operacion_hitos (
  clave text primary key check (clave in ('copia', 'restauracion', 'correo_prueba')),
  momento timestamptz not null default now()
);
alter table public.operacion_hitos enable row level security;
revoke all on public.operacion_hitos from public, anon, authenticated;

create function public.puesta_en_marcha(p_workspace uuid)
returns table (clave text, grupo text, titulo text, porque text, ruta text, estado text, obligatorio boolean, detalle text)
language plpgsql stable security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare
  personas int; aprobadores int; tecnicos int; cuadrillas_ int; zonas_ int; almacenes_ int; articulos int; partidas_ int; partes int; sla int;
  red int; documentos int; canales_ok int; canales_mal int; ia_ok boolean; tareas_mal text; tareas_sin text; atascados int;
  copia timestamptz; restauracion timestamptz; correo timestamptz;
begin
  if not is_workspace_admin(p_workspace) then
    raise exception 'Solo quien administra puede ver la puesta en marcha' using errcode = '42501';
  end if;

  -- Las mismas reglas que para gestionar órdenes: escribir en órdenes y no ser de los que solo ven lo asignado.
  select count(*),
      count(*) filter (where p.es_admin or (com_puede_atender(p_workspace, p.user_id, 'work_orders') and p.rol <> 'field_technician')),
      count(*) filter (where p.rol = 'field_technician' and not p.es_admin)
    into personas, aprobadores, tecnicos
    from (select m.user_id, case when t.id is null then m.role::text else t.role end as rol,
        coalesce(t.is_admin, false) or m.role::text in ('admin', 'master_admin') as es_admin
      from workspace_members m left join workspace_role_templates t on t.id = m.role_template_id
      where m.workspace_id = p_workspace) p;
  select count(*) into cuadrillas_ from cuadrillas c where c.workspace_id = p_workspace and c.activa
    and exists (select 1 from cuadrilla_miembros x where x.cuadrilla_id = c.id);
  select count(*) into zonas_ from zonas z where z.workspace_id = p_workspace and z.activa
    and exists (select 1 from zona_infraestructuras i where i.zona_id = z.id and hoy() between i.vigente_desde and coalesce(i.vigente_hasta, 'infinity'));
  select count(*) into almacenes_ from almacenes a where a.workspace_id = p_workspace and a.activo and a.clase = 'almacen';
  select count(*) into articulos from inventory_items i where i.workspace_id = p_workspace and i.is_active;
  select count(*) into partidas_ from partida_versiones v where v.workspace_id = p_workspace and v.publicada_en is not null
    and hoy() between v.vigente_desde and coalesce(v.vigente_hasta, 'infinity');
  select count(*) into partes from fichas_tecnicas f where f.workspace_id = p_workspace and f.activa and f.uso = 'parte';
  select count(*) into sla from sla_asignaciones a join sla_politicas p on p.id = a.politica_id and p.activa
    where a.workspace_id = p_workspace and hoy() between a.vigente_desde and coalesce(a.vigente_hasta, 'infinity')
      and exists (select 1 from sla_versiones v where v.politica_id = p.id and v.publicada_en is not null and v.vigente_desde <= now());
  select count(*) into red from activos_red r where r.workspace_id = p_workspace;
  select count(*) into documentos from conocimientos k where k.workspace_id = p_workspace and k.estado = 'publicada';
  select count(*) filter (where c.estado = 'conectado'), count(*) filter (where c.estado <> 'conectado') into canales_ok, canales_mal
    from com_canales c where c.workspace_id = p_workspace and c.activo;
  ia_ok := exists (select 1 from ia_conexiones c where c.workspace_id = p_workspace and c.activa and c.autorizada)
    and exists (select 1 from ia_funciones f where f.workspace_id = p_workspace and f.activa);
  -- Las que aún no han terminado ninguna vez (recién instaladas, o diarias y semanales) tampoco constan como correctas.
  select string_agg(j.jobname, ', ' order by j.jobname) filter (where not j.active or u.status = 'failed'),
      string_agg(j.jobname, ', ' order by j.jobname) filter (where j.active and u.status is null)
    into tareas_mal, tareas_sin from cron.job j
    left join lateral (select d.status from cron.job_run_details d where d.jobid = j.jobid and d.status in ('succeeded', 'failed') order by d.runid desc limit 1) u on true;
  select count(*) into atascados from email_notification_queue q
    where q.workspace_id = p_workspace and q.delivered_at is null and q.delivery_attempts >= 10 and q.enqueued_at > now() - interval '1 day';
  select h.momento into copia from operacion_hitos h where h.clave = 'copia';
  select h.momento into restauracion from operacion_hitos h where h.clave = 'restauracion';
  select h.momento into correo from operacion_hitos h where h.clave = 'correo_prueba';

  return query
  select v.clave, v.grupo, v.titulo, v.porque, v.ruta,
    case when v.cumple is null then 'manual' when v.cumple then 'cumplido' else 'pendiente' end, v.obligatorio, v.detalle
  from (values
    ('personas', 'Personas y permisos', 'Las personas tienen su cuenta',
      'Cada anotación queda a nombre de quien la hace: una cuenta compartida lo impide.', '/team',
      personas >= 2, true, 'Personas con acceso: ' || personas || '.'),
    ('aprobadores', 'Personas y permisos', 'Una segunda persona puede aprobar partes',
      'Quien ejecuta un trabajo no lo aprueba, salvo quien administra. Sin una segunda persona no hay revisión independiente y, si la única no administra, la orden se queda sin aprobar.', '/settings/permission-matrix',
      aprobadores >= 2, true, 'Personas que pueden aprobar: ' || aprobadores || '.'),
    ('tecnicos', 'Personas y permisos', 'Hay técnicos de campo',
      'El trabajo en el teléfono y el aviso de cada orden llegan a quien la ejecuta.', '/team',
      tecnicos >= 1, true, 'Personas con rol de técnico: ' || tecnicos || '.'),
    ('cuadrillas', 'Personas y permisos', 'Cuadrillas con sus miembros',
      'Las órdenes se reparten y planifican por cuadrilla.', '/work-orders/crews',
      cuadrillas_ >= 1, true, 'Cuadrillas activas con miembros: ' || cuadrillas_ || '.'),
    ('zonas', 'Territorio y plazos', 'Zonas con su infraestructura',
      'La zona y el tipo de infraestructura deciden el plazo, el responsable y la ficha de cada aviso.', '/settings/zones',
      zonas_ >= 1, true, 'Zonas activas con infraestructura vigente: ' || zonas_ || '.'),
    ('sla', 'Territorio y plazos', 'Plazos de servicio publicados y aplicados',
      'Sin una política publicada y una regla que la aplique, las incidencias no tienen vencimiento ni aviso.', '/settings/sla',
      sla >= 1, true, 'Reglas vigentes con una política publicada: ' || sla || '. Que los plazos sean los contratados se revisa a mano.'),
    ('parte', 'Partes y material', 'Plantilla del parte de ejecución',
      'Es lo que el técnico rellena y la oficina revisa antes de cerrar.', '/settings/sheets',
      partes >= 1, true, 'Plantillas de parte en uso: ' || partes || '.'),
    ('almacenes', 'Partes y material', 'Almacén dado de alta',
      'El material entra, se entrega y se consume desde un almacén.', '/inventory?tab=warehouses',
      almacenes_ >= 1, true, 'Almacenes activos: ' || almacenes_ || '.'),
    ('articulos', 'Partes y material', 'Catálogo de material',
      'Sin artículos no se puede anotar el material gastado en una orden.', '/inventory',
      articulos >= 1, true, 'Artículos activos: ' || articulos || '.'),
    ('partidas', 'Partes y material', 'Catálogo de partidas publicado',
      'Sirve para valorar y conciliar lo ejecutado. Depende del catálogo que facilite la propiedad.', '/items',
      partidas_ >= 1, false, 'Versiones publicadas y vigentes: ' || partidas_ || '.'),
    ('red', 'Red y documentación', 'Inventario de red',
      'Permite situar una avería y ver qué se queda sin servicio.', '/network',
      red >= 1, false, 'Elementos de red: ' || red || '.'),
    ('documentos', 'Red y documentación', 'Documentación técnica publicada',
      'La consulta técnica solo responde con lo que se ha publicado.', '/knowledge',
      documentos >= 1, false, 'Documentos y respuestas publicados: ' || documentos || '.'),
    ('ia', 'Servicios opcionales', 'Inteligencia artificial',
      'Es opcional: todo funciona sin ella. Activarla envía información a un proveedor y exige autorizarlo.', '/settings/ai',
      ia_ok, false, case when ia_ok then 'Hay una conexión autorizada y alguna función encendida.' else 'Apagada.' end),
    ('canales', 'Servicios opcionales', 'WhatsApp, Telegram y correo entrante',
      'Son opcionales y vienen apagados. Necesitan número, bot o buzón propios.', '/settings/channels',
      canales_ok > 0 and canales_mal = 0, false,
      case when canales_ok + canales_mal = 0 then 'Apagados.' else 'Canales encendidos: ' || (canales_ok + canales_mal) || '; sin conexión: ' || canales_mal || '.' end),
    ('tareas', 'Servidor', 'Tareas programadas de la base de datos',
      'De ellas salen los avisos de plazo y las visitas preventivas: si fallan, nadie lo nota.', null::text,
      tareas_mal is null and tareas_sin is null and exists (select 1 from cron.job), true,
      coalesce('Fallan o están paradas: ' || tareas_mal || '.', 'Todavía sin ejecutar: ' || tareas_sin || '.', 'Todas han ejecutado y la última vez sin fallos.')),
    ('correo', 'Servidor', 'El correo saliente envía',
      'Las invitaciones, la recuperación de la contraseña y los avisos salen por correo.', null,
      correo is not null and atascados = 0, true,
      case when atascados > 0 then 'Avisos que no consiguen salir: ' || atascados || '.'
        when correo is null then 'Sin prueba anotada. En el servidor: sudo ./correo.sh --probar.'
        else 'Prueba enviada el ' || to_char(correo at time zone 'Europe/Madrid', 'DD/MM/YYYY') || '.' end),
    ('copia', 'Servidor', 'Copia de seguridad reciente',
      'Es lo que permite recuperar un borrado o un error de datos.', null,
      coalesce(copia > now() - interval '36 hours', false), true,
      coalesce('Última copia: ' || to_char(copia at time zone 'Europe/Madrid', 'DD/MM/YYYY HH24:MI') || '.', 'No consta ninguna copia.')),
    ('restauracion', 'Servidor', 'Restauración de la copia comprobada',
      'Una copia que no se ha restaurado no está comprobada.', null,
      coalesce(restauracion > now() - interval '8 days', false), true,
      coalesce('Última restauración verificada: ' || to_char(restauracion at time zone 'Europe/Madrid', 'DD/MM/YYYY HH24:MI') || '.', 'No consta ninguna.')),
    ('copia_externa', 'A comprobar a mano', 'Copia fuera del servidor y clave a salvo',
      'La copia del propio servidor se pierde con él, y sin la clave no se puede leer.', null,
      null::boolean, true, 'Ver «Copias» en docs/OPERACION.md.'),
    ('correo_entrega', 'A comprobar a mano', 'Los correos llegan a su destinatario',
      'Que el servidor acepte un envío no asegura que no acabe en correo no deseado.', null,
      null, true, 'Envía una invitación de prueba y revisa SPF, DKIM y DMARC del dominio.'),
    ('vigilancia', 'A comprobar a mano', 'Los avisos de fallo llegan a alguien',
      'Si una copia o una tarea falla, tiene que enterarse una persona.', null,
      null, true, 'Confirma quién recibe los avisos del servidor.'),
    ('aceptacion', 'A comprobar a mano', 'Aceptación y formación por perfiles',
      'Cada perfil tiene que haber hecho su recorrido antes de trabajar con datos reales.', '/help?v=formacion',
      null, true, 'La formación se sigue en Ayuda; el progreso queda en el equipo de cada persona, no aquí.'),
    ('datos_prueba', 'A comprobar a mano', 'Retirados los datos de prueba',
      'Los datos inventados no deben mezclarse con los reales.', null,
      null, true, 'Revisa incidencias, órdenes, clientes y almacén antes de empezar.'),
    ('conformidad', 'A comprobar a mano', 'Conformidad sobre datos personales y canales',
      'Ubicaciones, fotografías y mensajes son datos personales.', null,
      null, true, 'La confirma la propiedad; la aplicación no puede saberlo.')
  ) v(clave, grupo, titulo, porque, ruta, cumple, obligatorio, detalle);
end $$;
revoke all on function public.puesta_en_marcha(uuid) from public, anon;
grant execute on function public.puesta_en_marcha(uuid) to authenticated;
