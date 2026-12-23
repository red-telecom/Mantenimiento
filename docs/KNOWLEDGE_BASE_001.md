# KNOWLEDGE BASE 001 — Mantenimiento Fibraport

**Registro canónico de conocimiento técnico-funcional persistente.**  
**Fecha de inicio / revisión:** 2026-12-16 / 2026-12-23 · **Proyecto:** Mantenimiento Red (Fibraport)

Este documento complementa [BLUEPRINT](../BLUEPRINT.md). Recoge lo decidido, lo comunicado y lo pendiente, con separación explícita entre requisito, propuesta e implementación verificada. Las decisiones operativas sensibles y ficheros reales se guardan fuera del fork público.

## 1. Registro de decisiones

| ID | Fecha | Estado | Decisión |
|---|---|---|---|
| DEC-001 | 2026-12-16 | Confirmada | Herramienta interna de Fibraport, empresa independiente; no SaaS multiempresa. |
| DEC-002 | 2026-12-16 | Confirmada | MVP de mantenimiento de infraestructura de fibra, preventivo y correctivo. Instalaciones y averías de abonados podrán evaluarse después como flujos propios, no dentro del alcance inicial. |
| DEC-003 | 2026-12-16 | Confirmada | Autonomía empresarial, datos, identidad e infraestructura propios; sin integración automática con otras plataformas. Cualquier conector requiere alcance autorizado. |
| DEC-004 | 2026-12-16 | Confirmada | Fork de FieldFleet como base candidata, sujeto a viabilidad técnica y licencia. Mantener atribución, licencia y modificaciones. |
| DEC-005 | 2026-12-16 | Confirmada | Dominio adquirido: mantenimientored.es. |
| DEC-006 | 2026-12-16 | Inicial | VPS propio, Ubuntu 24.04 LTS, Docker, Supabase autohospedado, Flutter, Caddy. Sizing, DNS, entornos, acceso privado y backup: [ADR-0001](adr/0001-infrastructure.md). Recursos reales y configuración pendientes de verificación. |
| DEC-007 | 2026-12-16 | Confirmada por descripción del proceso | Ticket externo con ID obligatorio; preservar aviso original y registrar realidad de campo diferenciada; subcontrata y oficina usan esquemas distintos. |
| DEC-008 | 2026-12-16 | Confirmada por descripción del proceso | Material previamente entregado; trabajo puede usar material propio o de la contrata. Registrar origen. |
| DEC-009 | 2026-12-16 | Confirmada por descripción del proceso | Catálogo de partidas de subcontrata y catálogo de reconocimiento/retribución a Fibraport pueden diferir en nomenclatura, nivel de desglose y correspondencia. Requieren mapeo. |
| DEC-010 | 2026-12-16 | Confirmada | Backhaul y FTTH como infraestructura inicialmente soportada; zonas administrables (CCAA/provincia/localidad y ámbitos operativos), varios tipos por zona, múltiples SLA parametrizables por combinación. |
| DEC-011 | 2026-12-16 | Plan registrado | Desarrollo integral por fases, reutilización preferente de FieldFleet y backlog de 50 trabajos MR-001…MR-050; secuencia y diseño propuestos, no funcionalidad implementada. |
| DEC-012 | 2026-12-16 | Confirmada | Identidad comercial y nombre visible definitivo **MantenimientoRed**, sin espacio. Producto íntegramente en castellano de España y sustitución de identidad comercial heredada; preservar licencia, copyright, atribuciones exigidas y aviso de modificación. MR-014/MR-051 P0. |
| DEC-013 | 2026-12-16 | Requisito confirmado; diseño propuesto | El equipo de ingeniería debe alimentar el conocimiento técnico del agente mediante documentación y preguntas frecuentes. Se solicita valorar edición del prompt: se propone editor avanzado de instrucciones funcionales/técnicas con permisos, versiones, pruebas y publicación auditada; seguridad y permisos inmutables. [ADR-0003](adr/0003-agent-knowledge.md), MR-052–057, F4/G4. |
| DEC-014 | 2026-12-22 | Confirmada | VPS definitivo activado y vacío según Carlos; Fibraport será operador y usuario interno, no servicio gestionado a terceros. Instalar directamente en el VPS definitivo en fase preoperativa, sin LAB/staging/preproducción separados ni piloto como entorno intermedio; CI y las pruebas con datos sintéticos en esa misma instalación siguen obligatorias. Alta de usuarios/datos reales solo tras aceptación «listo para producir». Claude Code debe preparar acceso SSH/MCP dedicado; identidad, recursos, acceso, DNS, seguridad y restauración aún sin verificar. |

| DEC-015 | 2026-12-23 | Desarrollada; pendiente de cuentas reales ([ADR-0005](adr/0005-comunicaciones.md)) | Instalar WAHA dedicado en el VPS definitivo, incorporar WhatsApp además de Telegram y centralizar ambos en una bandeja operativa de comunicaciones con agente, conocimiento, permisos y trazabilidad comunes. Referencia funcional GHL y patrones corporativos propios; no copiar identidad, cuentas ni datos de otras empresas. MR-063, [issue 104](https://github.com/red-telecom/Mantenimiento/issues/104). |
| DEC-016 | 2026-12-23 | Desarrollada ([PR 110](https://github.com/red-telecom/Mantenimiento/pull/110)) | Asistente flotante de ayuda de uso de MantenimientoRed, distinto del agente de ingeniería. Manual interactivo consultable y buscable sin IA, modo «Guíame» y novedades ligadas a la versión publicada. El manual es un fichero versionado con la aplicación y se actualiza en cada entrega funcional; la CI lo exige. MR-064, [issue 106](https://github.com/red-telecom/Mantenimiento/issues/106). |
| DEC-017 | 2026-12-23 | Confirmada | La aplicación se puede abrir desde cualquier ubicación, con cuenta, sin registro público y con límite de intentos de acceso. La administración del servidor sigue restringida. |

**Regla de interpretación:** la descripción de negocio del 16/12/2026 fija el flujo general, no todavía las columnas, protocolos, tasas, estructura contractual o todas las excepciones. Todo lo que sigue marcado como propuesta debe contrastarse con el material real.

## 2. Flujo real comunicado y especificación inicial

| Paso | Operativa comunicada | Resultado que la herramienta debe cubrir |
|---|---|---|
| 0. Entrega de materiales | Inventario previo y entrega de material. | Trazabilidad de entrega, saldos y responsable; procedencia del material por registro. |
| 1. Entrada | Llega correo con ticket que contiene un ID obligatorio. El aviso inicial puede no ajustarse a la realidad. | Capturar y conservar mensaje/adjunto original, registrar ID externo y discrepancia. |
| 2. Asignación | Se envía el ticket a la subcontrata y se asigna. | Trabajo ordenado, responsable, fecha, instrucciones y seguimiento. |
| 3. Ejecución | La subcontrata genera un fichero conforme al esquema facilitado; trabaja con materiales propios o entregados. | Recepción estructurada del parte, relación con ticket/OT y originales, materiales, líneas ejecutadas y evidencias si proceden. |
| 4. Oficina | Con el fichero recibido, la oficina genera el fichero que se envía al destinatario. | Revisión, mapeo y validaciones, vista previa, exportación, trazabilidad entre origen y destino y control de envíos/revisiones. |

**La entrada externa no será la única representación del trabajo.** Una propuesta de modelo distingue ticket/aviso recibido, incidencia o necesidad operativa, orden de trabajo, parte ejecutado, revisión y fichero final. Permite conservar el dato de origen sin sobrescribir discrepancias y auditar la transformación.

### 2.1 Ticket, ejecución y excepciones (propuesta)

- Clave de deduplicación del ticket: origen + identificador externo (la unicidad global, reenvíos y actualizaciones deben verificarse); el ID interno es independiente. El ID externo no se elimina por cambio de datos.
- Mantener originales, campos declarados inicialmente y realidad observada; correcciones con historial, autor, motivo y fecha.
- Una incidencia puede originar una o varias OT. Una OT puede requerir varias actuaciones, materiales y evidencias. No equiparar de forma rígida ticket, OT y parte.
- Estados a validar: recibido, pendiente de clasificación, asignado, aceptado, en ejecución, parte recibido, en revisión, requiere corrección, validado, exportado, enviado y cerrado. La lista no se considera aprobada ni implementada.
- Correos duplicados, tickets sin ID reconocible, fichero incompatible, parte incompleto, revisión, cancelación, múltiples actuaciones o reasignación deben contar con tratamiento explícito. No perder ni inferir silenciosamente información.
- Los SLA se parametrizan por zona e infraestructura, con severidad/tipo de intervención y contrato/operador cuando corresponda; calendarios/objetivos reales pendientes. Mantener versión aplicada, cómputo en servidor, trazabilidad y aviso explícito ante ausencia/conflicto; ver [diseño territorial & SLA](PROJECT_MASTER.md) y [ADR-0002](adr/0002-territorial-sla.md).

### 2.2 Preventivo (propuesta)

Activo/tramo → plan y periodicidad → OT programada → inspección y mediciones → registro de anomalía → corrección o incidencia vinculada → próxima intervención. No imponer la dependencia de un correo de ticket a todo trabajo preventivo.

## 3. Partidas y transformación (núcleo diferencial)

**Requisito de negocio:** las partidas ejecutadas por la contrata suelen ser menos desglosadas o tener otra denominación que las partidas abonadas al responsable de infraestructura. Se conservarán ambos catálogos y su correspondencia.

### Propuesta de diseño

- Catálogo A: partidas de la contrata (código, descripción, unidad, vigencia y coste cuando se confirme).
- Catálogo B: partidas de salida/reconocimiento (código, descripción, unidad, vigencia e importe cuando se confirme).
- Regla de equivalencia: catálogo origen/versión, código o condición aplicable, destino/versión, cantidad/factor, condiciones, vigencia, prioridad, autor y estado de revisión. No asumir que todas las reglas serán matemáticas.
- Contemplar correspondencia 1:1, 1:N, N:1 y excepciones sin correspondencia o condicionadas al material, actuación o evidencia. Las reglas se validarán contra ejemplos reales.
- Guardar entrada original, regla y versión aplicada, resultado propuesto, modificaciones autorizadas y registro de aprobación. Permitir recalcular una propuesta sin alterar el histórico aprobado.
- Identificar las partidas no mapeadas, unidades incompatibles, duplicidades, cantidades fuera de criterio y totales no conciliados. Requerir revisión antes de generar la versión final correspondiente.
- No confundir coste de contrata, consumo de stock, importe esperado de Fibraport, importe enviado e importe reconocido. Las tarifas y liquidaciones reales están pendientes de entrega.

Ejemplo puramente sintético: una actuación de contrata puede desglosarse en varias líneas de salida; el número, unidad y condiciones de dichas líneas proceden del catálogo y reglas aprobadas, no de texto generado por IA.

## 4. Materiales, stock y evidencias

### Requisitos y propuestas
- Registrar entrega anticipada a subcontrata/cuadrilla (material, cantidad, unidad, origen, destino, fecha y referencia); saldo y posibles devoluciones.
- Diferenciar material de Fibraport, material propio de contrata y material que deba regularizarse. No dar por hecho qué propiedad o responsabilidad corresponde sin confirmar contrato.
- Movimientos vinculados a trabajo e intervención, historial y conciliación. Series, lotes, almacenes, furgonetas, roturas y ajustes según el inventario real.
- Evidencias (fotografías, mediciones, fechas, localización, firmas cuando proceda) ajustadas al checklist de cada tipología. Acceso privado y retención adecuada.
- Si se requiere trabajo offline: persistir borradores y cola de adjuntos, reintentos idempotentes, validación de conflicto y recuperación tras pérdida de cobertura/reinicio.

**Aceptación inicial propuesta:** conciliar material entregado menos consumos/devoluciones con saldo y justificar cada diferencia; no duplicar movimientos por reenvío del parte.

## 5. Dominios, perfiles y experiencia de uso

### Modelo de dominio propuesto
- Usuario/rol/ámbito; empresas colaboradoras, cuadrillas/técnicos, planificación.
- Ticket de origen; incidencia; activo/emplazamiento; OT; actuación/parte; evidencias y mediciones; entrega y movimiento de material.
- Catálogos y versiones; regla de mapeo; partida origen y destino; revisión/exportación/envío; auditoría.
- Zona administrativa/operativa, tipo de infraestructura, asignación N:M, activo/tramo, políticas SLA versionadas, asignaciones y objetivos de SLA aplicado, calendario y severidad; contrato/operador solo si se confirma.

Los tipos de activo (p. ej. nodo, OLT/PON, CTO, caja, cable, tramo, puerto) son candidatos a contrastar con el inventario real; no asumir topología ni datos de red.

### UX por rol (propuesta)
| Rol | Necesidad principal |
|---|---|
| Operaciones/Coordinación | Cola de tickets y prioridades, incidencias, mapa, asignación, estados y vencimientos. |
| Subcontrata/encargado | Trabajos asignados, materiales, parte estructurado y seguimiento, sin acceso ajeno. |
| Técnico | Trabajo de hoy, diagnóstico, mediciones, evidencias y consumos; facilidad en móvil y red intermitente. |
| Oficina | Recepción, comparación original/ejecutado, diferencias, mapeo, aprobación, exportación y trazabilidad. |
| Almacén | Entregas, movimientos, devoluciones, conciliación. |
| Administración/auditoría | Permisos, catálogos, reglas, historial, métricas y controles según autorización. |

Primero, sencillez y tarea; evitar una interfaz que acumule todo lo heredado. Localización íntegra al castellano de España (incluidos avisos, emails y documentos propios); identidad comercial MantenimientoRed, conservando avisos legales exigidos; misma navegación y componentes por módulo, trazabilidad visible. Validar con usuarios de campo.

## 6. Base tecnológica heredada e hipótesis de reutilización

En la auditoría estática del 16/12/2026 se observaron 1.001 archivos Dart en `lib/`, 40 áreas de pantallas, 295 migraciones SQL, 22 directorios de Edge Functions con punto de entrada y 39 archivos de pruebas Dart (no un porcentaje de cobertura). El código y la documentación pueden cambiar; estos son datos fechados, no un inventario actual permanente.

| Candidato | Reutilizar / adaptar |
|---|---|
| Órdenes, tareas, planificación, Gantt, cuadrillas/contratas | Reutilizar núcleo validado; adaptar entrada externa, incidencias FTTH, estados y asignaciones. |
| Inventario, activos, movimientos y mantenimiento | Reutilizar lo compatible; desarrollar entrega/conciliación y activos específicos. |
| Formularios, fotos, PDF, firmas | Adaptar a partes/mediciones y esquemas de salida reales. |
| Roles, Auth, Storage, notificaciones | Validar permisos de cliente/servidor y privacidad; configurar de manera autónoma. |
| Portal, CRM, módulos comerciales y construcción | Ocultar lo ajeno al MVP, sin borrado masivo; no introducir dependencias de terceros por defecto. |
| Agente técnico IA | Chat/persona/contexto heredados; documentos y FAQ gobernados, RAG y editor avanzado nuevos tras roles, seguridad y flujo base acreditados (F4). MCP/automatización avanzada posterior; sugerencias revisables, no cerrar/liquidar por inferencia. [ADR-0003](adr/0003-agent-knowledge.md). |

El repositorio de referencia incluye Flutter/Supabase y ejemplos de despliegue; no se ha acreditado instalación ni estabilidad en producción. La auditoría identificó bloqueantes de seguridad, gobierno, despliegue y restauración que deben resolverse privadamente. El plan integral de seis fases y aceptación vive en [roadmap.md](../roadmap.md), y los 57 tareas detalladas (MR-001–MR-057) en [BACKLOG.md](BACKLOG.md); la arquitectura de infraestructura, en [ADR-0001](adr/0001-infrastructure.md).

### 6.1 Conocimiento técnico del agente (DEC-013)

Diferenciar esta base persistente de desarrollo en Git de la biblioteca operativa privada de la aplicación. Ingeniería mantiene procedimientos, manuales y FAQ versionados, con ámbitos por zona/infraestructura y otras etiquetas técnicas. Roles de consulta, autor, revisor/publicador y administración avanzada separados por permisos. El asistente recupera exclusivamente fuentes vigentes y autorizadas, cita versión/localización y reconoce falta o conflicto de evidencia. No aprender ni publicar de conversaciones sin revisión humana. Editor de prompt funcional, pruebas y rollback propuestos; políticas de seguridad, permisos, proveedor y herramientas se mantienen fuera del prompt editable. La información real, el corpus, los índices y la configuración interna nunca se publican en Git. Véase [ADR-0003](adr/0003-agent-knowledge.md).

## 7. Registro de conocimiento pendiente de levantamiento

| ID | Prioridad | Información/artefacto pendiente | Para qué sirve |
|---|---|---|---|
| Q-001 | P0 | Ejemplos anonimizados de correo/ticket entrante, adjuntos, ID y reenvíos. | Parseo, deduplicación, original y campos obligatorios. |
| Q-002 | P0 | Esquema y varios ficheros de contrata (normal, rectificación, con/sin material propio). | Importación, validación y parte ejecutado. |
| Q-003 | P0 | Fichero final remitido por oficina, columnas, formato, nomenclatura y validaciones del destinatario. | Exportador y aceptación exacta. |
| Q-004 | P0 | Catálogos de partidas origen/destino, unidades, ejemplos de desglose/mapeos y excepciones. | Motor de transformación, revisión y trazabilidad. |
| Q-005 | P0 | Inventario y documentos de entrega/devolución, gestión de bienes propios/contrata. | Stock, movimientos, conciliación. |
| Q-006 | P1 | Circuito de revisión, aprobación, rechazo, reenvío y corrección; responsables. | Estados, permisos, historial. |
| Q-007 | P1 | Tipologías de incidencia/intervención, activos/emplazamientos, GIS/KML/KMZ si existen, medidas y preventivos. | Modelo de red y checklist. |
| Q-008 | P1 | Contratos, SLAs, zonas, coordinación, horarios, cuadrillas, dispositivos y conectividad. | Planificación, alertas y pruebas de campo. |
| Q-009 | P0 | Titularidad y operador de alojamiento; autorización y recursos efectivos de VPS; destino de backup y responsable. | Viabilidad y despliegue seguro. |
| Q-010 | P1 | Necesidades de comunicación, canal de email/integración de Fibraport y criterios de retención. | Ingesta y avisos sin acoplar otras empresas. |

No cargar material real ni contratos en Git público. Analizarlos en un entorno autorizado y registrar únicamente esquemas sintéticos, reglas abstractas no sensibles y conclusiones aptas para publicación.

## 8. Historial vivo

| Fecha | Fuente | Conocimiento incorporado |
|---|---|---|
| 2026-12-16 | Conversación de alcance y proceso con propietario | Uso interno e independiente; mantenimiento de infraestructura; entregas de materiales, email con ID, subcontratas, parte con esquema y fichero final; mapeo. |
| 2026-12-16 | Auditoría estática de fork | Inventario tecnológico, candidatos a reutilización, límites y necesidad de hardening y pruebas. |
| 2026-12-16 | Decisión de infraestructura | Dominio comprado, VPS pendiente de activación, ADR-0001 registrado. |
| 2026-12-16 | Requisito de propietario, configuración | Backhaul/FTTH, zonas con múltiples infraestructuras y SLA parametrizables; DEC-010, PROJECT_MASTER y ADR-0002. |
| 2026-12-16 | Petición de plan integral | Roadmap ampliado, backlog numerado de 50 tareas registrado en Git; sin implementación/despliegue; Issues deshabilitado. |
| 2026-12-16 | Confirmación del propietario | Marca definitiva MantenimientoRed (sin espacio) y castellano integral. DEC-012; MR-014 elevado a P0 y MR-051 añadido como P0. |
| 2026-12-16 | Requisito del propietario | Base documental/FAQ administrada por ingeniería; evaluar prompt editable. DEC-013, ADR-0003, MR-052–057. Diseño pendiente de implementar. |
| 2026-12-22 | Confirmación del propietario | VPS activo y vacío, operación interna Fibraport, instalación definitiva directa sin entornos intermedios; acceso por Claude/MCP pendiente y activación real condicionada a aceptación. DEC-014. |

Las siguientes entradas deben incorporar fuente y fecha, estado (confirmada/propuesta/validada/descartada), impacto, responsable o pendiente, y referencia al cambio o evidencia. No registrar como confirmado lo que solo sea una inferencia.
