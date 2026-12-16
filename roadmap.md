# ROADMAP — Mantenimiento Red / Fibraport

**Actualizado:** 2026-12-16 · **Estado:** FASE 0, inicio · [Documento maestro](BLUEPRINT.md)

El orden es una propuesta inicial de planificación basada en el alcance confirmado. No contiene fechas de entrega comprometidas. Prioridades y gates se revisan con evidencia; el VPS y los documentos reales son dependencias inmediatas.

| Fase | Objetivo | Estado |
|---|---|---|
| 0. Fundamentos y alcance | VPS/accesos, dominio, licencia, gobierno, laboratorio, recopilación de artefactos reales. | En curso; dominio adquirido, VPS en espera; documentación inicial registrada. |
| 1. Base técnica y hardening | Flujos de build, instalación, migraciones, funciones, seguridad, backups, CI, QA. | Pendiente de entorno y controles. |
| 2. Vertical MVP | Ticket → asignación → parte real → materiales → revisión/mapeo → fichero de salida. | Pendiente de esquemas y catálogos. |
| 3. Operativa de infraestructura | Red/activos, preventivos, planificación, offline, avisos/SLA y reporting. | Pendiente de validación de alcance detallado. |
| 4. Piloto y producción | Pruebas sintéticas, piloto controlado, aceptación, despliegue autorizado y soporte. | Bloqueada hasta completar gates. |
| Futuro | Instalación y averías de abonados con lógica separada. | No autorizado como MVP; por definir. |

## Fase 0 — Fundamentos (P0)

- [x] Fork registrado y auditoría estática inicial.
- [x] Uso interno, empresa independiente y alcance de infraestructura aclarados.
- [x] Dominio adquirido, arquitectura preliminar documentada.
- [x] BLUEPRINT, base de conocimiento, reglas de agentes y roadmap inicial.
- [ ] VPS activo, recursos y titularidad del alojamiento confirmados; acceso autorizado.
- [ ] Entorno/laboratorio preparado, configuración operativa privada y estrategia de licencia confirmada.
- [ ] Gobernanza de Git: backlog/Issues habilitado y PR, protección/checks obligatorios, entornos separados; medidas sensibles fuera del repositorio público.
- [ ] Obtener muestras anonimizadas de tickets, ficheros de contrata y oficina, catálogos/mapeos e inventario: Q-001 a Q-005 en la KB.

**Gate 0:** acceso e identidad del entorno confirmados, riesgos y licencia tratados, límites de trabajo claros y fuentes para diseñar el flujo.

## Fase 1 — Base ejecutable y segura (P0)

- [ ] Validar stack y versiones; build Flutter Web y plataformas objetivo en laboratorio.
- [ ] Instalar Supabase/PostgreSQL, migrar desde base vacía y validar actualización versionada y funciones Edge.
- [ ] Controles de autentificación, permisos/RLS, Storage, invitaciones, límites y multiámbito; pruebas negativas con usuarios autorizados/no autorizados.
- [ ] Separación de red/entornos, TLS, acceso privado, secretos, monitorización y registro sin PII.
- [ ] CI reproducible: analyze/test/build, SQL/migraciones, funciones, dependencias, secretos, E2E de flujos críticos; evidencia y checks exigibles.
- [ ] Backup cifrado fuera del servidor, restauración en laboratorio, procedimientos de despliegue y rollback.
- [ ] Validar interfaz heredada y qué módulos se activarán/ocultarán.

**Gate 1:** entorno comprobado con datos sintéticos; build y pruebas críticas verdes; controles de seguridad y restauración acreditados. No confundir documentación con instalación.

## Fase 2 — Vertical del MVP (P0/P1)

- [ ] Importación/registro del ticket externo con ID obligatorio, trazabilidad original y deduplicación.
- [ ] Asignación y flujo de subcontrata/OT, discrepancias y actuación real.
- [ ] Entregas de material previas, movimientos por origen, consumo/devolución y conciliación.
- [ ] Recepción del fichero de parte según esquema aprobado, validaciones y correcciones.
- [ ] Catálogos separados de partidas, mapeo versionado, casos sin correspondencia e historial.
- [ ] Revisión de oficina, transformación reproducible, exportación conforme al esquema final, versiones y constancia de envío.
- [ ] Prueba integral con varios casos sintéticos representativos, incluidos reenvíos, diferencias, validaciones fallidas y permisos por rol.

**Gate 2:** a partir de un caso representativo se obtiene el fichero final correctamente validado sin perder originales ni alterar inventario indebidamente; resultados comparados contra ejemplos esperados. Cualquier SLA, campo o tarifa no confirmado sigue pendiente.

## Fase 3 — Operativa de campo (P1)

- [ ] Inventario de red/activos y cartografía según fuentes reales.
- [ ] Mantenimiento preventivo, OT vinculadas y anomalías.
- [ ] Cuadrillas, agenda y planificación, roles y portal técnico sencillo.
- [ ] Offline con recuperación, reintentos y resolución de conflictos si necesario para piloto.
- [ ] Avisos y SLA con reglas aprobadas, scheduler/worker servidor, auditoría.
- [ ] Informes por intervención/zona/contrato, calidad del parte, materiales y eficiencia.
- [ ] Evaluar integraciones autónomas de Fibraport e IA solo si aportan valor y tras controles de seguridad.

**Gate 3:** pruebas de campo y operativas con usuarios/escenarios de prueba; rendimiento, usabilidad y trazabilidad aceptados según alcance aprobado.

## Fase 4 — Piloto y producción (P0 para salida)

- [ ] Piloto acotado y autorizado; prechecks, entorno probado y datos bajo permisos.
- [ ] Pruebas de aceptación firmadas/confirmadas, corrección de P0, formación y runbook de soporte.
- [ ] Ventana de producción aprobada, backup comprobado, rollback, smoke tests y seguimiento postdespliegue.
- [ ] Registrar versión, SHA, migraciones, fecha y estado operativo en BLUEPRINT/changelog.

## Dependencias y revisión

Toda desviación del alcance, especialmente módulos de abonados, conectores con otras empresas o comercialización, requiere una nueva decisión explícita. Los plazos dependen de la disposición de ejemplos reales y riesgos de instalación; no comprometer fecha sin estimación validada.
