# MantenimientoRed / Fibraport — DOCUMENTO MAESTRO (BLUEPRINT)

**Versión:** 0.6.0 documental · **Actualizado:** 2026-12-27  
**Estado:** INICIO / NO APTO PARA PRODUCCIÓN  
**Repositorio:** [red-telecom/Mantenimiento](https://github.com/red-telecom/Mantenimiento) · Rama de referencia: `main`

Este es el documento maestro y punto de entrada obligatorio para cualquier cambio del proyecto. Resume el estado real, las decisiones vigentes y el próximo hito; los detalles estables se desarrollan en los documentos enlazados. El historial Git acredita las revisiones, no acredita por sí solo un despliegue.

## 1. Misión y límites

Construir una plataforma interna y autónoma para gestionar el mantenimiento de infraestructura de fibra de Fibraport, desde la recepción de una incidencia o trabajo preventivo hasta la entrega del fichero final validado, con control operativo de subcontratas, materiales, ejecución, evidencias y partidas.

**Decisiones confirmadas por el propietario el 16/12/2026:**
- Uso interno de Fibraport. No se plantea comercializar un SaaS multiempresa.
- Núcleo inicial: mantenimiento preventivo y correctivo de infraestructura de red, Backhaul y FTTH.
- Identidad comercial y nombre visible definitivo: **MantenimientoRed**, sin espacio. Castellano integral (es-ES) y sustitución de la marca comercial heredada en toda superficie habilitada, sin suprimir ni ocultar la licencia, copyright, atribución, avisos legales exigidos o aviso de modificación. MR-014/MR-051 son P0.
- Zonas administrativas y operativas parametrizables; asignación N:M de infraestructura a zona y varias políticas SLA por combinación, gestionadas desde configuración. Sin plazos ni catálogos hardcoded.
- Fibraport es una empresa independiente. No integrar por defecto Dealer, Vicestream, Helpdesk, Tarmio ni otras aplicaciones de Red Telecom. Identidad, datos, comunicaciones e infraestructura propias.
- No se descarta ampliar en el futuro a instalaciones y averías de abonados, pero cada módulo deberá tener ciclo de vida, dominio y reglas propios. Fuera del MVP.
- Se ha adquirido `mantenimientored.es`; VPS activado y vacío según confirmación del propietario el 22/12/2026. Acceso verificado el 22/12/2026.

**Principio funcional:** adaptar lo útil de FieldFleet; evitar tanto la reescritura indiscriminada como el producto genérico lleno de pantallas ajenas al proceso real. Usabilidad de operaciones de campo, en español, primero.

**Decisión vigente DEC-014 (22/12/2026):** Carlos confirma VPS activado, vacío, uso y operación internos de Fibraport. Se autoriza la instalación inicial directamente en el VPS definitivo en estado preoperativo, sin otro entorno de laboratorio/staging/preproducción ni piloto separado. CI y pruebas sintéticas en la instalación definitiva, acceso restringido y verificación de restauración siguen siendo obligatorios. No habilitar usuarios ni datos reales hasta la aceptación final «listo para producir». Claude Code preparará el acceso SSH/MCP dedicado; todavía no está verificado. No se autoriza por inferencia acceder a otros servidores, adquirir servicios, transferir datos ni modificar infraestructura ajena.

**Decisión vigente DEC-017 (23/12/2026):** Carlos autoriza que la aplicación se pueda abrir desde cualquier ubicación, con límite de intentos de acceso. Sustituye a la restricción por red de DEC-014 solo para la web y su API: el registro público sigue cerrado, la administración del servidor no cambia y siguen sin habilitarse usuarios ni datos reales hasta la aceptación final.

## 2. Estado real — 27/12/2026

| Área | Estado y evidencia |
|---|---|
| Base de código | Fork de FieldFleet (TaskFleet); auditoría estática inicial sobre commit `c2573d2756227a8a1c9f7e518a2ca8e6bd8037b0`. La revisión identificó Flutter/Dart, Supabase/PostgreSQL, módulos de órdenes, planificación, inventario, formularios, evidencias y roles. |
| Adaptación Fibraport | En curso. Implementados zonas, infraestructura, SLA configurable, tickets con adjuntos, incidencias, órdenes de trabajo, cuadrillas, asignación con respuesta, material y almacenes, avisos de SLA, preventivo, mapa de red, planificación, centro de operaciones, trabajo sin cobertura, biblioteca de ingeniería, catálogos de partidas y administración de inteligencia artificial. Retirados los módulos heredados ajenos. El 25/12/2026 se integraron el alta de avisos desde correo, el parte interno versionado, la revisión de oficina, los consumos por orden, los informes y el canal de correo (apagado). El 27/12/2026 se integraron el cierre con parte aprobado y separación de funciones, la conciliación de partidas, el centro de puesta en marcha, la formación por perfiles y la deuda de UX. Faltan el importador del parte de contrata, las reglas reales de partidas y el fichero final, que dependen de las muestras de MR-003. |
| Infraestructura | VPS definitivo verificado e instalado el 22/12/2026: Ubuntu 26.04, Supabase autohospedado 0.8.7, Caddy con TLS. Procedimiento en `deployment/mantenimientored/`. |
| Despliegue | Backend y aplicación web en marcha y accesibles desde cualquier ubicación con cuenta (DEC-017). Solo existe la cuenta de administración, sin datos reales. Lo integrado el 25/12/2026 (PR 113 a 118) se desplegó el 25/12/2026 (`dea44d3`) con autorización del propietario, tras copia y restauración verificada; los canales siguen sin activar. Lo integrado el 26 y 27/12/2026 (PR 127 a 131) se despliega con la misma autorización del propietario; ver CHANGELOG. |
| Seguridad y QA | CI con instalación limpia, permisos por rol, archivos privados, restauración y recorrido con sesión iniciada. Pendientes: VPN propia, copia externa y credenciales SMTP. |
| Producto | Levantamiento inicial realizado; pendientes los ficheros, catálogos y procedimientos reales para validar reglas y aceptación con Fibraport. |
| Licencia | Elastic License 2.0 heredada. Uso y operación internos de Fibraport confirmados el 22/12/2026; no ofrecer servicio alojado/gestionado a terceros. MR-001: perímetro confirmado; preservar obligaciones de ELv2 en cada entrega. Preservar licencia, atribución y aviso de modificaciones. |

La auditoría inicial fue estática, no una prueba de vulnerabilidad ni de funcionamiento. Desde esta fecha el estado se actualizará a partir de evidencia: commit, CI, entorno, migraciones, prueba realizada y resultado.

## 3. Modelo operativo esencial

`Entrega previa de material → recepción del ticket externo → clasificación/contraste → asignación a subcontrata/cuadrilla → ejecución y parte real → recepción/revisión de oficina → mapeo de partidas → generación y entrega del fichero final → conciliación/cierre`

**Claves del proceso comunicadas por el propietario:**
- Cada ticket de entrada recibido por email trae un identificador externo obligatorio.
- La información inicial del ticket no siempre coincide con el trabajo que se encuentra o se ejecuta en campo; conservar el original y la realidad documentada por separado.
- La subcontrata recibe la asignación y devuelve un fichero con el esquema facilitado; puede consumir materiales propios o entregados por Fibraport.
- La oficina genera el fichero de entrega empleando el esquema exigido por quien remunera el trabajo.
- Las partidas de subcontrata y las partidas retribuidas a Fibraport no tienen necesariamente correspondencia 1:1: son catálogos distintos y requieren transformación y validación.

El modelo de entidades, reglas propuestas, excepciones y preguntas pendientes se conserva en [la base de conocimiento](docs/KNOWLEDGE_BASE_001.md). No inventar el formato ni las tarifas reales.

## 4. Producto objetivo y arquitectura

| Dominio | Alcance objetivo |
|---|---|
| Operaciones | Bandeja de entrada, tickets, incidencias, SLA parametrizables y reloj servidor, cola de revisión y trazabilidad. |
| Red y activos | Zonas, infraestructura Backhaul/FTTH y otras tipologías editables, activos/tramos, asignaciones N:M, mantenimiento preventivo/correctivo y cartografía. |
| Órdenes de trabajo | Una incidencia puede tener varias OT; planificación, asignación, cuadrillas/contratas, ejecución y revisión. |
| Materiales | Entrega previa, existencias, procedencia propia/contrata, consumo, devolución, conciliación por trabajo. |
| Configuración | Zonas, tipos de infraestructura/activo, asignaciones, contratos si se confirman, severidades, SLA versionados, calendarios y permisos. |
| Partidas y liquidación | Catálogos independientes, reglas de mapeo versionadas, validación y exportación. No confundir coste de subcontrata e ingreso reconocido por destinatario. |
| Técnico y contrata | Acceso limitado a trabajos asignados, evidencias, formularios, mediciones, borradores y sincronización. |
| Agente de ingeniería | Base técnica gestionada por ingenieros mediante documentos y FAQ; instrucciones con versiones, respuestas con fuentes citadas y control de acceso, sin acciones transaccionales. Gate F4 (MR-052–057); [ADR-0003](docs/adr/0003-agent-knowledge.md). |
| Inteligencia artificial | Varios proveedores con OpenRouter como principal, modelos y límites por función, consumo e importe facturable, y vista económica reservada a quien presta el servicio. Ningún proveedor conectado hasta que se autorice (MR-058–061); [ADR-0004](docs/adr/0004-ai-administration.md). |
| Comunicaciones multicanal | WhatsApp (WAHA propio) y Telegram en una sola bandeja, con el agente de ingeniería y las personas en la misma conversación. Canales apagados hasta vincular cuentas reales (MR-062, MR-063, [ADR-0005](docs/adr/0005-comunicaciones.md)). |
| Asistente de plataforma y ayuda | Desarrollado: manual versionado con la aplicación, búsqueda local, guías paso a paso sobre los controles reales, novedades por versión y botón de ayuda en todas las pantallas. El asistente con IA es una función aparte del agente de ingeniería y se apaga sin perder el manual (MR-064, [issue 106](https://github.com/red-telecom/Mantenimiento/issues/106)). |
| Oficina y reporting | Aprobación, correcciones auditables, exportación, conciliación y cuadros de mando. |

Reutilizar los modelos y servicios heredados cuando encajen; los flujos que no encajan deben adaptarse con dominio y UX propios. Instalaciones/averías de abonados serán módulos diferenciados si se aprueban.

**Stack:** Flutter/Dart (web y dispositivos de campo según validación), Supabase autohospedado (PostgreSQL, Auth, REST, Storage, Realtime y Edge Functions), Docker/Compose, Caddy/TLS, NetBird para administración, backups externos cifrados y CI/CD GitHub Actions. Instalar en el VPS definitivo preoperativo; ejecutar CI y pruebas sintéticas con acceso restringido antes de apertura. No crear un staging separado (DEC-014). No acoplarse a aplicaciones externas por defecto. Decisión detallada: [ADR-0001](docs/adr/0001-infrastructure.md).

## 5. Gobierno, calidad y seguridad

- El repositorio es público y source-available. No incorporar datos reales de personas, clientes, contratas, red, tarifas, credenciales, vulnerabilidades explotables, infraestructura privada ni expedientes operativos. Usar ejemplos sintéticos y custodiar evidencia restringida en un entorno autorizado no público.
- El acceso se limita por rol, organización/ámbito y trabajo asignado; probar autorización en servidor, RLS, RPC, Storage y funciones, no solo ocultación de botones.
- Migraciones versionadas, pruebas de actualización desde versión anterior y base vacía, validación previa, backup y rollback. No ejecutar el ejemplo de despliegue heredado sin revisión.
- UI ordenada y coherente con la tarea, navegación por rol, formularios explícitos, mensajes útiles, español y pruebas reales de campo.
- Toda entrega mantiene alcance, evidencia, criterios de aceptación, riesgos y estado. No declarar terminado por un commit aislado, código generado, una revisión visual o pruebas parciales.
- Normas para agentes y actualización: [AGENTS.md](AGENTS.md) y [contrato de conocimiento persistente](docs/KNOWLEDGE_BASE_PROJECT_INSTRUCTIONS.md).

## 6. Documentación canónica

| Documento | Finalidad |
|---|---|
| [BLUEPRINT.md](BLUEPRINT.md) | Documento maestro, contexto de arranque, estado y decisiones de dirección. |
| [docs/KNOWLEDGE_BASE_001.md](docs/KNOWLEDGE_BASE_001.md) | Base persistente de procesos, decisiones y conocimiento técnico-funcional. |
| [docs/KNOWLEDGE_BASE_PROJECT_INSTRUCTIONS.md](docs/KNOWLEDGE_BASE_PROJECT_INSTRUCTIONS.md) | Protocolo para mantener la base, documentación, backlog y evidencia. |
| [roadmap.md](roadmap.md) | Seis fases del plan integral, dependencias y gates de aceptación. |
| [docs/BACKLOG.md](docs/BACKLOG.md) | 64 tareas canónicas MR-001 a MR-064, prioridad, dependencias, aceptación/pruebas y estado; cada una enlaza su issue de GitHub. |
| [docs/PROJECT_MASTER.md](docs/PROJECT_MASTER.md) | Especificación complementaria del modelo territorial, infraestructura y SLA; BLUEPRINT es punto de entrada maestro. |
| [docs/adr/0002-territorial-sla.md](docs/adr/0002-territorial-sla.md) | Decisión de parametrización territorial/SLA y diseño propuesto. |
| [docs/adr/0003-agent-knowledge.md](docs/adr/0003-agent-knowledge.md) | Requisito de conocimiento editable por ingeniería y propuesta de gobierno, recuperación y configuración de prompt. |
| [docs/adr/0004-ai-administration.md](docs/adr/0004-ai-administration.md) | Proveedores, límites, costes, tarifa y privacidad de la inteligencia artificial. |
| [docs/REUTILIZACION.md](docs/REUTILIZACION.md) | Qué se reutiliza, adapta, añade o retira de FieldFleet. |
| [docs/OPERACION.md](docs/OPERACION.md) | Operación del servidor: cuentas, copias, correo, IA y salud. |
| [CHANGELOG.md](CHANGELOG.md) | Historial de cambios relevantes y estado de validación. |
| [docs/adr/0001-infrastructure.md](docs/adr/0001-infrastructure.md) | Infraestructura y dominio. |
| [AGENTS.md](AGENTS.md) | Contrato de trabajo de agentes; incluye normas heredadas. |
| [README.md](README.md) y [LICENSE](LICENSE) | Documentación, procedencia y licencia del upstream. |

El detalle de auditoría de seguridad y documentos comerciales/operativos reales no pertenece al fork público. La base canónica en Git contiene solo información apta para publicación.

## 7. Plan de ejecución y NEXT — próximo hito

Plan integral versionado en [roadmap](roadmap.md), con 64 tareas en [BACKLOG](docs/BACKLOG.md). **estado de cada una en el backlog**; 39 P0 de entregas/gates y 25 P1. Cada tarea tiene su issue: no confundir MR con el número de issue. Secuencia: F0 fundamentos → F1 base segura → F2 configuración territorial/SLA → F3 vertical ticket–parte–material–mapeo–salida → F4 operativa avanzada, preventivo y agente técnico → F5 aceptación preoperativa y apertura real autorizada.

1. MR-003 y MR-004: muestras anonimizadas del aviso, el parte de contrata, el fichero final, los catálogos, el inventario, las zonas y los SLA. Ningún ejemplo real en Git público.
2. Con ellas: importador del parte de contrata, mapeo de partidas, fichero final y conciliación (MR-029, MR-033, MR-035 a MR-037).
   Decisiones pendientes del propietario: si una orden aprobada admite cambios de material; si cerrar una incidencia exige parte aprobado; si quien ejecuta puede aprobar.
3. Conectar y autorizar un proveedor de IA (MR-058) y validar el agente con ingeniería (MR-057).
4. Copia externa, buzón de correo, VPN y protección de rama, cuando el propietario los autorice (MR-005, MR-011, MR-012).
5. Aceptación por perfiles y apertura autorizada (MR-047 a MR-049).

**Estado de cierre:** NO CERRADO. Plataforma con configuración territorial, SLA, incidencias, órdenes, cuadrillas, material, preventivo, red, planificación, trabajo sin cobertura, biblioteca de ingeniería e inteligencia artificial conectada a OpenRouter y probada solo con datos ficticios; además de avisos, parte interno, revisión, consumos e informes, integrados y desplegados; próximo paso: recibir los ficheros de muestra Q-002 a Q-004. No apto para datos reales.
