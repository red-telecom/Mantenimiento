# ROADMAP — Mantenimiento Red / Fibraport

**Versión:** 005 documental · **Actualizado:** 2026-12-22 · **Estado:** FASE 0, arranque autorizado en el servidor definitivo; acceso MCP pendiente.  
[BLUEPRINT](BLUEPRINT.md) · [Backlog MR-001…MR-064](docs/BACKLOG.md) · [Base de conocimiento](docs/KNOWLEDGE_BASE_001.md) · [Diseño territorial y SLA](docs/PROJECT_MASTER.md) · [ADR-0001](docs/adr/0001-infrastructure.md)

## 1. Objetivo de producto y estrategia

Desarrollar la aplicación interna de Fibraport de mantenimiento preventivo y correctivo de **Backhaul y FTTH**. El MVP debe operar la entrada de tickets externos y la ejecución por contrata/cuadrilla, materiales, revisión de oficina, transformación de partidas y fichero final; asimismo debe soportar zonas, infraestructuras configurables y múltiples SLA desde el panel, no como valores fijos. El núcleo de ejecución y flujo de datos debe funcionar antes de añadir módulos accesorios. Instalaciones/averías de abonados quedan expresamente fuera del MVP; no integrar Dealer/Vicestream ni otras empresas.

**Identidad confirmada:** nombre comercial y visible **MantenimientoRed**, sin espacio. Toda superficie de usuario habilitada debe estar en castellano de España y utilizar la identidad propia, sin marca comercial heredada, preservando licencia, copyright, atribuciones y avisos legales exigidos. MR-014 y MR-051 son P0 de la Fase 1 y criterios transversales para cada entrega posterior.

**Reutilizar primero, adaptar donde encaje, desarrollar solo el diferencial.** Esta planificación complementa y amplía el roadmap inicial de 16/12/2026, adelantando la configuración territorial/SLA y el flujo completo de transformación del parte. No implica crear una plataforma desde cero ni certificar el software existente.

- Validar los modelos, pantallas, APIs y migraciones de FieldFleet mediante casos reales anonimizados/sintéticos. Conservar código y funcionalidades útiles bajo el alcance/rol; ocultar módulos genéricos innecesarios, sin borrado masivo.
- Git es la fuente de verdad: cada pendiente tiene un ID estable MR, objetivo, dependencias, prioridad, tarea de desarrollo, aceptación/pruebas, riesgo/rollback y estado en el [backlog](docs/BACKLOG.md).
- Ejecución: PLANIFICAR → IMPLEMENTAR → PROBAR → INTEGRAR → DESPLEGAR solo con autorización y prechecks → VERIFICAR → DOCUMENTAR.
- Fases y dependencias son propuestas de planificación aprobables; no se comprometen fechas ni esfuerzo sin conocer VPS, equipo ejecutor, fixtures, requisitos reales y resultados de G1. Las fases pueden solaparse en trabajo seguro independiente, pero no se salta un gate. La autorización de un documento no autoriza cambios productivos.
- Las prioridades P0 son condiciones críticas de seguridad/entrega y del gate correspondiente; no son 39 emergencias simultáneas. Ordenar por ruta crítica, no por ID sin considerar dependencias.

**Agente técnico (requisito 2026-12-16):** ingenieros podrán alimentar la base mediante documentos y preguntas frecuentes; se propone editor avanzado de instrucciones funcionales del agente con permisos, versionado, pruebas y revisión. Compromiso F4 antes de la apertura real (G4), no bloquea la vertical G3. La ejecución queda condicionada a seguridad y aprobación de proveedores/costes. [ADR-0003](docs/adr/0003-agent-knowledge.md).

**Decisión vigente DEC-014 (22/12/2026):** Carlos confirma VPS activado, vacío, uso y operación internos de Fibraport. Se autoriza la instalación inicial directamente en el VPS definitivo en estado preoperativo, sin otro entorno de laboratorio/staging/preproducción ni piloto separado. CI y pruebas sintéticas en la instalación definitiva, acceso restringido y verificación de restauración siguen siendo obligatorios. No habilitar usuarios ni datos reales hasta la aceptación final «listo para producir». Claude Code preparará el acceso SSH/MCP dedicado; todavía no está verificado. No se autoriza por inferencia acceder a otros servidores, adquirir servicios, transferir datos ni modificar infraestructura ajena.

## 2. Mapa de reutilización de FieldFleet

Candidatos identificados en el árbol y auditoría estática; MR-006 les dará evidencia de ejecución y decisión final. No se presupone que una pantalla o fichero sea suficiente para el requisito.

| Área heredada | Reutilizar / adaptar | Desarrollo diferencial |
|---|---|---|
| Auth, workspaces, roles y auditoría | Conservar modelo y servicios compatibles; validar RLS/RPC/funciones, acceso por trabajo y ámbito, archivos y revocación | Matriz de permisos Fibraport/contrata/oficina, alcance territorial y controles de backend |
| WorkOrder, Task, Project y vendor | Reutilizar órdenes, tareas, histórico, asignación, contratas y contactos | Ticket externo con ID, incidencia separada de OT, multi-OT, estado/validación propios, discrepancia aviso/ejecución |
| Assets y MaintenanceLog | Reutilizar catálogo/activos/historial, ubicaciones, fechas próximas y tareas recurrentes | N:M zona-infraestructura, tipos editables Backhaul/FTTH, activos/tramos/topología, preventivo con anomalía derivada |
| Calendario/Gantt, GPS y field dashboard | Reutilizar agenda, capacidad y ubicación, vistas de técnico, equipos y utilidades | Guardia, zona operativa, cuadrillas, despacho y planning; movilidad/offline persistente e idempotente |
| Inventario y stock movement | Reutilizar materiales, RPC transaccionales y proveedores | Entrega previa a contrata, origen/material propio, conciliación por trabajo y ajustes/rectificaciones trazables |
| FieldForm, Storage, firmas y documentos | Reutilizar formularios/checklists, capture y render donde encaje | Importación de parte conforme a esquema, originales privados, evidencias/medidas y exportación exacta del fichero final |
| Catálogo, presupuesto y reporting | Reutilizar catálogos, unidades, elementos, componentes y vistas | Dos catálogos versionados, motor de mapeo 1:1/1:N/N:1/condicional, revisión/conciliación y resultado reconocido |
| Notificaciones, push y automatización | Reutilizar canal y componentes tras validar seguridad, configuración y funcionamiento | Motor SLA servidor, snapshots de políticas, calendario/pausas, escalados, retry/idempotencia y métricas |
| CRM, portales y construcción | Ocultar por configuración si no aportan al uso inicial; acceso externo limitado por decisión específica | No CRM de abonados, no facturación genérica; no integrar otros sistemas por defecto |
| Agente técnico de IA | Reutilizar chat y persona heredados; consulta fundada en documentos/FAQ y prompt configurable en F4 tras permisos y G3 | Servicio servidor, gobierno, fuentes, versiones y pruebas; no ejecutar cambios ni inferir SLA/partidas; IA/MCP avanzada fuera de alcance |

Paths de referencia: `lib/models/work_order.dart`, `lib/models/task.dart`, `lib/models/asset.dart`, `lib/models/maintenance_log.dart`, `lib/models/vendor.dart`, `lib/services/supabase/work_order_service.dart`, `lib/services/supabase/inventory/inventory_stock_movement_service.dart`, `lib/services/supabase/field_form_service.dart`, `lib/services/supabase/catalog_service.dart`, `lib/screens/home/field_technician_catalog.dart`. Revalidar en la rama del trabajo antes de modificar.

## 3. Fases de desarrollo y gates

| Fase | Entregable | Tareas y prioridad | Estado al registro |
|---|---|---|---|
| 0 — Fundamentos y levantamiento | Viabilidad de uso/infraestructura, fuentes de proceso, gobernanza y matriz de reutilización | MR-001–006 (6) | En curso; VPS activo según propietario, acceso y muestras pendientes |
| 1 — Base ejecutable y segura | FieldFleet reproducible e instalado directamente en el VPS definitivo preoperativo, permisos/archivos/CI/backup, castellano integral y nueva identidad | MR-007–014 + MR-051 (9) | En curso; estado en el backlog |
| 2 — Configuración territorial, red mínima y SLA | Panel editable para zonas, infraestructura, activos/tramos, asignaciones y políticas, cálculo SLA en servidor | MR-015–022 (8) | Desarrollo cerrado; falta validar con datos reales |
| 3 — Vertical de negocio | Ticket→incidencia→OT→contrata/ejecución→parte→materiales→mapeo→revisión→fichero final; SLA asociado | MR-023–037 (15) | En curso; bloqueada por las muestras de MR-003 |
| 4 — Industrialización | GIS/topología, preventivos, cuadrillas, offline, automatización, stock, informes, agente técnico gobernado, comunicaciones multicanal, asistente de uso y QA | MR-038–046 + MR-052–064 (22) | En curso; estado en el backlog |
| 5 — Aceptación y apertura real | UAT sintética en instalación definitiva, formación, runbooks, apertura autorizada y soporte | MR-047–050 (4) | Bloqueada hasta gates y aprobación |
| Futuro | Instalación y averías de abonados separadas, IA/MCP avanzada y conectores solo si se aprueban | No comprometido | Fuera del MVP |

### Fase 0 — Fundamentos y levantamiento

- [x] **MR-001 (P0)** Perímetro de uso y operador confirmados (DEC-014; obligaciones ELv2 vigentes).
- [x] **MR-002 (P0)** Confirmar VPS, accesos, DNS y entorno autorizado.
- [ ] **MR-003 (P0)** Levantamiento de tickets, partes, salida y catálogos.
- [ ] **MR-004 (P0)** Levantamiento de red, zonas y SLA.
- [x] **MR-005 (P0)** Gobierno Git, backlog y estrategia de cambios.
- [x] **MR-006 (P1)** Inventario de reutilización y prueba de encaje funcional.

**G0 — alcance, responsables, criterios de validación y entorno identificados; muestras autorizadas disponibles o las tareas dependientes bloqueadas. Sin datos reales ni producción.**

### Fase 1 — Base FieldFleet ejecutable y segura

- [x] **MR-007 (P0)** Fijar stack reproducible y construir FieldFleet.
- [x] **MR-008 (P0)** Migraciones versionadas y baseline de base de datos.
- [x] **MR-009 (P0)** Identidad, usuarios, roles y permisos backend.
- [x] **MR-010 (P0)** Privacidad de evidencias y autorización de archivos.
- [ ] **MR-011 (P0)** Red, secretos, configuración y observabilidad del VPS definitivo.
- [ ] **MR-012 (P0)** Backup, restauración y procedimiento de actualización.
- [x] **MR-013 (P0)** CI, checks y QA automatizados.
- [x] **MR-014 (P0)** Castellanización integral (es-ES) y navegación por rol.
- [ ] **MR-051 (P0)** Identidad visual y de producto MantenimientoRed; preservar avisos legales exigidos.

**G1 — instalación reproducible en el VPS definitivo aún preoperativo; migraciones y build comprobados; CI, autorización, archivos y restauración probados con datos sintéticos sin habilitar usuarios reales. Gate antes de datos reales. Castellanización de superficies habilitadas e identidad MantenimientoRed verificadas, con avisos legales preservados (MR-014/MR-051).**

### Fase 2 — Configuración territorial, red mínima y SLA

- [x] **MR-015 (P0)** Catálogo de zonas administrativas y zonas operativas.
- [x] **MR-016 (P0)** Catálogo de infraestructura y tipos de activos.
- [x] **MR-017 (P0)** Asignaciones N:M zona–infraestructura.
- [x] **MR-018 (P0)** Inventario mínimo de activos y tramos FTTH/Backhaul.
- [x] **MR-019 (P0)** Catálogo versionado de SLA, calendarios y objetivos.
- [x] **MR-020 (P0)** Asignación de SLA por zona, infraestructura y criterio.
- [x] **MR-021 (P0)** Motor SLA servidor y trazabilidad de objetivos.
- [x] **MR-022 (P1)** Panel de configuración y aceptación territorial.

**G2 — alta de zonas e infraestructuras, inventario mínimo y selección/versionado de SLA probados con Backhaul/FTTH, excepciones, ausencia de regla, calendario y permisos.**

### Fase 3 — Vertical de negocio: de ticket a fichero final

- [ ] **MR-023 (P0)** Dominio externo: ticket, original y deduplicación.
- [ ] **MR-024 (P0)** Bandeja de entrada email y registro manual asistido.
- [x] **MR-025 (P0)** Incidencia de infraestructura, afectación y SLA.
- [x] **MR-026 (P0)** Órdenes de trabajo y transición operativa.
- [x] **MR-027 (P0)** Contratas, cuadrillas, asignación y circuito de entrega.
- [x] **MR-028 (P0)** Material: entrega previa y saldo por origen.
- [ ] **MR-029 (P0)** Recepción del parte de ejecución de contrata.
- [x] **MR-030 (P1)** Captura técnica, evidencias y mediciones.
- [ ] **MR-031 (P0)** Consumos, devoluciones y conciliación por trabajo.
- [ ] **MR-032 (P0)** Catálogos de partidas origen y destino independientes.
- [ ] **MR-033 (P0)** Motor de mapeo de partidas y desgloses versionado.
- [ ] **MR-034 (P0)** Revisión de oficina, correcciones y aprobación.
- [ ] **MR-035 (P0)** Exportación conforme a esquema final y control de envíos.
- [ ] **MR-036 (P1)** Conciliación de partidas y resultado reconocido.
- [ ] **MR-037 (P0)** E2E y aceptación de la vertical MVP.

**G3 — flujo representativo de punta a punta con ticket original, incidencia multi-OT, subcontrata, parte, materiales, mapeo de partidas, SLA, aprobación y fichero final validado; comparado con muestras aprobadas.**

### Fase 4 — Industrialización y operativa de campo

- [x] **MR-038 (P1)** Inventario de red ampliado, GIS y topología.
- [x] **MR-039 (P1)** Preventivo: planes, listas e inspecciones.
- [x] **MR-040 (P1)** Planificación avanzada y capacidad de cuadrillas.
- [ ] **MR-041 (P1)** Movilidad offline fiable y recuperación.
- [x] **MR-042 (P1)** Alertas SLA, escalado y automatización robusta.
- [x] **MR-043 (P1)** Almacén ampliado y control de equipos.
- [ ] **MR-044 (P1)** Panel de operaciones e informes SLA y preventivos.
- [ ] **MR-045 (P1)** Informe de materiales, partidas, calidad y auditoría.
- [ ] **MR-052 (P0)** Arquitectura, permisos y gobierno del agente técnico.
- [x] **MR-053 (P1)** Biblioteca técnica documental gestionada por ingeniería.
- [x] **MR-054 (P1)** Preguntas frecuentes y conocimiento aportado por ingenieros.
- [ ] **MR-055 (P1)** Consulta técnica fundamentada en documentos y FAQ (RAG).
- [ ] **MR-056 (P1)** Editor avanzado de prompt y laboratorio de ingeniería.
- [ ] **MR-057 (P0)** Validación y puesta en servicio controlada del agente técnico.
- [ ] **MR-058 (P1)** Proveedores de IA y custodia de claves.
- [x] **MR-059 (P1)** Orquestación y límites por función.
- [x] **MR-060 (P1)** Consumo, tarifa e informe facturable.
- [x] **MR-061 (P1)** IA en los flujos de MantenimientoRed.
- [ ] **MR-062 (P1)** Agente de campo por Telegram.
- [ ] **MR-063 (P1)** WhatsApp mediante WAHA dedicado, Telegram y bandeja única con agente común ([issue 104](https://github.com/red-telecom/Mantenimiento/issues/104)).
- [ ] **MR-064 (P1)** Asistente flotante de plataforma, manual interactivo, FAQ y novedades versionadas ([issue 106](https://github.com/red-telecom/Mantenimiento/issues/106)).
- [ ] **MR-046 (P1)** Rendimiento, accesibilidad y regresiones de campo.

**G4 — preventivo, GIS, movilidad, almacén, alertas, reporting y rendimiento validados según necesidad de la apertura real; reconciliación y prueba offline cuando corresponda. Regresión de castellano e identidad comercial conforme a MR-014/MR-051. Agente técnico validado antes de la apertura real: fuentes vigentes y citas, aislamiento, edición/publicación del prompt y rollback, pruebas de calidad y controles de seguridad (MR-052–057). Sin proveedor autorizado o controles aprobados, mantener el agente deshabilitado y el gate de su entrega pendiente.**

### Fase 5 — Aceptación preoperativa, apertura real y operación

- [ ] **MR-047 (P0)** Aceptación preoperativa y formación por perfiles.
- [ ] **MR-048 (P0)** Preparación final, runbooks y plan de recuperación.
- [ ] **MR-049 (P0)** Salida a producción autorizada.
- [ ] **MR-050 (P1)** Seguimiento, soporte y roadmap posterior a apertura.

**G5 — aceptación preoperativa, cero P0 abiertos, respaldo/restauración y rollback comprobados, ventana aprobada y verificación operativa; no confundir esta planificación con autorización de despliegue.**

### Ruta crítica y trabajo paralelo

- **Trabajo inmediato mientras se habilita acceso:** MR-003/MR-004 (recopilación y fixtures, datos reales siempre privados), MR-001 (titularidad/licencia), MR-005 (gobierno y backlog). MR-006 comienza como análisis estático al disponer de información y se valida dinámicamente en G1.
- **Carril técnico:** MR-002 → MR-007 → MR-008 → MR-009/010/011/012/013 → G1. Instalar directamente en el VPS definitivo vacío y restringido. CI y prueba sintética sin otro servidor; no habilitar datos reales antes de G5.
- **Carril de producto:** MR-003/004 + base segura → MR-015/016 → MR-017/018 → MR-019/020/021/022 → G2; los modelos de parte y catálogos se pueden diseñar con fixtures en paralelo sin fijar datos no confirmados.
- **Carril de transacción operativa:** MR-023/024 + MR-025/026/027 + MR-028–035 → MR-036/037 → G3. Diseñar entrega previa independiente de existencia de ticket, y mapeo independiente de UI y exportación. Fuentes/formatos/partidas no aprobados bloquean aceptación aunque el código esté escrito.
- **Carril de campo/operaciones:** MR-038/039/040/041/042/043/044/045 → MR-046 → G4. Las capacidades necesarias para la apertura real (incluida offline si el trabajo lo exige) no se posponen después de G4.
- **Carril de conocimiento del agente:** MR-052 → MR-053/054 → MR-055 → MR-056 → MR-057 → MR-046/G4. Diseño estático previo posible; implementación tras controles de acceso, SLA y G3. [ADR-0003](docs/adr/0003-agent-knowledge.md). Sin agentes transaccionales ni proveedores/costes autorizados por inferencia.
- **Salida:** MR-047/048/049/050. MR-049 exige autorización explícita de ventana concreta, prechecks y rollback probado. G5 no se marca por merge ni por el mero despliegue; requiere verificar.
- No ejecutar cambios de esquema contrapuestos ni duplicar servicios entre carriles. Las dependencias por tarea priman; compartir migraciones, fixtures sintéticos y definiciones de dominio.

## 4. Aceptación integral del MVP (G3)

Con fixtures sintéticos contrastados con proceso real, dos zonas con Backhaul/FTTH y políticas SLA distintas:

1. Recibir email/ticket con ID externo, conservar original protegido y detectar reenvío duplicado; clasificar incidencia, zona, infraestructura, activo/tramo y severidad.
2. Resolver política SLA versionada con objetivos/fechas y exponer ausencia o conflicto de regla de forma explícita; comprobar excepciones geográficas, fallback configurado, calendario, pausas, cambio de versión y multi-OT.
3. Asignar a contrata/cuadrilla autorizada, ejecutar una o varias OT y conservar realidad de campo diferenciada del aviso; permitir parte/mediciones/evidencias conforme a plantilla.
4. Registrar entrega de material previa (también sin ticket), origen propio/contrata, consumo, devoluciones y conciliación con historial; repetir parte sin duplicar movimientos.
5. Importar fichero de ejecución, validar filas/esquema/ID, conservar versiones y rectificaciones; gestionar casos incompletos sin pérdida.
6. Aplicar catálogos y reglas aprobadas 1:1, 1:N, N:1/condicional; evidenciar versión, unidades, origen/destino y excepciones.
7. Oficina compara, corrige con motivo, aprueba y genera fichero final que coincide con el fixture esperado; registrar entrega/versiones sin envío real no autorizado. Incidencia/OT, inventario, SLA y datos de origen permanecen coherentes.
8. Probar roles/ámbito/contrata, evidencias privadas y acceso servidor, tests SQL/Flutter/Edge/E2E, smoke y documentación. Un caso parcial no cierra el gate.

## 5. Gobierno, evidencia y riesgos

- P0 técnicos de auditoría se tratan en G1 y con seguimiento privado; no describir vulnerabilidades no resueltas en backlog público.
- Las muestras y reglas detalladas de negocio (real ticket, red, tarifas, catálogos, esquema real, material, SLA contractuales) son bloqueantes de aceptación y se tratan privadamente; Git solo contiene ejemplos sintéticos.
- Control de estado por ID MR: pendiente → confirmado/planificado → implementado → probado → integrado → desplegado/verificado (si procede y autorizado); bloqueado con motivo. Cada tarea guarda evidencia y referencia a issue/PR futura. Estimación y responsable nominal se acordarán cuando se conozca capacidad y dependencias.
- Cambios sensibles, licencia, acceso a contratas externas, costes/proveedores, secretos y producción necesitan aprobación autónoma específica. Gates no equivalen a permiso de despliegue.
- No hay build, tests funcionales, instalación o release nuevos acreditados por este documento. Conservar el estado en [BLUEPRINT](BLUEPRINT.md), [changelog](CHANGELOG.md) y [base](docs/KNOWLEDGE_BASE_001.md).

**NEXT:** MR-001–005 y MR-006 como análisis inicial condicionado a muestras; MR-002 acceso Claude/MCP al VPS activado; preparar material de G1 en paralelo sin compartir datos reales.
