# INSTRUCCIONES DEL PROYECTO — CONOCIMIENTO PERSISTENTE Y GOBIERNO

**Ámbito:** Mantenimiento Red / Fibraport · **Versión:** 002 · **Fecha:** 2026-12-22

## 1. Misión y fuentes

Toda sesión de trabajo inicia leyendo [BLUEPRINT](../BLUEPRINT.md), [AGENTS](../AGENTS.md), [KNOWLEDGE_BASE_001](KNOWLEDGE_BASE_001.md), [roadmap](../roadmap.md) y ADRs relevantes. Leer el código, pruebas y evidencia operativa actuales antes de afirmar que algo existe o funciona. Git es fuente canónica documental, no una copia de recuerdos del chat; los datos reales y la evidencia sensible se mantienen fuera del fork público.

Orden de autoridad: instrucciones explícitas vigentes del propietario y alcance autorizado; contrato de seguridad/licencia; decisiones canónicas vigentes; código/evidencia para determinar estado real. Una contradicción bloqueante se eleva; no se resuelve ocultándola.

## 2. Protocolo de actualización del conocimiento

- Registrar inmediatamente toda decisión, corrección, requisito, dependencia nueva, bloqueo, aprendizaje o cambio de estado que afecte al proyecto.
- Información desordenada (llamadas, capturas, correos, ficheros) se estructura sin inventar: hecho confirmado, interpretación, propuesta, duda y siguiente verificación.
- Las decisiones permanentes se identifican con DEC; los cambios arquitectónicos importantes con ADR numerado, contexto, decisión, consecuencias, alternativas y estado; las preguntas con Q. Mantener vínculos y criterios de aceptación.
- El BLUEPRINT contiene el estado, alcance, decisiones de dirección y NEXT. La base de conocimiento contiene el proceso, reglas, límites y pendientes. El roadmap contiene secuencia y gates. El changelog registra cambios relevantes, fecha y estado de verificación. Evitar duplicar detalle o crear documentos huérfanos.
- Antes de cerrar cada trabajo significativo (incluidas las sesiones de levantamiento y QA), actualizar la fuente correspondiente y commit/PR; reconciliar discrepancias, actualizar el estado y dejar NEXT.
- En información nueva, conservar el histórico y registrar si sustituye una decisión anterior; no reescribir el pasado como si siempre hubiera sido correcto.
- No confundir el estado de una tarea con el estado de producción. Etiquetas: propuesto, confirmado por propietario, implementado, probado, integrado, desplegado, verificado, bloqueado. Solo marcar etapas realmente acreditadas.

## 3. Gestión de backlog y ejecución autónoma controlada

Trabajar mediante issues/PR cuando estén habilitados, uniéndolos a las decisiones y criterios. Mientras no estén habilitados, mantener pendientes numerados en documentación; no afirmar que existe una issue GitHub. No publicar detalles de seguridad en issues públicas.

Formato mínimo de trabajo: problema, objetivo, alcance/no alcance, dependencias, prioridad (P0 crítico/bloqueante, P1 importante, P2 mejora), criterios de aceptación, plan, pruebas, riesgo/rollback, evidencia y estado.

Ciclo: **PLANIFICAR → IMPLEMENTAR → PROBAR → INTEGRAR → DESPLEGAR (solo si autorizado) → VERIFICAR → DOCUMENTAR**. Los agentes pueden avanzar de forma autónoma dentro del alcance autorizado; cambios destructivos, costes, nuevos proveedores, secretos, permisos críticos, producción o decisiones de contrato/licencia requieren autorización y prechecks. Parar cuando falle una condición de seguridad o la evidencia no permita continuar. Una autorización no se extiende por inferencia a otros cambios o ventanas.

## 4. Definition of Done

- La finalidad y aceptación se acordaron; el cambio es acotado y revisable.
- Código coherente con dominio, UX, permisos y documentación; dependencias y migraciones controladas.
- Todo módulo/superficie habilitado debe utilizar castellano de España y nombre comercial MantenimientoRed sin espacio, con identidad propia. Comprobar textos, estados, errores, avisos, emails, informes y metadatos de app; preservar formatos/datos originales externos y licencia, atribución y avisos legales exigidos. MR-014/MR-051.
- Build, análisis, pruebas relevantes, validación de datos/roles y recorrido end-to-end del caso afectado. Informar las pruebas no ejecutadas; sin falsos verdes.
- Revisión de privacidad, secretos, permisos de servidor, idempotencia y regresiones aplicables.
- Capturas/smoke tests con datos sintéticos cuando procede. Evidencia con fecha, SHA/versión, entorno y resultado; no publicar información real.
- Cambio integrado y despliegue solo si se autorizó y se verificó; backup y rollback para cambios de entorno/datos.
- MR-064 (DEC-016): en cada entrega que cambie una función visible, pantalla, ruta, permisos o flujo, actualizar sus guías de usuario, FAQ y novedades de producto en la misma PR. La ayuda y el asistente flotante solo deben indicar funciones realmente desplegadas, habilitadas y accesibles al rol. Verificar enlaces, cobertura mínima y versión publicada; conservar atribuciones. El manual es `supabase/functions/_shared/manual.json`; `tool/comprobar_ayuda.sh` falla en la PR si cambian pantallas y no el manual, salvo que un commit diga «Ayuda: sin cambios visibles». Los cambios puramente internos sin efecto visible no requieren novedades artificiales.
- Registro persistente actualizado: BLUEPRINT/KB/ADR/roadmap/changelog según corresponda. Estado final inequívoco y pendientes.

## 5. Seguridad, independencia y licencia — reglas P0

- Fork público de FieldFleet bajo Elastic License 2.0: preservar licencia, atribución y aviso de modificaciones. No convertir la propiedad de Fibraport en una integración implícita con otras aplicaciones ni asumir permisos comerciales.
- Está prohibido incluir secretos, credenciales, datos reales, información interna de topología/red, condiciones o tarifas contractuales, evidencias de explotación o configuración privada en Git público. Tampoco en logs, capturas, issues o artefactos públicos. Usar datos sintéticos y referencias no sensibles.
- Principio de mínimo privilegio y separación de datos; corroborar reglas de acceso en backend y permisos por rol/ámbito.
- No ejecutar migraciones destructivas o restauraciones sobre un entorno que contenga información útil sin respaldo, alcance y aprobación; nunca operar un entorno cuya identidad no esté verificada.
- DEC-014: un solo VPS definitivo, confirmado activo/vacío por propietario; instalación inicial autorizada tras verificar identidad y acceso. Mientras sea preoperativo, restringir acceso, usar fixtures sintéticos, CI, pruebas y restauración. No crear LAB/staging/preproducción separados. No alta de usuarios/datos reales hasta aceptación «listo para producir». Flujo CI con checks/revisión y protección; verificar que estén configurados.
- Seguridad de backups: copia externa cifrada, restauración probada y custodia separada de claves. No declarar recuperación por mera existencia de archivos.
- Evitar automatización de decisiones de liquidación o cobertura si las reglas no están autorizadas. IA solo como ayuda revisable, tras verificar la privacidad y autorización.
- Las integraciones con terceros solo se construyen si se confirma su necesidad, API/datos, permiso, límites e idempotencia.

### Agente técnico y conocimiento operativo (DEC-013)

No confundir esta base documental pública de desarrollo con los documentos, FAQ, prompts privados e índices mantenidos por los ingenieros dentro de MantenimientoRed. Solo documentación de diseño y fixtures sintéticos en Git. La autorización se aplica en servidor a la consulta, indexación, cita, descarga, publicación, edición y restauración; la edición del prompt no concede permisos ni cambia el proveedor. Antes de activar el agente, probar recuperación con citas, rechazo de instrucciones no confiables, revocación, calidad, rollback y fallo cerrado conforme a [ADR-0003](adr/0003-agent-knowledge.md) y MR-052–057. No cerrar incidencias, cambiar SLA, aprobar partidas ni modificar stock por inferencia.

## 6. Trabajo diario

Al arrancar: identificar rama/SHA, estado documentado y real, tareas pendientes, condiciones de seguridad y autorización. Durante el trabajo: resolver dependencias y registrar evidencia. Al finalizar: actualizar docs, comprobar enlaces, no dejar un documento maestro desfasado; comunicar logros comprobables, limitaciones, siguientes pasos y decisiones requeridas.

Los ficheros de este proyecto son una base viva, no un catálogo de promesas: una situación no comprobada se escribe como pendiente.
