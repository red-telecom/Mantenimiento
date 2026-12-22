# Reutilización del código de origen (MR-006)

**Fecha:** 2026-12-22. Qué se ha aprovechado del código de origen, qué se ha adaptado y qué es propio. La prueba dinámica es el trabajo `recorrido` de cada CI, que abre las pantallas con sesión iniciada, y las pruebas de `supabase/tests/`.

**Decisión:** *Reutilizado*, con traducción y permisos; *Adaptado*, con cambios de funcionamiento; *Nuevo*, porque no había equivalente o el que había no servía; *Retirado*, ajeno al mantenimiento de redes.

| Área | Decisión | Código | Motivo |
|---|---|---|---|
| Acceso, invitaciones y perfil | Reutilizado | `auth`, `invitations`, `profile` | Registro público cerrado; cuentas solo por invitación |
| Empresa inicial | Adaptado | `onboarding` | Sin planes ni preguntas comerciales |
| Inicio y navegación | Adaptado | `home`, `common` | Menú por rol y sin módulos ajenos |
| Roles y permisos | Adaptado | `settings`, `permisos.sql` | Existían las plantillas de rol; se aplican ahora en la base de datos |
| Proyectos | Adaptado | `projects` | Agrupan trabajos; sin presupuesto ni facturación |
| Tareas y calendario | Reutilizado | `tasks`, `schedule` | Encajan sin cambios de modelo |
| Archivos, notas y mensajes | Adaptado | `files`, `messages` | Almacenes privados y enlaces que caducan |
| Avisos | Adaptado | `notifications` | Mismo canal, con tipos propios de SLA, órdenes e IA |
| Personas y contratas | Adaptado | `team`, `vendors` | Las contratas se apoyan en cuadrillas y órdenes |
| Clientes | Reutilizado | `customers` | Sirve para operadores; sin parte comercial |
| Artículos y equipos | Reutilizado | `catalog`, `assets` | Equipos propios, distintos de los activos de red |
| Almacén | Adaptado | `inventory` | Se conserva el registro de movimientos; entradas, traslados, entregas y recuentos son nuevos |
| Formularios y plantillas | Reutilizado | `field_forms`, `forms`, `templates` | Partes e inspecciones generales |
| Informes | Adaptado | `reporting` | Solo indicadores de trabajo |
| Asistente de IA | Retirado | — | Era una charla sin fuentes ni permisos. Lo sustituye la biblioteca de ingeniería |
| Órdenes de trabajo | Adaptado | `work_orders` | Se conserva la tabla; ficha, estados, asignación y respuesta son nuevos |
| Fichas técnicas | Nuevo | `work_orders`, `settings` | Los formularios heredados no tienen límites, obligatoriedad ni devolución |
| Zonas, infraestructura y SLA | Nuevo | `settings` | Sin equivalente |
| Incidencias y tickets | Nuevo | `incidencias` | Sin equivalente |
| Red y mapa | Nuevo | `red` | Los equipos heredados no modelan tramos ni conexiones |
| Preventivo | Nuevo | `preventivo` | Sin planes ni periodicidad en el origen |
| Planificación | Nuevo | `planificacion` | El calendario heredado no conoce cuadrillas ni capacidad |
| Trabajo sin cobertura | Nuevo | `campo` | El origen exige conexión |
| Centro de operaciones | Nuevo | `operaciones` | Sin equivalente |
| Partidas y equivalencias | Nuevo | `partidas` | El origen solo tiene un catálogo |
| Ingeniería e IA | Nuevo | `conocimiento`, `settings`, `functions/ia` | Sin equivalente gobernado |
| Finanzas, vehículos, fichajes, oportunidades, documentos comerciales | Retirado | — | Ajenos al producto. Las tablas se conservan sin acceso desde la aplicación |

**Divergencias conocidas:** los identificadores técnicos internos conservan el nombre de origen para no romper compatibilidad. El encaje con los ficheros reales de Fibraport se comprobará con MR-003 y MR-004.
