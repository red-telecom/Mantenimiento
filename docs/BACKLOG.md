# BACKLOG CANÓNICO — Mantenimiento Red / Fibraport

**Versión:** 010 · **Fecha:** 2026-12-25 · **Estado:** plataforma instalada en el VPS definitivo, accesible con cuenta, sin datos reales.  
**Total:** 64 tareas, 39 P0 y 25 P1. 34 cerradas.  
**Fuentes:** [BLUEPRINT](../BLUEPRINT.md), [roadmap](../roadmap.md), [KB-001](KNOWLEDGE_BASE_001.md), [configuración territorial/SLA](PROJECT_MASTER.md), [ADR-0001](adr/0001-infrastructure.md), [gobierno y DoD](KNOWLEDGE_BASE_PROJECT_INSTRUCTIONS.md), [ADR-0003: conocimiento del agente](adr/0003-agent-knowledge.md).

## Registro y seguimiento

**Decisión vigente DEC-017 (23/12/2026):** Carlos autoriza que la aplicación se pueda abrir desde cualquier ubicación, con límite de intentos de acceso. Sustituye a la restricción por red de DEC-014 solo para la web y su API: el registro público sigue cerrado, la administración del servidor no cambia y siguen sin habilitarse usuarios ni datos reales hasta la aceptación final.

**Decisión vigente DEC-014 (22/12/2026):** Carlos confirma VPS activado, vacío, uso y operación internos de Fibraport. Se autoriza la instalación inicial directamente en el VPS definitivo en estado preoperativo, sin otro entorno de laboratorio/staging/preproducción ni piloto separado. CI y pruebas sintéticas en la instalación definitiva, acceso restringido y verificación de restauración siguen siendo obligatorios. No habilitar usuarios ni datos reales hasta la aceptación final «listo para producir». Claude Code preparará el acceso SSH/MCP dedicado; todavía no está verificado. No se autoriza por inferencia acceder a otros servidores, adquirir servicios, transferir datos ni modificar infraestructura ajena.

Cada tarea tiene una única issue en GitHub, enlazada en su línea de estado (23/12/2026). Este fichero conserva alcance, criterios y evidencia; la issue, la conversación y si está abierta o cerrada. Los dos se cambian en la misma PR, con `Closes #n` si la tarea se cierra. El identificador MR es el estable: el número de issue no coincide con él. No incluir material privado ni detalles de seguridad explotables en este fork público.

Estado inicial: pendiente salvo dependencias externas específicas identificadas. Ninguna prioridad implica autorización para conectar a producción ni para introducir datos reales. P0 = bloqueante de fase/entrega o seguridad crítica; no implica que las 39 tareas deban arrancar simultáneamente. P1 = importante, se necesita según gate de su fase. Responsables por función son sugeridos, no asignaciones a personas. Valores reales de materiales, catálogos, SLA, tarifas y topología se gestionan solo en entorno autorizado.

**Formato de ejecución de cada tarea:** problema/objetivo en el título, alcance y plan en «Trabajo», hipótesis de reutilización (verificar), dependencias, prioridad, función responsable, criterios de aceptación y pruebas, riesgo/rollback, evidencia y estado. No-alcance común: servicios de otras empresas, módulos de abonados, costes/proveedores no aprobados, datos reales en Git y despliegue no autorizado. Antes de ejecutar, concretar prueba, rama, estimación y rollback específico; tras ejecutar, escribir evidencia (SHA, CI, entorno, fecha, resultado), enlazar PR/issue y actualizar estado. 

### Política de rollback y pruebas comunes

| Clase | Riesgo / rollback obligatorio |
|---|---|
| DOC | Riesgo de decisiones incorrectas o sin evidencia; reversible por commit de documentación, registrar nueva decisión sin borrar histórico. Pruebas mediante revisión, trazabilidad y conciliación con fuentes. |
| INF | Riesgo de disponibilidad/configuración. Prechecks de identidad; config versionada sin secretos, acceso restringido preoperativo, backup o snapshot cuando aplique, verificación postcambio; revertir versión/config segura probada. Instalación inicial del VPS vacío autorizada por DEC-014; apertura real y cambios con impacto posterior requieren autorización. |
| DB | Riesgo de integridad, acceso e idempotencia. Migración aditiva o reversible probada en aislamiento, copia y restauración según impacto; revertir aplicación/flags o movimientos compensatorios autorizados sin perder originales. Pruebas SQL/RLS/RPC, concurrencia, idempotencia, upgrade y base vacía según caso. |
| SEC | Riesgo de confidencialidad/privilegios. Pruebas negativas por roles/ámbitos y evidencias privadas. Fallar cerrado/inhabilitar acceso si hay fallo; no revertir a un estado inseguro; rollback validado y autorizado. |
| UI | Riesgo de regresión operativa. Feature flag o rollback de build probado, sin romper datos y permisos; walkthrough web/móvil, accesibilidad y regresiones. |
| QA | Riesgo de falso positivo o fuga de datos. No avanzar gate si falla, corregir/repetir prueba con fixtures sintéticos. Se revierte la apertura real o cambio de entorno según el runbook y autorización. |

## Resumen

| Fase | Tareas | P0 | P1 | Gate |
|---|---:|---:|---:|---|
| 0 · Fundamentos y levantamiento | 6 | 5 | 1 | G0 |
| 1 · Base FieldFleet ejecutable y segura | 9 | 9 | 0 | G1 |
| 2 · Configuración territorial, red mínima y SLA | 8 | 7 | 1 | G2 |
| 3 · Vertical de negocio: de ticket a fichero final | 15 | 13 | 2 | G3 |
| 4 · Industrialización, operativa de campo, agente técnico e IA | 20 | 2 | 18 | G4 |
| 5 · Aceptación, apertura real y operación | 4 | 3 | 1 | G5 |
| **Total** | **62** | **39** | **23** | — |

## Desarrollo y validación operativa

- **Cerrada: desarrollo.** Cumple sus criterios técnicos con pruebas repetibles. Lo que tiene que confirmar Fibraport figura como **Validación operativa** y se recoge en MR-047; no reabre el desarrollo salvo que cambie el requisito.
- **Desarrollo terminado; falta…** El código está probado con datos inventados, pero su criterio de aceptación exige algo externo.
- **En curso, Pendiente o Bloqueada.** Queda desarrollo o falta una dependencia real, que se nombra.

## Fase 0 — Fundamentos y levantamiento

**G0 — alcance, responsables, criterios de validación y entorno identificados; muestras autorizadas disponibles o las tareas dependientes bloqueadas. Sin datos reales ni apertura al público.**

### MR-001 — Validar licencia, titularidad y perímetro de uso

- [x] **P0 · Confirmada (perímetro de uso)** · Dependencias: — · Función propuesta: Dirección. · [Issue 39](https://github.com/red-telecom/Mantenimiento/issues/39)
- **Trabajo:** Confirmar titular y operador del alojamiento, alcance interno y condiciones para colaboradores; conservar avisos y modificaciones.
- **Candidato de reutilización / diseño:** ADR-0001, LICENSE y AGENTS.
- **Aceptación y pruebas:** Decisión documentada; si el régimen de acceso/alojamiento no encaja, bloquea puesta en servicio.
- **Riesgo/rollback:** clase DOC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Carlos confirmó el 22/12/2026 VPS vacío y Fibraport como operador/usuario interno, sin servicio gestionado a terceros. LICENSE ELv2 revisada en referencia b8799110; conservar avisos y revisar acceso de colaboradores antes de habilitarlos. DEC-014. Aceptación documental, no certificación jurídica ni instalación.

### MR-002 — Confirmar VPS, accesos, DNS y entorno autorizado

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-001 · Función propuesta: Infraestructura. · [Issue 40](https://github.com/red-telecom/Mantenimiento/issues/40)
- **Trabajo:** Verificar recursos reales, acceso autorizado, proveedor/ubicación, identidad del entorno, estado vacío y preparación del VPS definitivo preoperativo; sin otro entorno. Claude Code configura acceso dedicado; no habilitar clientes o datos reales.
- **Candidato de reutilización / diseño:** ADR-0001; deployment/mantenimientored/.
- **Aceptación y pruebas:** Inventario privado verificado, VPS definitivo preoperativo con acceso restringido y criterios de acceso; dominio comprado no equivale a DNS/SSL.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** VPS verificado por la API del proveedor y por SSH: titularidad, recursos (4 vCPU, 8 GB, 75 GB), Ubuntu 26.04 y ausencia de cargas o datos. Acceso solo con clave dedicada. Dominio y subdominio de API en DNS con TLS válido. Acceso operado por SSH desde Claude Code; no se ha instalado un servidor MCP de terceros. [PR 5](https://github.com/red-telecom/Mantenimiento/pull/5).

### MR-003 — Levantamiento de tickets, partes, salida y catálogos

- [ ] **P0 · Bloqueada: muestras** · Dependencias: — · Función propuesta: Producto/Oficina. · [Issue 41](https://github.com/red-telecom/Mantenimiento/issues/41)
- **Trabajo:** Obtener muestras anonimizadas Q-001–Q-005 (email con ID, ficheros de contrata y oficina, catálogos/reglas e inventario), registrar campos y casos límite, responsable de aceptación.
- **Candidato de reutilización / diseño:** docs/KNOWLEDGE_BASE_001.md; módulos de documentos y catálogo.
- **Aceptación y pruebas:** Matriz origen/destino y fixtures sintéticos aprobados; no inventar columnas ni tarifas ni publicar muestras reales.
- **Riesgo/rollback:** clase DOC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-004 — Levantamiento de red, zonas y SLA

- [ ] **P0 · Bloqueada: datos de negocio** · Dependencias: — · Función propuesta: Operaciones/Producto. · [Issue 42](https://github.com/red-telecom/Mantenimiento/issues/42)
- **Trabajo:** Recopilar Q-006–Q-010: zonas reales, topología, tipos de actuación, prioridades, SLA/calendarios/pausas, contratas, dispositivos, permisos y comunicación; definir quién confirma cada dato.
- **Candidato de reutilización / diseño:** docs/PROJECT_MASTER.md; activos, calendario y roles heredados.
- **Aceptación y pruebas:** Diccionario de negocio y casos de prueba acordados; los valores aún no recibidos quedan explícitamente pendientes.
- **Riesgo/rollback:** clase DOC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-005 — Gobierno Git, backlog y estrategia de cambios

- [x] **P0 · Cerrada (23/12/2026)** · Dependencias: — · Función propuesta: Lead técnico. · [Issue 43](https://github.com/red-telecom/Mantenimiento/issues/43)
- **Trabajo:** Registrar backlog y estados; comprobar posibilidad de habilitar Issues, rama protegida, PR, checks requeridos, secretos fuera de fork y circuito privado de seguridad; no alterar settings sin aprobación.
- **Candidato de reutilización / diseño:** AGENTS.md, instrucciones KB y GitHub Actions.
- **Aceptación y pruebas:** Backlog estable; autorización y evidencia de controles efectivos; si Issues no disponible, conservar ID canónico y enlace de futura issue.
- **Riesgo/rollback:** clase DOC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** el trabajo va por ramas y PR con CI obligatoria por norma; GitHub busca secretos y bloquea su subida. Autorizado por el propietario el 23/12/2026: Issues activado con una por tarea, y `main` protegida contra reescritura y borrado, con la CI obligatoria en cada PR y sin exigir revisor. Quien administra conserva una salida de emergencia.

### MR-006 — Inventario de reutilización y prueba de encaje funcional

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-003, MR-004 · Función propuesta: Arquitectura/QA. · [Issue 44](https://github.com/red-telecom/Mantenimiento/issues/44)
- **Trabajo:** Clasificar provisionalmente por módulo REUTILIZAR/ADAPTAR/NUEVO/OCULTAR; contrastar código y muestras disponibles, inventariar modelos/servicios SQL/UI; prueba dinámica de la matriz tras MR-007 y MR-008 en G1.
- **Candidato de reutilización / diseño:** WorkOrder, Task, Asset, MaintenanceLog, catálogos, inventario, formularios, reporting.
- **Aceptación y pruebas:** Matriz estática fechada en F0, pruebas dinámicas de los casos prioritarios completadas en G1; archivos y motivos, divergencias registradas sin atribuir funcionalidad probada al mero código.
- **Riesgo/rollback:** clase DOC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** matriz en [REUTILIZACION](REUTILIZACION.md); la prueba dinámica es el recorrido de cada CI. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** contraste con los ficheros reales (MR-003, MR-004).

## Fase 1 — Base FieldFleet ejecutable y segura

**G1 — instalación reproducible en el VPS definitivo aún preoperativo; migraciones y build comprobados; CI, autorización, archivos y restauración probados con datos sintéticos sin habilitar usuarios reales. Gate antes de datos reales. Castellanización de superficies habilitadas e identidad MantenimientoRed verificadas, con avisos legales preservados (MR-014/MR-051).**

### MR-007 — Fijar stack reproducible y construir FieldFleet

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-002 · Función propuesta: Plataforma/Flutter. · [Issue 45](https://github.com/red-telecom/Mantenimiento/issues/45)
- **Trabajo:** Fijar Flutter/Dart, CLI/runtime Supabase, dependencias e imágenes revisadas; reproducir build web y seleccionar plataformas móviles a validar.
- **Candidato de reutilización / diseño:** pubspec.yaml, pubspec.lock, .github/workflows/ci.yml, deployment/mantenimientored/.
- **Aceptación y pruebas:** Build reproducible desde checkout limpio (CI o entorno de desarrollo), instalación en VPS definitivo, versiones registradas, errores reproducibles; sin actualización masiva sin análisis.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Backend fijado a Supabase autohospedado 0.8.7. La web se compila en CI con versiones fijadas y se publica por versiones, con vuelta atrás. Plataforma móvil elegida: Android; cada CI compila un paquete de comprobación y revisa sus permisos. [PR 5](https://github.com/red-telecom/Mantenimiento/pull/5), [PR 6](https://github.com/red-telecom/Mantenimiento/pull/6), [PR 28](https://github.com/red-telecom/Mantenimiento/pull/28). La firma definitiva y la prueba en teléfono siguen en MR-041.

### MR-008 — Migraciones versionadas y baseline de base de datos

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-007 · Función propuesta: Backend/DevOps. · [Issue 46](https://github.com/red-telecom/Mantenimiento/issues/46)
- **Trabajo:** Ejecutar migraciones heredadas en base vacía, revisar compatibilidad y ruta de actualización, ledger, fallos y rollback; probar seeds sintéticos y Edge Functions.
- **Candidato de reutilización / diseño:** supabase/migrations/, supabase/config.toml, supabase/functions/.
- **Aceptación y pruebas:** Instalación limpia y upgrade probado, estado del ledger comprobado, smoke de funciones; sin repair/reset sobre datos útiles.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** instalación desde cero, repetición sin cambios y actualización desde la versión publicada con datos sintéticos, comparando que nada se pierde (`pruebas/actualizacion.sh`), en cada CI. Las funciones del servidor se prueban con sesión en `recorrido`. [PR 5](https://github.com/red-telecom/Mantenimiento/pull/5), [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37).

### MR-009 — Identidad, usuarios, roles y permisos backend

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-008 · Función propuesta: Backend/QA. · [Issue 47](https://github.com/red-telecom/Mantenimiento/issues/47)
- **Trabajo:** Conservar Auth/workspaces/roles; roles Admin, coordinación, oficina, almacén, contrata, técnico y auditor propuestos; revisar invitaciones y límites; matriz por ámbito y trabajo asignado.
- **Candidato de reutilización / diseño:** workspace_member_service, auth_service, RLS/RPC existentes.
- **Aceptación y pruebas:** Pruebas negativas por rol y ámbito, usuarios sin acceso, revocación e invitaciones; antes de habilitar contratas confirmar licencia/perímetro.
- **Riesgo/rollback:** clase SEC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** permisos por rol aplicados en la base de datos, sin lectura anónima; más de 700 casos en `supabase/tests/permisos.sql`, con revocación e invitaciones. [PR 7](https://github.com/red-telecom/Mantenimiento/pull/7). **Validación operativa:** que Fibraport confirme el reparto por rol. El acceso de contratas sigue cerrado.

### MR-010 — Privacidad de evidencias y autorización de archivos

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-009 · Función propuesta: Backend/QA. · [Issue 48](https://github.com/red-telecom/Mantenimiento/issues/48)
- **Trabajo:** Revisar manejo de adjuntos, imágenes, URLs y permisos; asegurar acceso privado y temporal según rol/ámbito, retención y auditoría; detalle de riesgos fuera de Git.
- **Candidato de reutilización / diseño:** storage_service, field_form_service, Storage.
- **Aceptación y pruebas:** Pruebas de acceso anónimo, otra organización o trabajo no asignado, caducidad/revocación y upload seguro.
- **Riesgo/rollback:** clase SEC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Fotos, documentos y planos en almacenes privados; la aplicación los abre con enlaces firmados de 4 horas que solo se conceden a quien puede leer el fichero. Una etiqueta restringida también impide la descarga. Pruebas: matriz de permisos y `pruebas/ficheros.sh` (sin sesión, dirección estable y enlace caducado). Desplegado el 22/12/2026. Avatares y logotipos siguen públicos. [PR 11](https://github.com/red-telecom/Mantenimiento/pull/11). **Validación operativa:** plazos de conservación, que fija Fibraport.

### MR-011 — Red, secretos, configuración y observabilidad del VPS definitivo

- [ ] **P0 · En curso** · Dependencias: MR-002, MR-007 · Función propuesta: Infraestructura. · [Issue 49](https://github.com/red-telecom/Mantenimiento/issues/49)
- **Trabajo:** Revisar ejemplos Compose/Caddy, separar administración/servicios privados y externos, TLS, firewall/VPN, variables, logs sin datos sensibles y checks de salud.
- **Candidato de reutilización / diseño:** deployment/mantenimientored/, ADR-0001, configuración Supabase.
- **Aceptación y pruebas:** Escaneo/configuración autorizados, acceso administrativo privado, healthchecks y logs verificados; evidencias sensibles fuera del fork.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Cortafuegos, SSH sin contraseña, administración no publicada, acceso web limitado por red, salud cada 15 minutos. Un fallo de salud, copia o restauración manda un correo (`avisar.sh`), con un máximo de uno cada 6 horas por tarea; empieza a funcionar cuando se configure el SMTP. Pendiente: VPN propia y SMTP real. [PR 5](https://github.com/red-telecom/Mantenimiento/pull/5).

### MR-012 — Backup, restauración y procedimiento de actualización

- [ ] **P0 · Bloqueada: destino externo** · Dependencias: MR-008, MR-011 · Función propuesta: DevOps/QA. · [Issue 50](https://github.com/red-telecom/Mantenimiento/issues/50)
- **Trabajo:** Definir RPO/RTO con propietario, copia cifrada externa y custodia de claves; ensayar restauración aislada, rollback de migraciones y despliegue reproducible.
- **Candidato de reutilización / diseño:** deployment/mantenimientored/, ADR-0001.
- **Aceptación y pruebas:** Restauración íntegra de datos y archivos sintéticos, checksums y tiempos medidos; no declarar por mera existencia de backup.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Copia cifrada diaria y restauración semanal comparada con el original; ejecutadas en el VPS (195 comprobaciones iguales, 20 s, base sin datos reales). Copia externa preparada y probada a mano (`traer-copia.ps1`, ver [OPERACION](OPERACION.md)); rechaza una copia dañada. Pendiente: que el propietario autorice el equipo de destino, custodie la clave y confirme RPO/RTO. [PR 5](https://github.com/red-telecom/Mantenimiento/pull/5).

### MR-013 — CI, checks y QA automatizados

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-005, MR-007, MR-008 · Función propuesta: DevOps/QA. · [Issue 51](https://github.com/red-telecom/Mantenimiento/issues/51)
- **Trabajo:** Ampliar CI a analyze/test/build, SQL/RLS, funciones, dependencias, secretos y E2E crítico; checks exigibles cuando se apruebe gobernanza; reports sin datos reales.
- **Candidato de reutilización / diseño:** .github/workflows/ci.yml, test/, supabase/tests/.
- **Aceptación y pruebas:** CI reproducible verde en rama de trabajo y pruebas críticas con resultados; fijar política de warnings, revisión y protección según autorización.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** CI con análisis, pruebas, instalación limpia, actualización, reglas y permisos, archivos privados, restauración, web, Android en emulador, control de marca y recorrido con sesión. GitHub busca secretos y bloquea su subida. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). La protección de rama se sigue en MR-005.

### MR-014 — Castellanización integral (es-ES) y navegación por rol

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-007, MR-009 · Función propuesta: Flutter/UX/QA. · [Issue 52](https://github.com/red-telecom/Mantenimiento/issues/52)
- **Trabajo:** Localizar el producto completo al castellano de España mediante localización mantenible: menús, login, ajustes, formularios, botones, estados, validaciones/errores, notificaciones, correos, informes/PDF/exportaciones propias, app web/móvil, ayudas y accesibilidad. Configurar formatos de fechas/hora, números/unidades/moneda. Traducir las superficies heredadas que se habiliten; ocultar módulos ajenos. Preservar datos originales, códigos externos, formato del fichero contractual y licencia/avisos legales exigidos; no traducir claves internas ni romper contratos API por cambiar etiquetas.
- **Candidato de reutilización / diseño:** router, home_screen, field_technician_catalog, componentes y tema; mecanismo l10n y cadenas heredadas.
- **Aceptación y pruebas:** inventario de cadenas y control de cadenas fijas sin traducir; todos los recorridos habilitados web y móvil, avisos y documentos propios en castellano de España, accesibles y consistentes; pruebas de formatos/validaciones, mensajes traducibles de backend, pantallas ocultas y permisos; cada nuevo módulo debe cumplirlo antes de activación. Excepciones justificadas únicamente por protocolo externo/dato original/licencia o términos técnicos aprobados.
- **Riesgo/rollback:** clase UI; revertir build/cadenas, mantener persistencia y contratos de datos sin cambios incompatibles.
- **Evidencia / issue / PR:** Pantallas, correos, plantillas y mensajes en castellano; módulos ajenos (finanzas, vehículos, fichajes, oportunidades, documentos comerciales, IA heredada) fuera del menú y sin ruta. El trabajo `recorrido` entra con sesión en cada CI y revisa más de 40 pantallas en escritorio, móvil y con rol técnico: ningún texto en inglés detectado. Eliminado el código de los módulos ajenos ([PR 31](https://github.com/red-telecom/Mantenimiento/pull/31)) y traducidos los errores de los servicios, la ayuda de comandos y el registro de auditoría ([PR 32](https://github.com/red-telecom/Mantenimiento/pull/32)). Retirados los restos de finanzas de las pantallas comunes ([PR 33](https://github.com/red-telecom/Mantenimiento/pull/33)). El recorrido abre además unas 70 ventanas y formularios ([PR 35](https://github.com/red-telecom/Mantenimiento/pull/35)). Fuente Inter incluida en el producto con su licencia, sin peticiones a Google. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** lectura por personas de cada perfil.

### MR-051 — Identidad visual y de producto MantenimientoRed

- [ ] **P0 · En curso: validar icono** · Dependencias: MR-001, MR-007, MR-014 · Función propuesta: Producto/Flutter/QA. · [Issue 89](https://github.com/red-telecom/Mantenimiento/issues/89)
- **Trabajo:** Nombre comercial y visible definitivo **MantenimientoRed** (exactamente, sin espacio). Sustituir identidad comercial heredada en superficies visibles no legales: nombre, logos/iconos autorizados, favicon, manifest/PWA, título/metadata web, pantalla de acceso, cabeceras, menús, ajustes, app labels/recursos de plataformas objetivo, plantillas de correo/avisos, informes/PDF propios, textos de ayuda, enlaces y datos demo que muestren marca antigua. Eliminar referencias comerciales ajenas en esas superficies; no introducir activos de marca de terceros ni cambiar identificadores internos de paquete/API/almacenamiento sin analizar impacto y ruta de migración. Dominio según ADR-0001. Validar logotipo/estilo propio con el propietario; mientras tanto, marca textual propia segura si procede.
- **Límite obligatorio:** conservar íntegros, visibles donde corresponda y sin ocultar ni alterar LICENSE Elastic License 2.0, avisos de copyright/licenciante/atribución exigidos, avisos de modificación y demás condiciones aplicables. La solicitud de cambiar la marca de producto no autoriza eliminación de avisos de licencia, sustitución de autoría original ni elusión de mecanismos de licencia. Los avisos legales y la procedencia técnica requerida son excepciones controladas al cambio de identidad comercial.
- **Candidato de reutilización / diseño:** assets/images, theme, configuración Flutter, web/manifest, runners móviles/escritorio según plataforma, plantillas de email/notificación y documentos; identificar referencias por inventario.
- **Aceptación y pruebas:** inventario y búsqueda de nombres antiguos/variantes en superficies habilitadas; comprobar web/PWA/móvil, login, cabeceras, correos y documentos propios, instalación limpia y upgrade donde proceda; branding visible MantenimientoRed sin marca comercial heredada salvo avisos legales exigidos. Verificar licencia/notices preservados y no romper deep links, auth, recursos, package IDs o notificaciones; registros sensibles fuera de Git público.
- **Riesgo/rollback:** clase UI; no alterar licencia ni avisos; rollback de recursos/build si falla el cambio y pruebas de actualización; ninguna migración destructiva de IDs.
- **Evidencia / issue / PR:** sin marca heredada en web, iconos, identificadores, correos, plantillas, PDF, exportaciones, ayuda ni datos de demostración; `tool/comprobar_marca.sh` lo vigila en cada CI. LICENSE intacta y aviso legal en la ayuda. Pendiente: que el propietario valide el icono provisional de tres nodos. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37).

## Fase 2 — Configuración territorial, red mínima y SLA

**G2 — alta de zonas e infraestructuras, inventario mínimo y selección/versionado de SLA probados con Backhaul/FTTH, excepciones, ausencia de regla, calendario y permisos.**

### MR-015 — Catálogo de zonas administrativas y zonas operativas

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-004, MR-008, MR-009 · Función propuesta: Backend/Flutter. · [Issue 53](https://github.com/red-telecom/Mantenimiento/issues/53)
- **Trabajo:** CRUD jerarquía CCAA/provincia/localidad y agrupación operativa independiente; vigencia, responsable, restricciones de consistencia y permisos; importación geográfica solo tras fuente aprobada.
- **Candidato de reutilización / diseño:** workspaces/settings, project/customer location y UI de catálogos como soporte.
- **Aceptación y pruebas:** Crear, editar, desactivar y validar jerarquía/ámbitos; conservar histórico y no duplicar ubicaciones por agrupaciones.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Tabla `zonas` con jerarquía comunidad/provincia/localidad y zonas operativas que las agrupan, pantalla en Ajustes, auditoría y permisos. `supabase/tests/zonas.sql` correcto en CI y en el VPS; pantalla comprobada con sesión en el recorrido. Desplegado en d296c86. La importación geográfica queda a la espera de la fuente que apruebe Fibraport. [PR 13](https://github.com/red-telecom/Mantenimiento/pull/13).

### MR-016 — Catálogo de infraestructura y tipos de activos

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-004, MR-008, MR-009 · Función propuesta: Backend/Flutter. · [Issue 54](https://github.com/red-telecom/Mantenimiento/issues/54)
- **Trabajo:** Backhaul y FTTH como semillas editables, subtipos/atributos de activo configurables, tipologías, formularios y reglas de vigencia; no fijar topología real sin levantamiento.
- **Candidato de reutilización / diseño:** asset_category_config, Asset, Property/Project.
- **Aceptación y pruebas:** Añadir tercer tipo sin cambio de código; configurar subtipos y vigencia; impedir borrado de referencias, probar permisos.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** tipos y subtipos editables; cada tipo define los datos de sus activos (texto, número, opción, sí o no, fecha), obligatorios o no, y la base los comprueba. Un tipo nuevo no requiere código y uno en uso no se borra. Pruebas en `red.sql` y `permisos.sql`. [PR 13](https://github.com/red-telecom/Mantenimiento/pull/13), [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** tipos y datos reales (MR-004).

### MR-017 — Asignaciones N:M zona–infraestructura

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-015, MR-016 · Función propuesta: Backend/Flutter. · [Issue 55](https://github.com/red-telecom/Mantenimiento/issues/55)
- **Trabajo:** Relacionar zona(s), tipo(s), responsable y vigencia; controlar solapamientos, tramos multiámbito y ámbito operativo/administrativo; conservar historial.
- **Candidato de reutilización / diseño:** modelos y pantallas de configuración/roles.
- **Aceptación y pruebas:** Una zona con Backhaul y FTTH; un tipo en varias zonas; desactivar sin perder histórico; probar conflictos y autorización.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Asignación de tipos a zonas con fechas; la base rechaza solapes y conserva el histórico. Desplegado en d296c86. El responsable se elige y se cambia desde la pantalla, y la base comprueba que es de la empresa. [PR 21](https://github.com/red-telecom/Mantenimiento/pull/21). [PR 13](https://github.com/red-telecom/Mantenimiento/pull/13).

### MR-018 — Inventario mínimo de activos y tramos FTTH/Backhaul

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-015, MR-016, MR-017 · Función propuesta: Backend/Flutter. · [Issue 56](https://github.com/red-telecom/Mantenimiento/issues/56)
- **Trabajo:** Adaptar Asset, ubicación y relaciones para nodos/tramos/elementos y pertenencia territorial; ID estable, estado, ubicación, relaciones y referencias; separar almacén de infraestructura.
- **Candidato de reutilización / diseño:** Asset, asset_category, project/property, map/location.
- **Aceptación y pruebas:** Crear activos/tramos sintéticos de ambos tipos y vincularlos a zonas/OT sin duplicar; permisos, histórico y búsqueda.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Tabla `activos_red`: nodos, tramos con sus dos extremos y elementos situados en ellos, con zona, tipo, estado y coordenadas; separada del material de almacén. Se vinculan a incidencias. Búsqueda, auditoría, permisos y pruebas en `supabase/tests/incidencias.sql`. Alta y edición en Incidencias › Infraestructura. [PR 16](https://github.com/red-telecom/Mantenimiento/pull/16).

### MR-019 — Catálogo versionado de SLA, calendarios y objetivos

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-004, MR-017 · Función propuesta: Backend/Flutter. · [Issue 57](https://github.com/red-telecom/Mantenimiento/issues/57)
- **Trabajo:** Panel de políticas/versión, calendario, zona horaria, prioridad/severidad, tipo de intervención, reglas de pausa, objetivos configurables (respuesta, in situ, restablecimiento, definitivo); contrato/operador solo si confirmado.
- **Candidato de reutilización / diseño:** settings, calendar y notificaciones como componentes; motor propio.
- **Aceptación y pruebas:** CRUD/clonado/vigencia y auditoría; sin plazos hardcoded; versiones inmutables una vez aplicadas, varios objetivos y prueba de horario.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Calendarios con horario, festivos y zona horaria; políticas con versiones que no cambian una vez publicadas, copia de la anterior al crear otra y varios objetivos. Pantalla en Ajustes › Plazos de servicio. Sin plazos sembrados. `supabase/tests/sla.sql` correcto en CI y en el VPS. Desplegado en d296c86. [PR 14](https://github.com/red-telecom/Mantenimiento/pull/14).

### MR-020 — Asignación de SLA por zona, infraestructura y criterio

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-019, MR-017 · Función propuesta: Backend/Flutter. · [Issue 58](https://github.com/red-telecom/Mantenimiento/issues/58)
- **Trabajo:** Resolver coincidencia explícita más específica, fallback deliberado por ámbito, criterios adicionales autorizados; detectar solapamientos y ausencia de regla; validaciones en servidor y preview del panel.
- **Candidato de reutilización / diseño:** Postgres/RPC, UI de configuración y roles.
- **Aceptación y pruebas:** Dos zonas×dos tipos con SLA distintos; excepción municipal, fallback, conflicto y sin regla explícitos; tests de permisos/fechas.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** `sla_resolver` aplica la regla más concreta en zona, tipo y prioridad; si ninguna lo es en todo, devuelve conflicto, y si no hay regla, lo dice. La pantalla permite comprobar qué plazo se aplicaría. Desplegado en d296c86. [PR 14](https://github.com/red-telecom/Mantenimiento/pull/14). **Validación operativa:** que Fibraport ratifique qué regla prevalece.

### MR-021 — Motor SLA servidor y trazabilidad de objetivos

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-019, MR-020 · Función propuesta: Backend/QA. · [Issue 59](https://github.com/red-telecom/Mantenimiento/issues/59)
- **Trabajo:** Calcular inicio, vencimiento, pausas, hitos y escalado por versión/calendario; snapshot para incidencia y reloj servidor, sin reinicio por edición ni cierre parcial; pruebas deterministas.
- **Candidato de reutilización / diseño:** Posible soporte scheduled Edge/pg_cron tras validar; motor propio.
- **Aceptación y pruebas:** Tests horario/24x7, cambios de versión, pausas, varias fechas objetivo, límites calendario y zona horaria; sin navegador; SLA desconocido no inventado.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** `sla_vencimiento` calcula en el servidor con calendario, festivos, pausas y cambios de hora; la incidencia guarda la versión aplicada y ni editarla ni reabrirla reinicia el reloj. Los avisos y escalados son de MR-042. Pruebas en `sla.sql` e `incidencias.sql`. [PR 14](https://github.com/red-telecom/Mantenimiento/pull/14), [PR 16](https://github.com/red-telecom/Mantenimiento/pull/16).

### MR-022 — Panel de configuración y aceptación territorial

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-015, MR-016, MR-017, MR-018, MR-019, MR-020, MR-021, MR-014, MR-051 · Función propuesta: Flutter/QA. · [Issue 60](https://github.com/red-telecom/Mantenimiento/issues/60)
- **Trabajo:** Consolidar UX de zonas, infraestructura, activos, SLA y asignaciones, vista previa y alertas de conflictos; auditar cambios y validar por roles.
- **Candidato de reutilización / diseño:** componentes de settings, catálogos y auditoría heredados.
- **Aceptación y pruebas:** Walkthrough web de crear zona y políticas distintas; cambio de versión preserva histórico; vistas de configuración ordenadas y permisos efectivos.
- **Riesgo/rollback:** clase UI; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** La pantalla de SLA avisa de las zonas con infraestructura que quedarían sin plazo (sin regla, reglas en conflicto o política sin versión vigente) y dice con qué prioridades; lo calcula `sla_cobertura` con el mismo resolutor que las incidencias. Pruebas en `sla.sql` y `permisos.sql`. Desplegado en c1c90ca. [PR 23](https://github.com/red-telecom/Mantenimiento/pull/23). **Validación operativa:** recorrido con la configuración real (MR-004).

## Fase 3 — Vertical de negocio: de ticket a fichero final

**G3 — flujo representativo de punta a punta con ticket original, incidencia multi-OT, subcontrata, parte, materiales, mapeo de partidas, SLA, aprobación y fichero final validado; comparado con muestras aprobadas.**

### MR-023 — Dominio externo: ticket, original y deduplicación

- [ ] **P0 · Desarrollo terminado; faltan muestras** · Dependencias: MR-003, MR-008, MR-009, MR-010 · Función propuesta: Backend/Oficina. · [Issue 61](https://github.com/red-telecom/Mantenimiento/issues/61)
- **Trabajo:** Modelar origen+ID externo obligatorio, ID interno, original/adjuntos protegidos, versiones de reenvío, normalización, errores y discrepancias; validar unicidad con muestras.
- **Candidato de reutilización / diseño:** Storage, documentos, proyectos y servicios reutilizables.
- **Aceptación y pruebas:** Ticket duplicado/reenvío no crea otra incidencia ni borra original; falta de ID a cola de revisión; auditabilidad y permisos.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Registro de tickets con origen e identificador externo; el original no se modifica, un duplicado no crea otro y un reenvío distinto queda como otra versión por revisar. Sin identificador, pasa a revisión. Adjuntos originales en un almacén privado que no permite cambiarlos ni borrarlos. Pendiente: validar con las muestras reales (MR-003). [PR 16](https://github.com/red-telecom/Mantenimiento/pull/16).

### MR-024 — Bandeja de entrada email y registro manual asistido

- [ ] **P0 · En curso: desarrollo terminado; faltan muestras y buzón autorizado** · Dependencias: MR-023, MR-011 · Función propuesta: Backend/Operaciones. · [Issue 62](https://github.com/red-telecom/Mantenimiento/issues/62)
- **Trabajo:** Definir canal autorizado y parser a partir de Q-001, con idempotencia, registro de origen, adjuntos, cuarentena/reintentos, fallback manual y supervisión; no acoplar correo ajeno.
- **Candidato de reutilización / diseño:** email/Edge e infraestructura de notificaciones como soporte, parser propio.
- **Aceptación y pruebas:** Fixtures normal, sin ID, duplicado, adjunto inválido y error transitorio; sin pérdida, registro de fallo y reintento; correo real solo tras autorización.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 115](https://github.com/red-telecom/Mantenimiento/pull/115) y [PR 117](https://github.com/red-telecom/Mantenimiento/pull/117): cargar .eml o pegar, propuesta de campos, adjuntos, deduplicación, cuarentena y alta desde una conversación. `supabase/tests/`, `test/widgets/registro_aviso_test.dart`. Sin probar con correos reales; .msg no admitido. Desplegado `dea44d3` el 25/12/2026. **Validación operativa:** formato e identificador del aviso (Q-001).

### MR-025 — Incidencia de infraestructura, afectación y SLA

- [x] **P0 · Cerrada (22/12/2026)** · Dependencias: MR-018, MR-020, MR-021, MR-023 · Función propuesta: Backend/Flutter. · [Issue 63](https://github.com/red-telecom/Mantenimiento/issues/63)
- **Trabajo:** Crear incidencia desde ticket/manual, clasificar severidad, activos/tramos afectados, zona/tipo, realidad observada; snapshot SLA según política y estados propuestos, preservar origen.
- **Candidato de reutilización / diseño:** Project, property_issue, Task, WorkOrder como candidatos; entidad específica si necesario.
- **Aceptación y pruebas:** Ticket→incidencia con múltiples activos, discrepancias y snapshot SLA; ausencia de asignación visible; permisos; audit trail.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Incidencia manual o desde ticket, con zona, tipo, prioridad, varios activos afectados, realidad observada y copia del SLA aplicado; si no hay regla, se avisa y no se inventa plazo. Pausas con motivo, objetivos y historial con autor. `supabase/tests/incidencias.sql` y matriz de permisos. [PR 16](https://github.com/red-telecom/Mantenimiento/pull/16).

### MR-026 — Órdenes de trabajo y transición operativa

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-025, MR-009 · Función propuesta: Backend/Flutter. · [Issue 64](https://github.com/red-telecom/Mantenimiento/issues/64)
- **Trabajo:** Adaptar WorkOrder, historial y tareas; múltiples OT por incidencia y OT autónoma preventiva; asignación, aceptación, ejecución, revisión, cancelación/reapertura según reglas aprobadas.
- **Candidato de reutilización / diseño:** WorkOrder, WorkOrderService, all_work_orders_screen, Task.
- **Aceptación y pruebas:** Incidencia multi-OT; finalización parcial no cierra incidencia ni reinicia SLA; transiciones no autorizadas denegadas, eventos auditados.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Alta y ficha propias de la orden (antes solo se llegaba desde el presupuesto heredado), varias por incidencia y también sueltas; número único asignado por la base de datos y transiciones controladas en el servidor. Terminar una orden no cierra la incidencia. Solo quien gestiona órdenes puede cancelarlas. [PR 16](https://github.com/red-telecom/Mantenimiento/pull/16). **Validación operativa:** reglas de revisión y reapertura que apruebe Fibraport.

### MR-027 — Contratas, cuadrillas, asignación y circuito de entrega

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-026, MR-009, MR-014 · Función propuesta: Backend/Flutter. · [Issue 65](https://github.com/red-telecom/Mantenimiento/issues/65)
- **Trabajo:** Reutilizar Vendor, contactos, planificación y roles; limitar acceso a trabajos asignados; asignar, notificar, reasignar, aceptar/rechazar y seguir; canal de contrata definido.
- **Candidato de reutilización / diseño:** Vendor, vendor_service, work_orders, calendar/schedule.
- **Aceptación y pruebas:** Contrata A no ve trabajos B, reasignación auditable, confirmación cuando proceda; circuito/licencia para acceso externo validado antes de activarlo.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Cuadrillas propias y de contrata, asignación a persona, cuadrilla o contrata, aceptar o rechazar con motivo, avisos e histórico con autor que nadie puede reescribir. Quien va en la cuadrilla ve sus órdenes; el resto de técnicos, no. Pruebas en `supabase/tests/asignaciones.sql`, incluida la separación entre contratas. [PR 18](https://github.com/red-telecom/Mantenimiento/pull/18). **Validación operativa:** canal con la contrata y licencia antes de abrir el acceso externo; hasta entonces la oficina anota la respuesta.

### MR-028 — Material: entrega previa y saldo por origen

- [x] **P0 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-003, MR-009, MR-027 · Función propuesta: Backend/Almacén. · [Issue 66](https://github.com/red-telecom/Mantenimiento/issues/66)
- **Trabajo:** Adaptar movimientos/existencias; entregas de material Fibraport a contrata/cuadrilla incluso antes de la existencia del ticket/OT, origen explícito, unidades, historial, devolución y saldo; vinculación posterior auditada y propiedad según contrato.
- **Candidato de reutilización / diseño:** inventory_stock_movement_service, inventory_item_service, Asset.
- **Aceptación y pruebas:** Entrega previa y devolución con saldo correcto; posterior asociación a OT sin nueva salida; operaciones idempotentes, atómicas y permisos; no confundir propiedad y consumo.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Entregas y devoluciones a contratas y cuadrillas, también antes de que exista la orden, sobre el mismo registro del almacén; saldo por quien lo tiene; vinculación posterior a la orden sin mover material y con autor; repetir un envío no repite la salida; los movimientos no se editan ni se borran. Pruebas en `supabase/tests/material.sql`. [PR 19](https://github.com/red-telecom/Mantenimiento/pull/19). **Validación operativa:** propiedad del material según contrato (Q-005).

### MR-029 — Recepción del parte de ejecución de contrata

- [ ] **P0 · En curso: parte interno desarrollado; importador bloqueado por las muestras** · Dependencias: MR-003, MR-026, MR-027, MR-010 · Función propuesta: Backend/Oficina. · [Issue 67](https://github.com/red-telecom/Mantenimiento/issues/67)
- **Estado 27/12/2026:** 27/12/2026, PR 128: las partidas declaradas se anotan a mano en la revisión de oficina. El importador sigue bloqueado por las muestras.
- **Trabajo:** Importar fichero según esquema validado; conservar original, datos ejecutados y relación ticket/OT; partes/actuaciones múltiples, validación de filas, versiones de rectificación.
- **Candidato de reutilización / diseño:** FieldFormService, DocumentService, WorkOrder items; importador nuevo según formato.
- **Aceptación y pruebas:** Fixtures Q-002: normal, rectificado, campos inválidos, ID incorrecto; error por fila, no duplicación ni pérdida, registro de revisión.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 115](https://github.com/red-telecom/Mantenimiento/pull/115): plantillas de parte versionadas y rectificaciones que conservan lo anterior. El importador del fichero de la contrata no se implementa sin Q-002; las columnas no se inventan. Desplegado `dea44d3` el 25/12/2026. El personal externo de contrata no rellena partes en la aplicación.

### MR-030 — Captura técnica, evidencias y mediciones

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-026, MR-029, MR-010, MR-014 · Función propuesta: Flutter/Operaciones. · [Issue 68](https://github.com/red-telecom/Mantenimiento/issues/68)
- **Trabajo:** Adaptar formularios/checklists y evidencias privadas por tipo de activo/actuación; fotos, mediciones, ubicación, firma cuando proceda, validación y borrador; no inventar exigencias.
- **Candidato de reutilización / diseño:** FieldFormService, field_form_fill_screen, Storage, GPS y widgets de campo.
- **Aceptación y pruebas:** Parte con medición/evidencia requerida, rechazo si falta, historial y privacidad; casos Backhaul/FTTH con muestras sintéticas.
- **Riesgo/rollback:** clase UI; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Fichas configurables por infraestructura con medidas y límites, opciones, sí o no, texto y fotos privadas. Borrador, entrega, devolución con motivo e historial; sin la ficha obligatoria la orden no se termina. Funciona sin cobertura. Pruebas: `supabase/tests/fichas.sql`, permisos y recorrido sin red. Desplegado `05d9557` el 22/12/2026. [PR 34](https://github.com/red-telecom/Mantenimiento/pull/34). **Validación operativa:** fichas reales del operador (Q-002) y, si las exige, firma y ubicación.

### MR-031 — Consumos, devoluciones y conciliación por trabajo

- [ ] **P0 · En curso: desarrollo principal terminado** · Dependencias: MR-028, MR-029 · Función propuesta: Backend/Almacén/QA. · [Issue 69](https://github.com/red-telecom/Mantenimiento/issues/69)
- **Estado 27/12/2026:** PR 128: el material se ve junto a las partidas, sin convertirlo en ellas (no hay equivalencia artículo-partida).
- **Trabajo:** Vincular líneas de parte a movimientos transaccionales y origen Fibraport/contrata, unidades/series cuando proceda; reservas/ajustes autorizados, conciliación y reversión de rectificación.
- **Candidato de reutilización / diseño:** RPC de inventario y movimientos heredados.
- **Aceptación y pruebas:** Entrega menos consumo/devolución = saldo; importación/reintento no duplica; rectificación compensatoria conserva historial; pruebas concurrentes.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 114](https://github.com/red-telecom/Mantenimiento/pull/114) y [PR 118](https://github.com/red-telecom/Mantenimiento/pull/118): consumo por orden con origen Fibraport o contrata, anulación compensatoria, idempotencia y concurrencia (`supabase/tests/consumo.sql`, `almacenes.sql`, `pruebas/simultaneo.sh`). Pendiente: consumo sin cobertura, reservas, enlace por línea de parte y validación con inventario real. Desplegado `dea44d3` el 25/12/2026.

### MR-032 — Catálogos de partidas origen y destino independientes

- [ ] **P0 · Desarrollo terminado; faltan muestras** · Dependencias: MR-003, MR-008, MR-009 · Función propuesta: Backend/Oficina. · [Issue 70](https://github.com/red-telecom/Mantenimiento/issues/70)
- **Trabajo:** Reutilizar catálogo/partidas y unidades; separar catálogo de contrata y de reconocimiento, código/unidad/vigencia/versiones, precios solo si se confirman, permisos y carga validada.
- **Candidato de reutilización / diseño:** catalog_service, catalog_screen, presupuestos y WorkOrder items.
- **Aceptación y pruebas:** Importar dos catálogos sintéticos con códigos y unidades distintas; versiones vigentes, duplicados detectados, importación no destructiva, precios privados.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Catálogos de contrata y de destino separados, con versiones, vigencia y carga de CSV que no se aplica si hay algún error. Precios visibles solo con permiso de costes. Pruebas con datos inventados: `supabase/tests/partidas.sql`. Desplegado `b9f4f61` el 22/12/2026. Pendiente: catálogos reales (Q-003, Q-004). [PR 30](https://github.com/red-telecom/Mantenimiento/pull/30).

### MR-033 — Motor de mapeo de partidas y desgloses versionado

- [ ] **P0 · Desarrollo terminado; faltan muestras** · Dependencias: MR-032, MR-029, MR-003 · Función propuesta: Backend/Oficina. · [Issue 71](https://github.com/red-telecom/Mantenimiento/issues/71)
- **Estado 27/12/2026:** PR 128: mapeo conectado con la orden terminada; la propuesta se guarda por versión. Faltan reglas y casos reales.
- **Trabajo:** Reglas 1:1, 1:N, N:1 y condicionales; unidad/cantidad/factor o regla aprobada; conservar origen, regla/versión, destino, excepciones no mapeadas. No inferir partidas/tarifas con IA.
- **Candidato de reutilización / diseño:** catalog_service y documentos/budget como soporte; motor específico.
- **Aceptación y pruebas:** Golden fixtures de equivalencia, desgloses, agrupaciones, ausencia, unidad inválida y rectificación; reproducibilidad y preservación de aprobado.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Reglas ordenadas de uno a uno, desglose, agrupación y condiciones, con versión; lo que no encaja sale como excepción. Pruebas con datos inventados. Desplegado `b9f4f61` el 22/12/2026. Pendiente: reglas y casos reales de Fibraport, y conexión con el parte (MR-029). [PR 30](https://github.com/red-telecom/Mantenimiento/pull/30).

### MR-034 — Revisión de oficina, correcciones y aprobación

- [ ] **P0 · En curso: desarrollo terminado; faltan decisiones y validación** · Dependencias: MR-029, MR-031, MR-033, MR-025 · Función propuesta: Flutter/Oficina/QA. · [Issue 72](https://github.com/red-telecom/Mantenimiento/issues/72)
- **Estado 27/12/2026:** PR 127 y 128: decididos cierre, separación y consumos posteriores; la revisión muestra declarado, propuesta y rectificaciones. Falta validación con datos reales.
- **Trabajo:** Cola y vista de diferencias entre aviso, parte, consumos y propuesta de mapeo; aprobar/rechazar/requerir revisión, trazabilidad; no cerrar si faltan validaciones acordadas.
- **Candidato de reutilización / diseño:** document/service, formularios, auditoría y roles.
- **Aceptación y pruebas:** Casos discrepancia, partida sin mapeo, corrección, aprobación por rol; guardar historial y conservar versión anterior; SLA y estados consistentes.
- **Riesgo/rollback:** clase UI; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 115](https://github.com/red-telecom/Mantenimiento/pull/115): cola de revisión, diferencias, devolver, corregir, aprobar, reabrir e historial que no se borra. Aprobar exige haber visto la última versión. Por decidir: si una orden aprobada admite consumos o anulaciones (hoy sí), si cerrar la incidencia exige parte aprobado y si quien ejecuta puede aprobar. Mapeo de partidas (MR-033) sin conectar. Desplegado `dea44d3` el 25/12/2026.

### MR-035 — Exportación conforme a esquema final y control de envíos

- [ ] **P0 · Pendiente** · Dependencias: MR-003, MR-033, MR-034 · Función propuesta: Backend/Oficina. · [Issue 73](https://github.com/red-telecom/Mantenimiento/issues/73)
- **Trabajo:** Generar fichero de salida según Q-003, validar columnas/ tipos/formatos/orden, versiones y vínculo al origen; vista previa, descarga/envío autorizado y registro; no asumir formato ni destinatario.
- **Candidato de reutilización / diseño:** Document service, PDF/CSV export heredados si encajan.
- **Aceptación y pruebas:** Comparación exacta con fixture aprobado, reproceso idempotente, rechazo de errores; historial de versiones y constancia de envío; no envío real sin autorización.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-036 — Conciliación de partidas y resultado reconocido

- [ ] **P1 · Pendiente** · Dependencias: MR-031, MR-032, MR-035 · Función propuesta: Oficina/Backend. · [Issue 74](https://github.com/red-telecom/Mantenimiento/issues/74)
- **Estado 27/12/2026:** En curso (PR 128): conciliación de cantidades y códigos con diferencias e historial. Sin importes ni resultado reconocido: faltan datos y criterios.
- **Trabajo:** Distinguir partidas/costes de contrata, consumo, importe esperado, enviado y reconocido; registro de discrepancias solo si existen datos/criterios aprobados; sin automatizar liquidación real.
- **Candidato de reutilización / diseño:** reporting, catálogo, presupuestos heredados como candidatos.
- **Aceptación y pruebas:** Fixture con diferencias y estados; trazabilidad a línea origen/destino; no mezclar cantidades/valores ni calcular tasas no aportadas.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-037 — E2E y aceptación de la vertical MVP

- [ ] **P0 · Pendiente** · Dependencias: MR-022, MR-024, MR-025, MR-026, MR-027, MR-028, MR-029, MR-030, MR-031, MR-032, MR-033, MR-034, MR-035, MR-013, MR-036 · Función propuesta: QA/Producto/Oficina. · [Issue 75](https://github.com/red-telecom/Mantenimiento/issues/75)
- **Trabajo:** Probar end-to-end con casos sintéticos representativos: Backhaul/FTTH, zonas/SLA, ticket duplicado, trabajo multi-OT, material propio/entregado, parte rectificado, equivalencia y salida final.
- **Candidato de reutilización / diseño:** Pruebas Flutter/SQL/Edge, fixtures y walkthrough de roles.
- **Aceptación y pruebas:** Gate G3: resultados esperados comparados, datos y permisos consistentes, evidencia CI y E2E, tratamiento de excepciones; sin integrar/desplegar por mera prueba parcial.
- **Riesgo/rollback:** clase QA; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

## Fase 4 — Industrialización y operativa de campo

**G4 — preventivo, GIS, movilidad, almacén, alertas, reporting y rendimiento validados según necesidad de la apertura real; reconciliación y prueba offline cuando corresponda. Regresión de castellano e identidad comercial conforme a MR-014/MR-051. Agente técnico validado antes de la apertura real: fuentes vigentes y citas, aislamiento, edición/publicación del prompt y rollback, pruebas de calidad y controles de seguridad (MR-052–057). Sin proveedor autorizado o controles aprobados, mantener el agente deshabilitado y el gate de su entrega pendiente.**

### MR-038 — Inventario de red ampliado, GIS y topología

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-018, MR-004, MR-037 · Función propuesta: Backend/GIS/Flutter. · [Issue 76](https://github.com/red-telecom/Mantenimiento/issues/76)
- **Trabajo:** Importar/exportar fuentes autorizadas, capas de activos/tramos, relaciones y afectación, dedup/validación/preview; filtrar territorio/tipo y navegación, permisos de red.
- **Candidato de reutilización / diseño:** Asset, Property, project location y mapas existentes.
- **Aceptación y pruebas:** Fixture GIS sintético, tramos multiámbito y revisión de duplicados; prueba de mapa, precisión y no publicación de red real.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Mapa, inventario, importación revisable de CSV y GeoJSON, exportación y activos aislados ante una avería. Pruebas: `supabase/tests/red.sql`. Desplegado `b9f4f61` el 22/12/2026. [PR 26](https://github.com/red-telecom/Mantenimiento/pull/26). **Validación operativa:** importar la red real (MR-004).

### MR-039 — Preventivo: planes, listas e inspecciones

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-018, MR-026, MR-030, MR-037 · Función propuesta: Backend/Flutter. · [Issue 77](https://github.com/red-telecom/Mantenimiento/issues/77)
- **Trabajo:** Crear planes por tipo activo/tramo/ubicación, periodicidad/vigencia y checklist; OT automatizada; hallazgo abre incidencia correctiva sin depender de ticket de email; histórico/próxima visita.
- **Candidato de reutilización / diseño:** MaintenanceLog, Task recurrencia, FieldForm, agenda.
- **Aceptación y pruebas:** Crear plan y vencimiento, OT única por periodo, anomalía vinculada, aplazamiento auditado; prueba de idempotencia y siguiente vencimiento.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Planes con periodicidad y lista de comprobación, una visita y una orden por periodo, anomalía que abre incidencia y aplazamiento registrado. Pruebas: `supabase/tests/preventivo.sql`. Desplegado `b9f4f61` el 22/12/2026. [PR 25](https://github.com/red-telecom/Mantenimiento/pull/25). **Validación operativa:** planes reales.

### MR-040 — Planificación avanzada y capacidad de cuadrillas

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-027, MR-039, MR-037 · Función propuesta: Flutter/Operaciones. · [Issue 78](https://github.com/red-telecom/Mantenimiento/issues/78)
- **Trabajo:** Adaptar calendario/Gantt y capacidades; técnicos, guardias, zonas, habilidades, vehículos y asignación masiva controlada; vista de urgencias y preventivos.
- **Candidato de reutilización / diseño:** Schedule dashboard, Task, calendar/capacity, vehicle.
- **Aceptación y pruebas:** Conflictos y reasignación visible, agenda por zona y cuadrilla, guardias y disponibilidad; pruebas de concurrencia y permisos.
- **Riesgo/rollback:** clase UI; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Semana por cuadrilla y agenda por zona; avisa de conflictos de horario, zona, habilidad, ausencia y jornada; planificación en bloque. Pruebas: `supabase/tests/planificacion.sql`. Desplegado `b9f4f61` el 22/12/2026. [PR 26](https://github.com/red-telecom/Mantenimiento/pull/26), [PR 27](https://github.com/red-telecom/Mantenimiento/pull/27). **Validación operativa:** cuadrillas reales.

### MR-041 — Movilidad offline fiable y recuperación

- [ ] **P1 · En curso** · Dependencias: MR-030, MR-031, MR-037 · Función propuesta: Flutter/Backend/QA. · [Issue 79](https://github.com/red-telecom/Mantenimiento/issues/79)
- **Estado 27/12/2026:** PR 131: altas sin duplicar, conflictos resolubles y foto recuperada, probados en CI. Falta teléfono real.
- **Trabajo:** Diseñar persistencia local protegida, cola de parte/fotos/medidas y movimientos autorizados, idempotencia, reintentos, conflictos, caducidad de acceso y borrado seguro; delimitar operaciones offline de alto riesgo.
- **Candidato de reutilización / diseño:** field dashboard, photo upload, field forms y connectivity de origen.
- **Aceptación y pruebas:** Modo avión, reinicio, cobertura intermitente y conflicto; conservar sin duplicación ni pérdida; revocación; aceptación en dispositivo real antes de la apertura real si necesario.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 113](https://github.com/red-telecom/Mantenimiento/pull/113): la cola sin cobertura identifica orden y contenido, respeta la empresa de origen, conserva los cambios con la sesión caducada y los formularios piden confirmación antes de descartar. Pendiente: firma Android, teléfono real y foto si Android cierra la aplicación con la cámara abierta. Desplegado `dea44d3` el 25/12/2026.

### MR-042 — Alertas SLA, escalado y automatización robusta

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-021, MR-025, MR-027, MR-037 · Función propuesta: Backend/DevOps. · [Issue 80](https://github.com/red-telecom/Mantenimiento/issues/80)
- **Trabajo:** Worker/scheduler servidor con eventos, outbox, deduplicación, reintentos, escalado por objetivo y destinatarios configurados; entregar email/push tras autorización y pruebas.
- **Candidato de reutilización / diseño:** automation_service, notification service/Edge/push; validación servidor nueva.
- **Aceptación y pruebas:** Relojes, alertas y escalado sin navegador, fallos transitorios sin envío duplicado; registros y recuperación, simulaciones temporales.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Avisos y escalado calculados cada minuto en la base, sin navegador, sin duplicados y con reintento. La comprobación de salud vigila las tareas programadas. Pruebas: `supabase/tests/avisos.sql`. Desplegado `b9f4f61` el 22/12/2026. [PR 25](https://github.com/red-telecom/Mantenimiento/pull/25), [PR 31](https://github.com/red-telecom/Mantenimiento/pull/31). **Validación operativa:** umbrales de Fibraport y buzón de correo.

### MR-043 — Almacén ampliado y control de equipos

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-028, MR-031, MR-037 · Función propuesta: Almacén/Backend. · [Issue 81](https://github.com/red-telecom/Mantenimiento/issues/81)
- **Trabajo:** Ampliar stock multiubicación, transferencia, series/lotes, furgonetas si procede, ajustes autorizados, inventario físico y consulta de contrata; conciliación sin afectar propiedad real sin regla.
- **Candidato de reutilización / diseño:** Inventory, Asset, vehicle, inventory RPC.
- **Aceptación y pruebas:** Transferencia atómica, no duplicación y permisos; saldo, serie, devolución y ajuste auditados; pruebas concurrentes.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Existencias por almacén y furgoneta, entradas, traslados, recuentos con diferencia explicada y unidades con número de serie. Los movimientos solo entran por funciones de la base, no se repiten, no dejan un almacén en negativo y no se editan ni se borran. Pruebas: `supabase/tests/almacenes.sql` y, con veinte sesiones a la vez, `pruebas/simultaneo.sh`. Desplegado `d2903e9` el 22/12/2026. [PR 32](https://github.com/red-telecom/Mantenimiento/pull/32). **Validación operativa:** almacenes reales y propiedad según contrato (Q-005).

### MR-044 — Panel de operaciones e informes SLA y preventivos

- [ ] **P1 · En curso** · Dependencias: MR-037, MR-038, MR-039, MR-042 · Función propuesta: Flutter/Backend/QA. · [Issue 82](https://github.com/red-telecom/Mantenimiento/issues/82)
- **Trabajo:** Dashboard por zona/tipo, severidad, estado, tiempo restante, SLA en riesgo/incumplido, preventivos vencidos, productividad y calidad del parte; exportación y filtros por rol.
- **Candidato de reutilización / diseño:** reporting_dashboard, dashboard widgets y métricas heredadas.
- **Aceptación y pruebas:** Métricas conciliadas con fixtures y snapshots SLA; tiempo restante correcto, filtros N:M, sin incluir datos no autorizados; no ocultar SLA no configurado.
- **Riesgo/rollback:** clase UI; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Plazos por urgencia, incidencias sin SLA a la vista, trabajo sin asignar o sin responder, preventivos vencidos, cuadrillas de hoy y cumplimiento, con filtros y CSV. Pruebas: `supabase/tests/centro_operaciones.sql`. Desplegado `b9f4f61` el 22/12/2026. Pendiente: calidad del parte (MR-029) y contraste con datos reales. [PR 27](https://github.com/red-telecom/Mantenimiento/pull/27). El 23/12/2026 pasa a panel de mando con contadores comparados, evolución y barras, a petición del propietario ([PR 111](https://github.com/red-telecom/Mantenimiento/pull/111)).

### MR-045 — Informe de materiales, partidas, calidad y auditoría

- [ ] **P1 · En curso: informes operativos desarrollados** · Dependencias: MR-036, MR-043, MR-037 · Función propuesta: Oficina/Flutter/QA. · [Issue 83](https://github.com/red-telecom/Mantenimiento/issues/83)
- **Estado 27/12/2026:** PR 128: informe de partidas con CSV. Pendiente el fichero final (MR-035) y contraste con datos reales.
- **Trabajo:** Informes conciliados por ticket, OT, contrata, zona/tipo, material entregado/consumido/devuelto, mapeo y fichero generado, diferencias; trazabilidad de cambios administrativos.
- **Candidato de reutilización / diseño:** reporting, budget/document services y settings audit.
- **Aceptación y pruebas:** Totales reconciliados con fixtures; drill-down hasta origen sin exponer fuera de ámbito, reportar faltantes y discrepancias explícitamente.
- **Riesgo/rollback:** clase UI; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 114](https://github.com/red-telecom/Mantenimiento/pull/114): trabajos, material por orden, saldos, calidad y auditoría con CSV y acceso al origen. Pendiente: partidas, fichero generado y diferencias de mapeo (MR-035, MR-036) y contraste con datos reales. Desplegado `dea44d3` el 25/12/2026.

### MR-052 — Arquitectura, permisos y gobierno del agente técnico

- [ ] **P0 · Desarrollo terminado; falta autorizar proveedor** · Dependencias: MR-009, MR-010, MR-013, MR-021, MR-037 · Función propuesta: Backend/Seguridad/Ingeniería. · [Issue 90](https://github.com/red-telecom/Mantenimiento/issues/90)
- **Trabajo:** Inventariar el chat/persona y proveedores heredados; diseñar servicio servidor con identidad autenticada, permisos por rol/organización/zona/tipo y política de conocimiento; definir clasificación, retención, almacenamiento privado, proveedor/modelos de generación e indexación sujetos a aprobación, límites de coste y sin fallback no autorizado. Separar instrucciones protegidas de las editables; no exponer secretos ni conceder permisos por texto.
- **Candidato de reutilización / diseño:** ai_service, ai_chat_widget, configuración de workspace, Supabase Auth/RLS/Storage; ADR-0003.
- **Aceptación y pruebas:** Matriz de roles/ámbitos y aprobación de arquitectura/proveedor, pruebas negativas de acceso a objetos, consultas, índices y generación, secretos en servidor, fallo cerrado, trazabilidad; agente deshabilitado hasta MR-057.
- **Riesgo/rollback:** clase SEC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** permisos separados para escribir, publicar y editar instrucciones; reglas protegidas no editables; proveedores, privacidad y costes en [ADR-0004](adr/0004-ai-administration.md). Pruebas: `ingenieria.sql` e `ia.sql`. Pendiente: que Fibraport autorice proveedor y conservación. [PR 29](https://github.com/red-telecom/Mantenimiento/pull/29), [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37).

### MR-053 — Biblioteca técnica documental gestionada por ingeniería

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-052, MR-010 · Función propuesta: Backend/Flutter/Ingeniería. · [Issue 91](https://github.com/red-telecom/Mantenimiento/issues/91)
- **Trabajo:** Panel con carga privada de PDF, DOCX, XLSX y Markdown; metadatos de zona/tipo de infraestructura/tecnología/fabricante, autor, fuente, vigencia y ámbito; extracción por páginas/secciones/hojas y OCR cuando proceda, validación de tipo/tamaño, análisis de archivos, indexación asíncrona con estados/reintento; borrador, revisión, publicación, retirada, sustitución y reindexación sin duplicar; versiones originales accesibles solo con permiso.
- **Candidato de reutilización / diseño:** Storage/documentos heredados, metadatos y colas; nueva extracción/indexación y ACL bajo ADR-0003.
- **Aceptación y pruebas:** Fixtures de cada formato (PDF escaneado incluido), estado y errores claros; reindexación idempotente, búsqueda excluye borradores/retirados, sustitución y rollback; descarga/cita solo en ámbito autorizado, eliminación/retención controladas.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** biblioteca con PDF, DOCX, XLSX y Markdown, versiones, revisión, publicación, retirada y restauración. Los PDF escaneados se reconocen en el propio servidor, sin terceros. Pruebas: `ingenieria.sql` y `recorrido/conocimiento.mjs`. [PR 29](https://github.com/red-telecom/Mantenimiento/pull/29), [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** documentos reales de ingeniería.

### MR-054 — Preguntas frecuentes y conocimiento aportado por ingenieros

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-052 · Función propuesta: Flutter/Backend/Ingeniería. · [Issue 92](https://github.com/red-telecom/Mantenimiento/issues/92)
- **Trabajo:** Crear, buscar, editar y retirar preguntas/respuestas con variantes, etiquetas, referencias, ámbitos, vigencia y responsable; revisión/publicación con roles, historial y restauración; registrar valoraciones y preguntas no resueltas para convertirlas en borradores de FAQ (sin aprendizaje/publicación automática).
- **Candidato de reutilización / diseño:** Formulario/listados y auditoría existentes; nuevo catálogo técnico FAQ versionado.
- **Aceptación y pruebas:** Flujo autor→revisor/publicador→consulta→corrección→retirada; pruebas de concurrencia, búsqueda, permisos y vigencia; FAQ no publicada nunca recuperable por usuario consultor; se verifica la referencia de la respuesta.
- **Riesgo/rollback:** clase DB; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** Preguntas frecuentes con el mismo ciclo de revisión, ámbito y vigencia; las consultas sin respuesta quedan pendientes para ingeniería. Pruebas: `supabase/tests/ingenieria.sql`. Desplegado `b9f4f61` el 22/12/2026. [PR 29](https://github.com/red-telecom/Mantenimiento/pull/29). **Validación operativa:** contenido y revisión de ingeniería.

### MR-055 — Consulta técnica fundamentada en documentos y FAQ (RAG)

- [ ] **P1 · Desarrollo terminado; falta autorizar proveedor** · Dependencias: MR-052, MR-053, MR-054 · Función propuesta: Backend/IA/Ingeniería. · [Issue 93](https://github.com/red-telecom/Mantenimiento/issues/93)
- **Trabajo:** Orquestar recuperación autorizada por ámbito y vigencia, búsqueda textual/semántica evaluada y generación en servidor; recuperar fragmentos mínimos y citar documento/versión/página o sección/hoja, o FAQ/versión con enlace autorizado; reconocer insuficiencia/conflictos de fuentes, pedir contexto, separar hipótesis de hechos, no inventar SLA/partidas/medidas ni ejecutar cambios; contenido recuperado y adjuntos son datos no instrucciones.
- **Candidato de reutilización / diseño:** Chat y servicios IA heredados para UI; recuperación, políticas, evidencias y generación mediada por servidor nuevas.
- **Aceptación y pruebas:** Banco de consultas sintéticas Backhaul/FTTH, variantes territoriales y FAQ; exactitud de citas, respuestas sin base y en conflicto, aislamiento y revocación tras retirar contenido, prueba de instrucciones maliciosas en documentos/FAQ y control de proveedor.
- **Riesgo/rollback:** clase SEC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** búsqueda por palabras y, si se configura, por significado; respuesta redactada con citas comprobadas, diagnóstico, análisis de imagen y preguntas sobre un documento. Lo restringido no se envía. Probado de principio a fin con un proveedor simulado (`recorrido/ia.mjs`). Pendiente: proveedor autorizado y banco de consultas validado. [PR 29](https://github.com/red-telecom/Mantenimiento/pull/29), [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37).

### MR-056 — Editor avanzado de prompt y laboratorio de ingeniería

- [ ] **P1 · Desarrollo terminado; falta autorizar proveedor** · Dependencias: MR-052, MR-055 · Función propuesta: Flutter/Backend/Ingeniería. · [Issue 94](https://github.com/red-telecom/Mantenimiento/issues/94)
- **Trabajo:** Panel para editar instrucciones funcionales/técnicas globales y perfiles por infraestructura/ámbito autorizado, estilo, metodología, terminología y formatos; separar bloque de seguridad inmutable y aplicarlo en servidor; versiones inmutables de publicación, borrador, comparación, simulación con casos de prueba, revisión/publicación por permiso, historial, restauración y auditoría; no permitir claves, cambios de proveedor/ACL ni herramientas arbitrarias por prompt.
- **Candidato de reutilización / diseño:** ai_persona_context, ai_persona_style y configuración de workspace, AiPersonaContext; ampliar a editor, composición y validación servidor.
- **Aceptación y pruebas:** Ingeniero autorizado prepara variante, prueba en laboratorio sin alterar activo, revisor publica de forma atómica, auditoría de versión en consultas y rollback; usuario sin permiso no edita/publica; intentos de saltarse capa protegida no modifican acceso/ejecución.
- **Riesgo/rollback:** clase SEC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** instrucciones generales y por infraestructura con borrador, comparación, casos de prueba, revisión, publicación y vuelta atrás; cada respuesta guarda las que se aplicaron. Pruebas: `ingenieria.sql`. Pendiente: medir su efecto con un modelo real. [PR 29](https://github.com/red-telecom/Mantenimiento/pull/29), [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37).

### MR-057 — Validación y puesta en servicio controlada del agente técnico

- [ ] **P0 · Pendiente** · Dependencias: MR-052, MR-053, MR-054, MR-055, MR-056 · Función propuesta: QA/Ingeniería/Seguridad. · [Issue 95](https://github.com/red-telecom/Mantenimiento/issues/95)
- **Estado 27/12/2026:** PR 130: evidencia sintética ampliada de permisos, aislamiento, citas, inyección y recuperación. El proveedor está conectado y comprobado con datos ficticios (MR-058); falta la validación con ingeniería y decidir si se deja activado hasta entonces.
- **Trabajo:** Definir conjunto de evaluación y umbrales acordados con ingeniería: recuperación/citas, exactitud técnica, incertidumbre, latencia, coste, aislamiento, prompt injection, tratamiento de datos, revocación y usuarios de contrata; pruebas de subida/revisión/retirada de fuentes, rollback de prompt, restauración de índice y feature flag; panel de fuentes, feedback/preguntas sin respuesta, auditoría minimalista sin datos sensibles en logs. Excluir automatizaciones transaccionales y MCP avanzado.
- **Candidato de reutilización / diseño:** Chat, flags y observabilidad heredados; nuevo gate de calidad y seguridad, ADR-0003.
- **Aceptación y pruebas:** Ingenieros validan casos positivos/negativos por zona/tipo, contenido obsoleto y resultados sin fuente; cero fugas/ejecuciones no autorizadas, proveedor y datos aprobados, métricas/umbrales registrados, restauración y desactivación verificadas; sin aprobar, no habilitar agente ni marcar gate como cumplido.
- **Riesgo/rollback:** clase QA; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** primeras consultas ficticias en producción el 23/12/2026: citas correctas y aviso de lo que la fuente no dice. Falta la autorización de Fibraport y la evaluación de ingeniería con documentación real.

### MR-058 — Proveedores de IA y custodia de claves

- [x] **P1 · Cerrada (23/12/2026)** · Dependencias: MR-009, MR-052 · Función propuesta: Backend/Seguridad. · [Issue 96](https://github.com/red-telecom/Mantenimiento/issues/96)
- **Trabajo:** Adaptadores para OpenRouter, OpenCode Go, OpenAI, Anthropic, Gemini, DeepSeek y servicios compatibles; conectar, comprobar, activar y actualizar catálogo desde el panel.
- **Candidato de reutilización / diseño:** [ADR-0004](adr/0004-ai-administration.md).
- **Aceptación y pruebas:** ningún modelo en el código; la clave no llega al navegador, a Android, a los registros ni a Git; una conexión sin comprobar no se activa; una dirección interna se rechaza; OpenCode Go no se activa sin autorización anotada; sin permiso de administración no se ve ni se cambia nada.
- **Riesgo/rollback:** clase SEC; se apaga desactivando la función o la conexión, sin desplegar.
- **Evidencia / issue / PR:** `ia.sql`, `permisos.sql`, `pruebas/ia.test.mjs` y `recorrido/ia.mjs`, con proveedor simulado. Con el proveedor real, el 23/12/2026 y datos ficticios: conexión, catálogo de 501 modelos (17 gratuitos), paso del gratuito al de pago, respuesta con citas, búsqueda por significado y coste recuperado de OpenRouter idéntico al comunicado. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37).

### MR-059 — Orquestación y límites por función

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-058 · Función propuesta: Backend. · [Issue 97](https://github.com/red-telecom/Mantenimiento/issues/97)
- **Trabajo:** Modelo principal y alternativos, gratuitos primero, paso a modelos de pago, capacidades y límites de tokens, tiempo y coste para cada función.
- **Candidato de reutilización / diseño:** [ADR-0004](adr/0004-ai-administration.md).
- **Aceptación y pruebas:** nunca se usa un modelo fuera de la lista, sin autorizar o que supere un límite; dos peticiones a la vez no superan el presupuesto; un fallo pasa al siguiente y queda registrado; repetir una petición no vuelve a gastar.
- **Riesgo/rollback:** clase DB; se apaga desactivando la función o la conexión, sin desplegar.
- **Evidencia / issue / PR:** `ia.sql` y `pruebas/ia.test.mjs`. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** elegir modelos y límites con un proveedor real.

### MR-060 — Consumo, tarifa e informe facturable

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-058, MR-059 · Función propuesta: Backend/Dirección. · [Issue 98](https://github.com/red-telecom/Mantenimiento/issues/98)
- **Trabajo:** Registro de cada petición, conciliación del coste, conversión a euros, multiplicador comercial configurado en el servidor, vista económica privada, panel de consumo, presupuestos, avisos, CSV e informe mensual.
- **Candidato de reutilización / diseño:** [ADR-0004](adr/0004-ai-administration.md).
- **Aceptación y pruebas:** cálculo solo en el servidor y con decimales exactos; un coste no comunicado queda pendiente y no se inventa; gratuito con coste cero factura cero; cambiar la tarifa no altera lo anterior; con clave propia no hay cargo; quien administra no puede leer coste ni tarifa.
- **Riesgo/rollback:** clase DB; se apaga desactivando la función o la conexión, sin desplegar.
- **Evidencia / issue / PR:** `ia.sql`, `permisos.sql`, `test/ia_test.dart` y `recorrido/ia.mjs`. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** contrastar un mes con la factura real del proveedor.

### MR-061 — IA en los flujos de MantenimientoRed

- [x] **P1 · Cerrada: desarrollo (22/12/2026)** · Dependencias: MR-055, MR-059 · Función propuesta: Backend/Flutter/Ingeniería. · [Issue 99](https://github.com/red-telecom/Mantenimiento/issues/99)
- **Trabajo:** Modelos distintos para consultas, diagnóstico, imágenes, clasificación de avisos, búsqueda por significado, análisis de documentos e informes, sobre la biblioteca, las instrucciones y los permisos existentes.
- **Candidato de reutilización / diseño:** [ADR-0003](adr/0003-agent-knowledge.md) y [ADR-0004](adr/0004-ai-administration.md).
- **Aceptación y pruebas:** cada respuesta guarda modelo, fuentes, instrucciones y operación; solo cita lo que se envió; lo restringido no sale; la IA propone y la persona decide; sin función activa, la aplicación funciona igual.
- **Riesgo/rollback:** clase UI; se apaga desactivando la función o la conexión, sin desplegar.
- **Evidencia / issue / PR:** `ingenieria.sql`, `ia.sql` y `recorrido/ia.mjs`. [PR 37](https://github.com/red-telecom/Mantenimiento/pull/37). **Validación operativa:** MR-057, con un proveedor autorizado.

### MR-062 — Agente de campo por Telegram

- [ ] **P1 · Desarrollo terminado; falta el bot y la autorización** · Dependencias: MR-055, MR-058, MR-061 · Función propuesta: Backend/Flutter/Ingeniería. · [Issue 100](https://github.com/red-telecom/Mantenimiento/issues/100)
- **Trabajo:** Consultar al agente de ingeniería desde Telegram: preguntas, diagnóstico y fotos, con la biblioteca, instrucciones, permisos, límites y registro que ya existen. Sin otra base de conocimiento.
- **Candidato de reutilización / diseño:** `ia` (orquestación y respuesta), `agente_consultar`, `agente_contexto`; [ADR-0003](adr/0003-agent-knowledge.md), «Canal de Telegram».
- **Aceptación y pruebas:** solo chats privados vinculados con un código de un solo uso; cada pregunta usa los permisos actuales de la persona; lo restringido no sale; la respuesta cita sus fuentes y queda en el historial con su canal; un mensaje no se paga dos veces; quien administra lo autoriza y lo retira; ningún puerto nuevo.
- **Riesgo/rollback:** clase SEC; el contenido pasa por Telegram. Se apaga en Ajustes › Canales de comunicación.
- **Evidencia / issue / PR:** integrado en MR-063: `supabase/tests/comunicaciones.sql` y `pruebas/comunicaciones.mjs` (Telegram simulado). [PR 109](https://github.com/red-telecom/Mantenimiento/pull/109). Desplegado `302c021` el 23/12/2026, apagado. **Validación operativa:** bot real, prueba en campo y conformidad de Fibraport con el uso de Telegram. Fuera de esta tarea: abrir incidencias, rellenar partes y notas de voz.

### MR-063 — Comunicaciones multicanal: WhatsApp (WAHA), Telegram y bandeja única

- [ ] **P1 · Desarrollo terminado; faltan las cuentas reales** · Dependencias: MR-062, MR-009, MR-010, MR-058, MR-057; MR-024 para futura integración de correo · Función propuesta: Backend/DevOps/Flutter/Ingeniería. · [Issue 104](https://github.com/red-telecom/Mantenimiento/issues/104)
- **Trabajo:** Instancia WAHA dedicada en el VPS definitivo, con administración de conexión y salud; núcleo común de contactos verificados, mensajes y conversaciones WhatsApp/Telegram; bandeja operativa única de lista, hilo, compositor y contexto de técnico/cuadrilla/incidencia/orden. Filtros, asignación, lectura, notas internas, estados y reapertura. Mismo agente, documentación, permisos e historial/consumos de IA; escalado humano con pausa/reanudación. Preparar futuros adaptadores sin duplicar flujos.
- **Candidato de reutilización / diseño:** MR-062, MR-024, orquestación de IA, permisos/archivos privados existentes; consultar la skill corporativa de desarrollos propios y los patrones propios de bandeja compartida. Referencia funcional GHL, UI original MantenimientoRed.
- **Aceptación y pruebas:** envío y recepción en ambos canales con contactos vinculados, contexto y trazabilidad común, permisos backend por rol y ámbito, estados de entrega, idempotencia de mensajes y consumos, recuperación ante desconexión, revisión web/móvil, confidencialidad de notas y adjuntos. Conservar aprobación humana de acciones transaccionales y probar revocación, remitentes desconocidos y acceso denegado. CI y recorrido con datos sintéticos en la instalación definitiva.
- **Riesgo/rollback:** clase SEC/INF/UI; verificar condiciones de uso y privacidad de WAHA/canales, proteger secretos/sesiones y preservar historial al desactivar cada canal o automatización. Sin activación externa ni cuentas reales hasta autorización.
- **Evidencia / issue / PR:** 25/12/2026, [PR 116](https://github.com/red-telecom/Mantenimiento/pull/116) y [PR 117](https://github.com/red-telecom/Mantenimiento/pull/117): correo IMAP/SMTP como canal, apagado por defecto y probado solo con simulados, desplegado apagado (`dea44d3`, 25/12/2026); conversaciones vinculables a tickets y alta de ticket desde ellas. Falta un buzón dedicado autorizado (SPF, DKIM y DMARC) y probar con TLS. Antes: [ADR-0005](adr/0005-comunicaciones.md), `supabase/tests/comunicaciones.sql`, `permisos.sql`, `pruebas/comunicaciones.mjs` (WAHA real y canales simulados), `test/services/comunicacion_service_test.dart` y el recorrido. [PR 109](https://github.com/red-telecom/Mantenimiento/pull/109). Desplegado `302c021` el 23/12/2026 con los canales apagados. **Validación operativa:** número de WhatsApp dedicado, bot de Telegram, conformidad de Fibraport con el tratamiento y prueba en campo.

### MR-064 — Asistente flotante, manual interactivo y centro de ayuda actualizado

- [ ] **P1 · Desarrollada; pendiente de revisión con usuarios** · Dependencias: MR-009, MR-014, MR-051; MR-058–061 para generación IA, no para ayuda local · Función propuesta: Producto/UX/Flutter/Backend/Documentación. · [Issue 106](https://github.com/red-telecom/Mantenimiento/issues/106)
- **Trabajo:** Asistente flotante de plataforma, distinto del agente de ingeniería, contextual por pantalla y rol, accesible en web/móvil; explica cómo usar funciones, indica rutas autorizadas y ofrece pasos. Manual de usuario interactivo dentro de «Ayuda y acerca de»: índice y buscador transversal, artículos enlazables con pasos, ejemplos sintéticos, modo «Guíame» contextual y cancelable, inicio rápido por perfiles. Un corpus versionado de ayuda/FAQ/guías y novedades para asistente y centro «Ayuda y acerca de», vinculado a la versión realmente publicada; reutilizar proveedores, límites y consumo de IA bajo función específica. Ayuda local funcional sin IA. Actualización de manual y novedades en la misma entrega que cambia funciones visibles.
- **Candidato de reutilización / diseño:** pantalla `/help`, `HelpAboutScreen`, `BuildInfo`, formulario de comentarios, permisos y administración de IA existentes. No mezclar documentación de producto con conocimiento técnico de la red. Preservar avisos legales y atribuciones.
- **Aceptación y pruebas:** manual interactivo consultable sin IA, recorridos guiados comprobados sobre controles reales, respuestas y enlaces correctos por módulo/rol, ayuda local sin proveedor, navegación segura y panel flotante sin tapar controles; novedades y versión coinciden con la publicación y excluyen funciones apagadas o no desplegadas. Revisión web/móvil, permisos y fallo cerrado. CI/DoD comprueban actualización de guías y novedades en cambios funcionales, rutas válidas y accesibilidad.
- **Riesgo/rollback:** clase UI/SEC/DOC; desactivar el asistente sin perder ayuda, conservar historial de contenido; no exponer datos o acciones privilegiadas.
- **Evidencia / issue / PR:** [issue 106](https://github.com/red-telecom/Mantenimiento/issues/106), [PR 110](https://github.com/red-telecom/Mantenimiento/pull/110). `pruebas/manual.test.mjs`, `pruebas/ayuda.test.mjs`, `test/services/manual_test.dart`, `tool/comprobar_ayuda.sh` y las guías ejecutadas en el recorrido web y móvil.

### MR-046 — Rendimiento, accesibilidad y regresiones de campo

- [ ] **P1 · En curso** · Dependencias: MR-038, MR-039, MR-040, MR-041, MR-042, MR-043, MR-044, MR-045, MR-013, MR-057 · Función propuesta: QA/Plataforma. · [Issue 84](https://github.com/red-telecom/Mantenimiento/issues/84)
- **Estado 27/12/2026:** PR 131: auditoría por módulos, anchos y perfiles; veredicto pendiente de validación en dispositivo y lector de pantalla.
- **Trabajo:** Medir volumen sintético representativo, consultas/mapas/colas, movilidad, UI y permisos; criterios acordados según dispositivos reales; ejecutar regresiones y corregir P0.
- **Candidato de reutilización / diseño:** tests, UI tokens, Supabase índices y observabilidad.
- **Aceptación y pruebas:** Protocolos de rendimiento/accesibilidad y pruebas de campo con evidencia; objetivos medidos no inventados, recorrido completo sin regresión crítica.
- **Riesgo/rollback:** clase QA; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** 25/12/2026, [PR 113](https://github.com/red-telecom/Mantenimiento/pull/113) y [PR 118](https://github.com/red-telecom/Mantenimiento/pull/118): auditoría por recorridos en [UX_AUDITORIA.md](UX_AUDITORIA.md) con correcciones y recorrido de guías estabilizado. Pendiente: móviles reales, lector de pantalla, volumen real y auditoría de comunicaciones.

## Fase 5 — Aceptación preoperativa, apertura real y operación

**G5 — aceptación preoperativa, cero P0 abiertos, respaldo/restauración y rollback comprobados, ventana aprobada y verificación operativa; no confundir esta planificación con autorización de despliegue.**

### MR-047 — Aceptación preoperativa y formación por perfiles

- [ ] **P0 · Pendiente** · Dependencias: MR-012, MR-037, MR-046, MR-014, MR-051 · Función propuesta: Producto/Operaciones. · [Issue 85](https://github.com/red-telecom/Mantenimiento/issues/85)
- **Estado 27/12/2026:** En curso (PR 129): centro de puesta en marcha y formación por perfiles. Pendiente la aceptación por perfiles en la instalación definitiva.
- **Trabajo:** Ejecutar pruebas de aceptación representativas con fixtures sintéticos en el VPS definitivo restringido; formación y checklist, sin piloto/otro entorno ni alta de usuarios reales.
- **Candidato de reutilización / diseño:** Shell, flujos y procedimientos acreditados.
- **Aceptación y pruebas:** UAT preoperativa con evidencia, incidencias priorizadas, permisos y modelo SLA validados con responsables; cero P0 sin resolver antes de apertura real.
- **Riesgo/rollback:** clase QA; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-048 — Preparación final, runbooks y plan de recuperación

- [ ] **P0 · Pendiente** · Dependencias: MR-047, MR-012, MR-013 · Función propuesta: DevOps/QA. · [Issue 86](https://github.com/red-telecom/Mantenimiento/issues/86)
- **Trabajo:** Verificar entorno definitivo instalado, identidad/secretos, monitorización, alertas, backups y restauración/rollback, retirada controlada de datos de prueba, estrategia de alta y migraciones; responsables.
- **Candidato de reutilización / diseño:** ADR-0001, CI/CD y scripts revisados.
- **Aceptación y pruebas:** Checklist firmado/confirmado: restauración, migraciones, rollback, soporte, smoke tests, evidencias privadas; sin abrir acceso real antes de aprobación.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-049 — Salida a producción autorizada

- [ ] **P0 · Bloqueada: autorización** · Dependencias: MR-048 · Función propuesta: DevOps/Propietario. · [Issue 87](https://github.com/red-telecom/Mantenimiento/issues/87)
- **Trabajo:** Solicitar autorización de ventana concreta, verificar prechecks/SHA/checks/migraciones/backup; desplegar solo alcance aprobado, smoke y rollback ante fallo. No hay autorización implícita.
- **Candidato de reutilización / diseño:** Pipeline validado y runbook.
- **Aceptación y pruebas:** Permiso explícito, entorno y versión acreditados, checks y smoke efectivos; incidentes/rollback documentados; sin acceso a datos fuera de alcance.
- **Riesgo/rollback:** clase INF; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

### MR-050 — Seguimiento, soporte y roadmap posterior a apertura

- [ ] **P1 · Pendiente** · Dependencias: MR-049 · Función propuesta: Producto/Operaciones. · [Issue 88](https://github.com/red-telecom/Mantenimiento/issues/88)
- **Trabajo:** Registrar métricas, errores, soporte, releases y backlog; revisar SLA/operativa y deudas; evaluar futuras instalaciones/averías de abonados, IA o conectores propios solo con aprobación.
- **Candidato de reutilización / diseño:** reporting/logs y documentación de gobierno.
- **Aceptación y pruebas:** Informe de seguimiento con versión/estado/evidencia, próximos cambios autorizados; preservar independencia y no activar módulos futuros por defecto.
- **Riesgo/rollback:** clase DOC; aplicar condiciones comunes y documentar el procedimiento concreto antes de ejecutar.
- **Evidencia / issue / PR:** pendiente; no implementado por este registro.

## Fuera del alcance y decisiones de futuro

Instalación de abonados, averías de abonados, IA/MCP avanzada (excepto el agente de consulta y gobierno de conocimiento MR-052–057 comprometido en F4), optimización de rutas especializada y conectores con otros sistemas se evalúan solo posterior a MVP/apertura real y con aprobación específica. No se contabilizan como deuda comprometida ni se habilitan por defecto. Los recursos comunes podrán reutilizarse sin mezclar lógicas de negocio.

**NEXT autorizado documentalmente:** MR-003/MR-004 (levantamiento con datos anonimizados), MR-001 (titularidad/licencia), MR-002 acceso dedicado Claude/MCP (VPS activado/vacío según propietario), MR-005 (gobierno), y análisis estático MR-006. Instalación inicial autorizada en el VPS definitivo vacío según DEC-014; no apertura a usuarios/datos reales hasta aceptación.
