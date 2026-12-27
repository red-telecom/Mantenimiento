# CHANGELOG — Mantenimiento Red / Fibraport

Los cambios se registran por fecha, estado real y evidencia. La numeración inicial es documental, no una release de software ni una certificación de producción.

## 2026-12-16 — Inicio y gobierno del proyecto (documental)

- Fork de FieldFleet como base candidata y auditoría técnica/funcional estática inicial sobre `c2573d2756227a8a1c9f7e518a2ca8e6bd8037b0`.
- El propietario confirma uso interno de Fibraport, mantenimiento de infraestructura y autonomía frente a otras empresas/plataformas; módulos de abonados son una posibilidad posterior con reglas propias.
- Levantamiento inicial del circuito de entrega de material, ticket por correo con ID, asignación a contrata, fichero de ejecución, revisión de oficina y mapeo a fichero de salida.
- Dominio `mantenimientored.es` adquirido; VPS pendiente de activación. ADR-0001 registrado en commit [a5beb1b](https://github.com/red-telecom/Mantenimiento/commit/a5beb1b8834d4326096a8e4e3382ecb4db8735a3).
- Se establece BLUEPRINT, base de conocimiento canónica, instrucciones de actualización, roadmap y arranque de agentes.

**Verificación:** documental. No se ha ejecutado un build, CI, despliegue ni prueba funcional nueva por estas actualizaciones. No hay entorno de producción acreditado.

**NEXT:** activación del VPS, control de seguridad y recepción de muestras anonimizadas del proceso operativo.

## 2026-12-16 — Plan integral y registro de pendientes (documental)

- Se reconcilian BLUEPRINT, KB-001 y la especificación territorial/SLA con los requisitos de Backhaul/FTTH, zonas e infraestructura N:M, SLA parametrizables y el circuito ticket–contrata–parte–material–mapeo–exportación.
- [ADR-0002](docs/adr/0002-territorial-sla.md): requisito confirmado de configuración; diseño de versionado, asignación y precedencia propuesto a validar.
- [Roadmap v002](roadmap.md) define seis fases y seis gates con estrategia de reutilización, ruta crítica y aceptación E2E.
- [BACKLOG](docs/BACKLOG.md) registra MR-001 a MR-050 (35 P0 y 15 P1), dependencias, criterios de aceptación/pruebas y seguimiento. GitHub Issues está deshabilitado; registro versionado provisional, no 50 issues GitHub.
- PROJECT_MASTER se identifica como especificación complementaria a BLUEPRINT, evitando dos documentos maestros contradictorios.

**Verificación:** documental, sin implementación ni despliegue. No se afirma CI ni pruebas funcionales verdes. Hallazgos sensibles y muestras reales quedan fuera del fork público.

**NEXT:** MR-001 a MR-005 según disponibilidad y condiciones de acceso, MR-006 análisis inicial y posterior validación; laboratorio y G1 tras activación del VPS y autorización.

## 2026-12-16 — Identidad MantenimientoRed y castellano integral (documental)

- DEC-012: nombre comercial y visible definitivo **MantenimientoRed** (sin espacio); usuario confirma castellano integral y desvinculación de la identidad comercial heredada en superficies habilitadas.
- MR-014 reforzada y elevada a P0 para localización íntegra es-ES y navegación. MR-051 incorporada como P0 de rebranding integral. Se mantiene la excepción de licencia, copyright, atribución, avisos exigidos y aviso de modificación; no cambiar identificadores técnicos sin análisis de compatibilidad.
- Backlog v002: 51 tareas (37 P0, 14 P1), F1 con 9 tareas; identidad/castellano como gate de calidad transversal. No se ha implementado traducción ni cambio de marca por este registro.

## 2026-12-16 — Agente de ingeniería y conocimiento gestionado por el equipo (documental)

- DEC-013: documentos y preguntas frecuentes alimentados por ingenieros; evaluación positiva condicionada del editor de instrucciones técnicas del prompt (no de seguridad), con roles, pruebas, versionado, publicación y rollback.
- Inventario estático del chat, persona y contexto heredados; reutilización propuesta, sin acreditar RAG/FAQ/editor íntegros o funcionamiento en infraestructura propia.
- [ADR-0003](docs/adr/0003-agent-knowledge.md) y MR-052–057 incorporados a F4/G4, antes de piloto; backlog v003: 57 tareas (39 P0 y 18 P1). Agente de consulta, no automatización transaccional/MCP avanzado. Ninguna implementación, proveedor, coste o transferencia de datos autorizados por este registro.

## 2026-12-22 — Arranque autorizado en VPS definitivo (documental)

- DEC-014: propietario confirma VPS activado/vacío y Fibraport como operador y usuario interno; instalación directa en el servidor definitivo en estado preoperativo. Sin staging, laboratorio, preproducción o piloto como entorno separado. Mantener CI, seguridad, pruebas sintéticas, backup/restauración y control de apertura a usuarios reales.
- MR-001 perímetro de uso confirmado; MR-002 bloqueada por acceso SSH/MCP que preparará Claude Code. MR-005 verificación parcial de estado de Git; Issues deshabilitado, main no protegida y sin rulesets en la consulta del 22/12. No se alteraron ajustes del repo.
- Actualizadas tareas y gates afectados sin cambiar IDs ni prioridades. 57 tareas (39 P0/18 P1); una aceptación documental confirmada, ninguna funcionalidad nueva implementada, ningún VPS conectado, ni instalación, ni despliegue.

## 2026-12-22 — Plataforma instalada en el VPS definitivo (preoperativa)

- Supabase autohospedado 0.8.7 y Caddy instalados con `deployment/mantenimientored/`, que sustituye a los scripts heredados de `deployment/scripts/`: aquellos publicaban la base de datos y Studio, usaban imágenes antiguas y guardaban las copias sin cifrar.
- Acceso web limitado por red; el resto recibe 403. Registro público cerrado. Funciones de IA, MCP, pagos e importación web no instaladas.
- RLS añadida a `notification_types` y `workspace_member_capacity_exceptions`.
- Copia cifrada diaria y restauración semanal, probadas en CI y en el VPS.

**Verificación:** 11 comprobaciones correctas en el VPS, 297 migraciones, restauración igual al original. Sin usuarios ni datos reales. **Falta:** destino externo de copias, VPN propia, aplicación web y pruebas por rol.

## 2026-12-22 — Web MantenimientoRed publicada en modo restringido (preoperativa)

- Identidad MantenimientoRed, localización es-ES y acceso en castellano.
- Publicación por versiones con `publicar-web.sh` y vuelta atrás con `--volver`.
- Sin código de terceros en el navegador: pdf.js y zxing se sirven desde el propio dominio (`tool/web_vendor.sh`), se retira `google_sign_in`, que no se usaba, y una CSP bloquea scripts externos.

**Verificación:** acceso comprobado en la web publicada; credenciales falsas y registro rechazados. **Falta:** recorrer la aplicación con sesión iniciada, traducir el resto y ocultar módulos ajenos. Las fuentes de Google se siguen descargando desde sus servidores.

## 2026-12-22 — Copias y comprobaciones estrictas (revisión de Codex)

- La prueba de restauración ignoraba 39 errores de `pg_restore`: la copia no incluía los roles globales. Ahora los incluye, la restauración se detiene al primer error y se compara una huella del contenido, la estructura, los permisos y los secretos, tomada en la misma instantánea que el volcado.
- `comprobar.sh` falla cuando una consulta o un comando no se puede ejecutar; antes una consulta fallida contaba como resultado vacío y correcto.
- CI añade datos sintéticos, un fichero subido por Storage y casos que deben fallar: un texto cambiado sin variar el número de filas, un fichero distinto, un volcado incompleto, Docker averiado y base parada.
- Las copias anteriores a este cambio no superan la prueba: no contienen roles ni huella.

## 2026-12-22 — Matriz de roles y permisos (MR-009)

- Corregido un fallo crítico heredado: cualquier cuenta podía añadirse como administradora de un espacio de trabajo ajeno. Demostrado contra el esquema anterior y cubierto por prueba.
- También se cierran: cuatro vistas que se saltaban RLS entre espacios, el registro de pagos sin permiso, funciones privilegiadas abiertas a anónimos y ficheros internos visibles para externos.
- Nueve roles del sistema (administrador principal, administrador, coordinación, oficina, almacén, técnico, contrata, cliente y auditor) y veinte módulos. Almacén, órdenes, partes, equipos, subcontratas y el resto exigen permiso de su módulo; antes bastaba pertenecer al espacio.
- El técnico solo ve sus tareas y órdenes; cada persona modifica solo sus horas.
- Solo un administrador crea espacios de trabajo, salvo el primero de una instalación vacía.

**Verificación:** `supabase/tests/permisos.sql`, 219 casos por rol, la mayoría negativos, en cada CI. **Falta:** validar con Fibraport el reparto propuesto, permisos por zona (MR-015) y buckets públicos (MR-010).

## 2026-12-22 — Identidad propia y correo por SMTP (MR-051)

- Retirada la marca heredada de iconos, identificadores de aplicación, correos, plantillas, ayuda, datos de demostración y enlaces externos. Se eliminan el sitio comercial y los ejemplos de despliegue de origen.
- Control automático de marca en CI, sobre el código y sobre la web compilada. LICENSE intacta y aviso legal conservado.
- Correos de invitación, recuperación y avisos en castellano, con plantilla propia.
- Envío por SMTP configurable con `correo.sh`, sin proveedor contratado ni credenciales en el repositorio. La función de invitaciones ya no acepta peticiones de personas ajenas al espacio de trabajo.

**Verificación:** alta, invitación y recuperación recibidas en un buzón de pruebas durante la instalación limpia de CI. **Falta:** credenciales SMTP reales, validar el icono y revisar pantallas, PDF y exportaciones con sesión iniciada.

## 2026-12-22 — Castellano, alcance y revisión con sesión iniciada (MR-010, MR-014)

- Fuera del menú y sin ruta los módulos ajenos: finanzas, documentos comerciales, vehículos, fichajes, oportunidades e IA heredada.
- Nuevo trabajo de CI `recorrido`: instala la plataforma, entra con sesión y revisa cada pantalla en escritorio, móvil y con rol técnico.
- Defectos que encontró y están corregidos: la tabla de notas no existía, el calendario y el informe de avance hacían consultas rotas, faltaba el menú de órdenes, y técnico y almacén no veían el inventario.
- Accesibilidad: los campos tienen nombre para lectores de pantalla y se corrige el contraste del texto secundario.
- Archivos privados con enlaces que caducan.

## 2026-12-22 — Zonas, SLA e incidencias (MR-015 a MR-021, MR-023, MR-025, MR-026)

- Zonas administrativas y operativas, infraestructura por zona con vigencia y activos de red.
- SLA configurable: calendarios, políticas con versiones, reglas de asignación y comprobación previa. No se ha sembrado ningún plazo.
- Tickets del operador con original inalterable; incidencias con copia del SLA, pausas, objetivos e historial.
- Órdenes de trabajo con alta y ficha propias y número asignado por la base de datos.

**Verificación:** 404 casos de permisos, reglas de zonas, SLA e incidencias, y recorrido con sesión, en CI. **Falta:** cuenta administrativa del propietario, credenciales SMTP, destino de la copia externa, muestras reales de Fibraport y ratificar la precedencia del SLA. Las fuentes de Google se siguen descargando desde sus servidores.

## 2026-12-22 — Cuadrillas y asignación de órdenes (MR-027)

- Cuadrillas propias y de contrata, asignación con aceptación o rechazo motivado, avisos e histórico inmutable.
- Corregidas cuatro consultas heredadas del portal de contratas que fallaban siempre. El acceso externo sigue cerrado.
- El recorrido automático entra ahora como técnico con su plantilla de rol; antes no llegaba a ver sus órdenes.

**Verificación:** `supabase/tests/asignaciones.sql`, matriz de permisos e incidencias, ensayadas sobre la base real con reversión.

## 2026-12-22 — Material entregado a contratas y cuadrillas (MR-028)

- Entregas, devoluciones y saldo por contrata o cuadrilla, con o sin orden, y vinculación posterior auditada.
- El metro pasa a ser unidad de inventario; se retiran las unidades anglosajonas del formulario.

**Verificación:** `supabase/tests/material.sql` y matriz de permisos.

## 2026-12-22 — Adjuntos de ticket, responsables y despliegue

- Adjuntos originales de los tickets en un almacén privado que solo permite añadir y leer (MR-023).
- Responsable de cada infraestructura por zona (MR-017, cerrada).
- Un técnico ya no puede cancelar una orden: la rechaza con motivo.
- Desplegado `dbb1bc5` (incidencias y órdenes) con copia previa: matriz de 404 casos sin fallos, pruebas de zonas, SLA e incidencias correctas, restauración verificada con 225 huellas y comprobación del servidor sin fallos.

- Desplegado después `e44f4f2` (asignaciones, material, responsables y adjuntos), también con copia previa y cinco migraciones.

**Verificación en la instalación con `e44f4f2`:** 423 casos de permisos sin fallos; zonas, SLA, incidencias, asignaciones y material correctos; restauración con 234 huellas iguales en 23 s; comprobación del servidor sin fallos; acceso ajeno a la red autorizada, 403. El recorrido con sesión no encontró textos en inglés. Los diálogos de adjuntar y de elegir responsable no salen en sus capturas.

**NEXT:** ficheros de muestra Q-002 a Q-004 para el parte de contrata, las partidas y el fichero final.

## 2026-12-22 — Avisos de cobertura de SLA (MR-022)

- La pantalla de SLA avisa de las zonas con infraestructura que quedarían sin plazo: sin regla, con reglas en conflicto o con una política sin versión vigente.
- Desplegado `c1c90ca` con copia previa y una migración.

**Verificación en la instalación:** 431 casos de permisos sin fallos; zonas, SLA, incidencias, asignaciones y material correctos; restauración con 237 huellas iguales en 24 s; comprobación del servidor sin fallos. El recorrido abre el detalle del aviso en escritorio y móvil.

**NEXT:** ficheros de muestra Q-002 a Q-004 (MR-003) y datos de red y SLA (MR-004).

## 2026-12-22 — Operación avanzada, ingeniería y limpieza (MR-032, MR-033, MR-038 a MR-042, MR-044, MR-052 a MR-056)

- Avisos y escalado de SLA, mantenimiento preventivo, mapa e inventario de red, planificación de cuadrillas y centro de operaciones.
- «Mi trabajo» para técnicos, también sin cobertura, y paquete Android de comprobación en cada CI.
- Biblioteca de ingeniería, preguntas frecuentes, consulta con citas e instrucciones con versiones. Sin proveedor de IA y con el agente desactivado.
- Catálogos de partidas y equivalencias con versiones, sin códigos ni precios reales.
- Eliminado el código de los módulos ajenos. La comprobación de salud vigila las tareas programadas de la base.
- Desplegado `b9f4f61` con copia previa y ocho migraciones.

**Verificación en la instalación:** 587 casos de permisos sin fallos; las trece pruebas de reglas, correctas; restauración con 237 huellas iguales en 23 s; comprobación del servidor sin fallos.

## 2026-12-22 — Almacenes y registro de auditoría (MR-043, MR-014)

- Existencias por almacén y furgoneta, entradas, traslados, recuentos y números de serie. Hasta ahora no había forma de dar entrada a material desde la aplicación.
- La entrega heredada a proyecto creaba un cargo a cliente; la sustituye el material entregado en las órdenes del proyecto.
- El coste de un artículo escrito con coma decimal se guardaba como cero. Corregido.
- El registro de auditoría se lee en castellano.

**Verificación:** `supabase/tests/almacenes.sql`, material y permisos, ensayados sobre la base real con reversión. Desplegado `d2903e9` con copia previa: 587 casos de permisos sin fallos, reglas correctas, restauración con 260 huellas iguales en 25 s y comprobación del servidor sin fallos.

## 2026-12-22 — Retirada de los restos de finanzas (MR-014)

- Fuera presupuestos, facturación, márgenes y pujas de informes, calendario, proyectos, clientes, contratas, plantillas, automatizaciones y alquileres: unas 12.000 líneas menos. Los datos existentes no se tocan.
- Los proyectos de una contrata salen de sus órdenes de trabajo. Antes dependían de facturas y la lista estaba siempre vacía.
- Decimales con coma, plurales y nombres de estado corregidos.

**Defecto conocido:** en los PDF, la fuente incluida no dibuja «—», «€», «•» ni «−». Se corrige incorporando la fuente Inter al producto, a la espera del visto bueno del propietario. Con el mismo cambio se dejan de pedir fuentes a Google.

## 2026-12-22 — Fichas técnicas por orden (MR-030)

- La oficina define qué se mide y se fotografía, en general o por infraestructura. No hay ninguna ficha de serie.
- Cada orden guarda su copia. Las medidas fuera de límites se admiten señaladas; una ficha obligatoria sin entregar impide terminar la orden.
- Se rellena sin cobertura. La oficina puede devolverla con un motivo y todo queda en el historial.
- Al pasar de una orden, incidencia, proyecto, cliente o contrata a otra se veía la anterior. Corregido.

**Verificación:** `supabase/tests/fichas.sql` y un recorrido que rellena una ficha sin red y la encuentra después en la oficina. Desplegado `05d9557` con copia previa: 630 casos de permisos sin fallos, reglas correctas, restauración con 263 huellas iguales en 24 s y comprobación del servidor sin fallos.

## 2026-12-22 — Rendimiento con volumen y revisión de ventanas (MR-046, MR-014, MR-051)

- Los permisos de lectura se calculan una vez por consulta y no en cada fila. Con 15.000 órdenes, 10.000 activos y 5.000 incidencias inventadas, las órdenes terminadas pasan de 3,8 s a 19 ms y el centro de operaciones de 2,6 s a 77 ms. Los casos de permisos dan el mismo resultado.
- El recorrido con sesión abre también unas 70 ventanas, menús y formularios: sin errores ni textos en inglés.
- Las direcciones y la zona que se mira en los mapas heredados se enviaban a OpenStreetMap. Queda desactivado; se activa al compilar con `MAPAS_EXTERNOS`, si se autoriza. Sin ello no hay sugerencias de direcciones ni localización automática. El mapa de red no cambia.

**Verificación:** `supabase/tests/volumen.sql`, que falla sin la mejora y pasa con ella, y 630 casos de permisos sin fallos, sobre la base real con reversión. Desplegado `5d80d64` con copia previa: reglas correctas, restauración con 267 huellas iguales en 24 s y comprobación del servidor sin fallos.

**NEXT:** ficheros de muestra Q-002 a Q-005 para el parte de contrata, las partidas, el fichero final y la propiedad del material.

## 2026-12-22 — Inteligencia artificial, datos de activos y fuente propia (MR-016, MR-052 a MR-061)

- Administración de IA: OpenRouter, OpenCode Go, OpenAI, Anthropic, Gemini, DeepSeek y servicios compatibles; claves cifradas, modelos y límites por función, consumo, presupuesto, avisos, CSV e informe mensual. Coste y tarifa solo los ve quien presta el servicio.
- El agente de ingeniería redacta respuestas con citas comprobadas, diagnostica, analiza imágenes y responde sobre un documento. La IA propone también la clasificación de una incidencia y el borrador de su informe. Todo apagado y sin proveedor.
- OpenCode Go queda preparado y bloqueado: sus condiciones no permiten este uso.
- Cada tipo de infraestructura define los datos de sus activos. Historial de consultas, avisos de caducidad y lectura de PDF escaneados en la biblioteca.
- Fuente Inter incluida con su licencia; la aplicación no pide tipografías a Google. En los PDF ya se dibujan «—», «€», «•» y «−».
- El backlog separa desarrollo terminado y validación operativa por Fibraport.

**Verificación:** desplegado `e2308c64` con copia previa y 3 migraciones. 712 casos de permisos y 17 pruebas de reglas sin fallos; `comprobar.sh` sin fallos; restauración con 280 huellas iguales; la web no pide nada a terceros. Recorrido en escritorio, móvil y técnico con un proveedor simulado. Símbolos comprobados en PDF, web y Android. Revisión independiente: 12 hallazgos, 10 corregidos y 2 documentados en el ADR 0004. Ningún proveedor real probado: faltan las claves.

**NEXT:** clave y autorización de un proveedor de IA; ficheros de muestra Q-002 a Q-005.

## 2026-12-23 — Puesta en servicio: Issues, protección y agente por Telegram

- GitHub Issues activado, con una issue por tarea del backlog; `main` protegida con la CI obligatoria (MR-005).
- Agente de ingeniería por Telegram sobre la biblioteca y los permisos existentes, apagado hasta conectar un bot y autorizarlo (MR-062).
- Contraseñas: mínimo único de 8 caracteres en el alta, el registro, el cambio de contraseña y el servicio de acceso (antes convivían 12, 8 y 6), por decisión del propietario.
- Las pantallas abiertas por su enlace o al recargar esperan a que cargue el perfil; antes mostraban «No se ha encontrado ningún espacio de trabajo».
- El servicio de acceso limita los intentos por dirección de red; antes no frenaba a quien probara contraseñas.
- Acceso desde cualquier ubicación (DEC-017). OpenRouter comprobado en producción con datos ficticios (MR-058). Las respuestas de IA ya no llevan asteriscos.
- Ayuda sin la tarjeta «Acerca de»: los avisos de licencia van en el fichero que acompaña a la web.

## 2026-12-23 — Requisito de comunicaciones multicanal (documental)

- DEC-015 y MR-063: WAHA dedicado para WhatsApp, canal Telegram existente y bandeja única con el mismo agente de ingeniería. [Issue 104](https://github.com/red-telecom/Mantenimiento/issues/104), prioridad P1.
- Backlog v008: 63 tareas (39 P0, 24 P1). Pendiente de desarrollo; no se ha instalado WAHA ni autorizado la conexión de cuentas por este registro.

## 2026-12-23 — Requisito de asistente flotante y ayuda viva (documental)

- DEC-016 y MR-064: asistente de uso separado del agente de ingeniería, centro de ayuda contextual, manual interactivo consultable con buscador, recorridos guiados, FAQ y novedades ligados a la versión desplegada; actualización de contenido en la Definition of Done de cambios funcionales. [Issue 106](https://github.com/red-telecom/Mantenimiento/issues/106).
- Backlog v009: 64 tareas (39 P0, 25 P1). Pendiente de desarrollo; no se ha modificado la aplicación ni desplegado este módulo.

## 2026-12-23 — Comunicaciones multicanal (MR-062, MR-063)

- Bandeja única de WhatsApp y Telegram: conversaciones, historial, notas internas, plantillas, asignación y ficha con cuadrilla, contrata, zona, incidencias y órdenes. En el móvil, lista, conversación y ficha de una en una.
- El agente de ingeniería y las personas comparten conversación sin contestar a la vez. Quien no se ha identificado no recibe información.
- Ajustes › Canales de comunicación: conectar por código o por bot, comprobar, límites, funciones del agente y apagado por canal.
- WAHA propio en red interna, con su sesión en las copias y en la prueba de restauración.
- El consumo de IA se desglosa por canal.
- El servicio `mr-comunicaciones` sustituye a `mr-telegram`. Los canales vienen apagados.

## 2026-12-23 — Manual interactivo, «Guíame» y asistente de la ayuda (MR-064)

- Centro de ayuda con manual por módulos, búsqueda, inicio rápido por perfil, novedades y versión. Funciona sin IA y solo muestra lo que cada rol puede usar.
- «Guíame» señala paso a paso los controles reales de la pantalla. No rellena ni guarda nada.
- Botón de ayuda en todas las pantallas, que se puede minimizar u ocultar.
- Asistente de uso con IA, separado del agente de ingeniería, con sus límites y su consumo. Viene apagado.
- La CI exige actualizar el manual cuando cambian las pantallas.
- Corregidos textos que seguían en inglés y ejemplos de teléfono y fecha con formato de Estados Unidos.

## 2026-12-23 — Panel de mando con gráficas (MR-044)

- Centro de operaciones: contadores con tendencia y comparación con el periodo anterior, medidor de plazos cumplidos y evolución de entradas y restablecidas por días, semanas o meses.
- Plazos, órdenes, cuadrillas, zonas, cumplimiento por objetivo y averías repetidas en barras; las de plazos filtran la lista.
- La función `centro_tendencia` cuenta solo lo que cada persona puede ver.

## 2026-12-25 — Circuito operativo, materiales, correo y calidad (desplegado)

- Avisos desde el correo: cargar o pegar, revisar los campos propuestos y registrar sin duplicados, con cuarentena. Alta de ticket desde una conversación (MR-024, PR 115 y 117).
- Parte de ejecución con versiones y revisión de oficina: devolver, corregir, aprobar y reabrir con historial (MR-029, MR-034, PR 115).
- Material gastado por orden, con anulación trazable, e informes de trabajos, material, calidad y auditoría con CSV (MR-031, MR-045, PR 114).
- Correo en Comunicaciones (IMAP/SMTP, apagado por defecto): el remitente no identifica a nadie y el agente no contesta por correo (MR-063, PR 116).
- Las ventanas preguntan antes de descartar lo escrito y la cola sin cobertura dice qué falta por enviar (MR-041, MR-046, PR 113).
- Corregido: reenviar un movimiento de almacén con otras series u otro recuento se rechaza; el historial de auditoría deja de admitir filas de cualquier miembro; fichas sin permiso, cargas cruzadas y recorrido de guías (PR 114 y 118).
- Coordinación multiagente con worktrees documentada ([docs/COORDINACION_MULTIAGENTE.md](docs/COORDINACION_MULTIAGENTE.md), issue 112).

**Verificación:** CI de cada PR con pruebas sintéticas y revisión independiente de las PR 113 a 116. Sin revisión visual en móvil real, sin servidor de correo real.

**Despliegue (25/12/2026):** `dea44d3` en el VPS definitivo, autorizado por el propietario; desde `302c021`, así que incluye también las PR 110 y 111. Copia cifrada y restauración verificada antes (292 huellas), 9 migraciones, `comprobar.sh` con 0 fallos y pantalla de acceso comprobada desde fuera. No se han probado recorridos con sesión en el servidor. El repositorio del servidor es superficial: traer el commit con `git fetch --depth 1 origin <sha>` y comprobar `HEAD` antes de instalar.

## 2026-12-26 — Accesibilidad del acceso (MR-046, propuesta)

- El control para mostrar y ocultar la contraseña recibe un nombre accesible en castellano; acciones de acceso con área mayor, borde visible de campos y foco existente conservado. Nuevo control del recorrido web de CI sin introducir credenciales a cuatro anchos.
- **Verificación:** observación del acceso actual y lectura del código; compilación Flutter y prueba del candidato pendientes de CI. Sin despliegue.

## 2026-12-26 — Decisiones del propietario sobre el circuito

- Una incidencia solo se cierra con las órdenes terminadas aprobadas en la revisión de oficina (las anuladas no cuentan; sin órdenes no hay parte que exigir).
- Quien ha participado en un trabajo (asignado, cuadrilla, quien lo dio por terminado o rellenó el parte) no puede aprobarlo: hace falta una segunda persona con permiso de gestión. Excepción: un administrador sí puede.
- Una orden aprobada sigue admitiendo consumos y devoluciones de material (sin cambios).
- Regla en la migración `20270101090000` con sus pruebas SQL. Integrado no significa desplegado.

## 2026-12-27 — Consolidación funcional, UX y puesta en marcha

- **Partidas (PR 128, MR-036, MR-045):** partidas ejecutadas por orden en la revisión de oficina, con propuesta del mapeo versionado, sin correspondencia, rectificaciones con historial e informe de conciliación con CSV. Se teclean a mano: no hay importador ni exportador hasta tener las muestras. Sin importes.
- **Puesta en marcha y formación (PR 129, MR-047):** centro de comprobación para administración y formación por perfiles en Ayuda. Copia, restauración y prueba de correo quedan anotadas en la base de datos.
- **Pruebas y correcciones (PR 130, MR-052 a MR-057):** quien pierde el acceso deja de ver sus consultas anteriores; se retiran las citas inventadas; los documentos no pueden disfrazar etiquetas; cerrar una incidencia a la vez que se reabre o añade una orden ya no la deja cerrada con trabajo sin aprobar. Circuito completo con dos sesiones, caída, reinicio y restauración en CI.
- **UX (PR 131, MR-041, MR-046):** altas repetidas sin duplicar, conflictos sin cobertura resolubles, foto de cámara recuperada, aviso al cerrar sesión, búsqueda y filtros conservados, buscador de órdenes, ajustes de móvil a 320 px y Comunicaciones. Detalle en [docs/UX_AUDITORIA.md](docs/UX_AUDITORIA.md).

**Verificación:** CI de cada PR con datos sintéticos y revisión independiente de las PR 128, 129 y 131. Veredicto de diseño: pendiente de validación (teléfono real, lector de pantalla, zoom 200 % y volumen real).

**Despliegue (27/12/2026):** `1e2c527` en el VPS definitivo, autorizado por el propietario (PR 127 en `8825c14` y el resto después). Copia cifrada y restauración verificada antes y después, 4 migraciones en total y `comprobar.sh` con 0 fallos. Sin recorridos con sesión en el servidor. El centro de puesta en marcha marca como pendientes las personas, zonas, plazos, plantilla de parte, almacén, material, partidas, red, canales y correo saliente.
