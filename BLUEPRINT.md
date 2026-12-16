# MANTENIMIENTO RED / FIBRAPORT — DOCUMENTO MAESTRO (BLUEPRINT)

**Versión:** 0.1.0 documental · **Actualizado:** 2026-12-16  
**Estado:** INICIO / NO APTO PARA PRODUCCIÓN  
**Repositorio:** [red-telecom/Mantenimiento](https://github.com/red-telecom/Mantenimiento) · Rama de referencia: `main`

Este es el documento maestro y punto de entrada obligatorio para cualquier cambio del proyecto. Resume el estado real, las decisiones vigentes y el próximo hito; los detalles estables se desarrollan en los documentos enlazados. El historial Git acredita las revisiones, no acredita por sí solo un despliegue.

## 1. Misión y límites

Construir una plataforma interna y autónoma para gestionar el mantenimiento de infraestructura de fibra de Fibraport, desde la recepción de una incidencia o trabajo preventivo hasta la entrega del fichero final validado, con control operativo de subcontratas, materiales, ejecución, evidencias y partidas.

**Decisiones confirmadas por el propietario el 16/12/2026:**
- Uso interno de Fibraport. No se plantea comercializar un SaaS multiempresa.
- Núcleo inicial: mantenimiento preventivo y correctivo de infraestructura de red.
- Fibraport es una empresa independiente. No integrar por defecto Dealer, Vicestream, Helpdesk, Tarmio ni otras aplicaciones de Red Telecom. Identidad, datos, comunicaciones e infraestructura propias.
- No se descarta ampliar en el futuro a instalaciones y averías de abonados, pero cada módulo deberá tener ciclo de vida, dominio y reglas propios. Fuera del MVP.
- Se ha adquirido `mantenimientored.es`; VPS contratado y pendiente de activación.

**Principio funcional:** adaptar lo útil de FieldFleet; evitar tanto la reescritura indiscriminada como el producto genérico lleno de pantallas ajenas al proceso real. Usabilidad de operaciones de campo, en español, primero.

## 2. Estado real — 16/12/2026

| Área | Estado y evidencia |
|---|---|
| Base de código | Fork de FieldFleet (TaskFleet); auditoría estática inicial sobre commit `c2573d2756227a8a1c9f7e518a2ca8e6bd8037b0`. La revisión identificó Flutter/Dart, Supabase/PostgreSQL, módulos de órdenes, planificación, inventario, formularios, evidencias y roles. |
| Adaptación Fibraport | Pendiente. No hay una vertical propia validada. Código heredado no equivale a funcionalidad aceptada. |
| Infraestructura | Diseño inicial decidido; dominio comprado. VPS pendiente de activación. Recursos contratados, proveedor, IP, DNS, SSL y entorno operativo aún sin verificar. |
| Despliegue | No acreditado. No conectar información real hasta que estén superados los controles de seguridad, permisos, migraciones y restauración. |
| Seguridad y QA | Auditoría inicial identificó bloqueantes; los detalles sensibles se custodian fuera del repositorio público. Instalación, CI, aislamientos, pruebas E2E y backups no verificados. |
| Producto | Levantamiento inicial realizado; pendientes los ficheros, catálogos y procedimientos reales para validar reglas y aceptación con Fibraport. |
| Licencia | Elastic License 2.0 heredada. Uso interno confirmado; pendiente comprobar titularidad y operador del alojamiento y condiciones aplicables. Preservar licencia, atribución y aviso de modificaciones. |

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
| Operaciones | Bandeja de entrada, tickets, incidencias, SLAs cuando se definan, cola de revisión y trazabilidad. |
| Red y activos | Infraestructura y emplazamientos, catálogo de elementos, mantenimiento preventivo/correctivo, historial. |
| Órdenes de trabajo | Una incidencia puede tener varias OT; planificación, asignación, cuadrillas/contratas, ejecución y revisión. |
| Materiales | Entrega previa, existencias, procedencia propia/contrata, consumo, devolución, conciliación por trabajo. |
| Partidas y liquidación | Catálogos independientes, reglas de mapeo versionadas, validación y exportación. No confundir coste de subcontrata e ingreso reconocido por destinatario. |
| Técnico y contrata | Acceso limitado a trabajos asignados, evidencias, formularios, mediciones, borradores y sincronización. |
| Oficina y reporting | Aprobación, correcciones auditables, exportación, conciliación y cuadros de mando. |

Reutilizar los modelos y servicios heredados cuando encajen; los flujos que no encajan deben adaptarse con dominio y UX propios. Instalaciones/averías de abonados serán módulos diferenciados si se aprueban.

**Stack:** Flutter/Dart (web y dispositivos de campo según validación), Supabase autohospedado (PostgreSQL, Auth, REST, Storage, Realtime y Edge Functions), Docker/Compose, Caddy/TLS, NetBird para administración, backups externos cifrados y CI/CD GitHub Actions. Separar pruebas y producción. No acoplarse a aplicaciones externas por defecto. Decisión detallada: [ADR-0001](docs/adr/0001-infrastructure.md).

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
| [roadmap.md](roadmap.md) | Fases, bloqueantes y criterios de paso. |
| [CHANGELOG.md](CHANGELOG.md) | Historial de cambios relevantes y estado de validación. |
| [docs/adr/0001-infrastructure.md](docs/adr/0001-infrastructure.md) | Infraestructura y dominio. |
| [AGENTS.md](AGENTS.md) | Contrato de trabajo de agentes; incluye normas heredadas. |
| [README.md](README.md) y [LICENSE](LICENSE) | Documentación, procedencia y licencia del upstream. |

El detalle de auditoría de seguridad y documentos comerciales/operativos reales no pertenece al fork público. La base canónica en Git contiene solo información apta para publicación.

## 7. NEXT — próximo hito

1. Confirmar activación y características del VPS, titularidad del alojamiento y autorización de acceso.
2. Preparar laboratorio/staging aislado. Evaluar y fijar versiones, validar dependencias, migraciones/funciones y ejecutar build/QA.
3. Establecer controles técnicos y de cambio; habilitar backlog y protección de ramas cuando sean aprobados.
4. Recibir y analizar ejemplos anonimizados del email/ticket, fichero de subcontrata, fichero de salida, catálogos y reglas de correspondencia e inventario.
5. Con el proceso validado, diseñar una única vertical end-to-end con material + ticket + asignación + parte + validación + salida.
6. No pasar a producción ni utilizar datos reales sin criterio de salida, autorización y evidencia.

**Estado de cierre:** NO CERRADO. El siguiente paso operativo es la activación del VPS y el levantamiento documental en paralelo; no hay autorización implícita de despliegue productivo.
