# ADR-0003 — Agente de ingeniería: conocimiento gobernado e instrucciones configurables

**Fecha:** 2026-12-16 · **Estado:** implementado; el agente sigue desactivado hasta autorizar un proveedor y cerrar MR-057. Proveedores y costes: [ADR-0004](0004-ai-administration.md).  
**Referencias:** DEC-013, [BLUEPRINT](../../BLUEPRINT.md), [BACKLOG](../BACKLOG.md) MR-052–057, [ROADMAP](../../roadmap.md) F4/G4.

## Contexto y valoración

El equipo usuario son ingenieros con dominio técnico. Necesita alimentar y mantener la base de conocimiento del agente de MantenimientoRed sin intervención de desarrollo, mediante documentación y preguntas frecuentes (FAQ), y se solicita valorar si también puede editar su prompt. Recomendación: **sí al editor avanzado de instrucciones funcionales y técnicas, no a la edición de controles de seguridad o permisos**. La base operativa privada no es la KB de desarrollo de este repositorio público.

### Reutilización comprobada por lectura estática

En la revisión de referencia de main f1ecfc535cfb86ec377a4ce960a245495af877b8:

- `supabase/migrations/056_add_ai_persona.sql`: campos de nombre/avatar/estilo/contexto de persona de workspace.
- `lib/screens/settings/workspace_settings_screen.dart`: edición de nombre, avatar, personalidad y contexto; no es un editor de prompt con gobierno de versiones.
- `lib/widgets/ai_chat_widget.dart`, `lib/screens/ai_assistant/ai_assistant_screen.dart` y `lib/services/ai_service.dart`: interfaz de chat y composición de persona con prompt; candidatos a adaptación, no autorización de llamadas a proveedores heredados.
- `supabase/functions/ai-copilot/index.ts`: operaciones basadas en reglas; `daily-ai-summary` y `ai-text-ops`: otras capacidades de IA. No confundirlas con consulta documental técnica.
- No se ha identificado en los componentes revisados un gestor completo de fuentes técnicas y FAQ versionadas, RAG con citas/ámbito y publicación de prompt con pruebas/rollback. Validar inventario y seguridad en MR-052; no afirmar que toda la IA heredada funciona de extremo a extremo.

## Diseño objetivo (propuesta)

### Pantallas y permisos

Administración → Agente de ingeniería → Biblioteca documental / Preguntas frecuentes / Instrucciones y perfiles / Laboratorio de pruebas / Historial y auditoría / Calidad y preguntas sin respuesta. Interfaz y respuestas por defecto en castellano es-ES.

| Permiso funcional | Facultades |
|---|---|
| Consultor | Preguntar, abrir fuentes permitidas, valorar respuesta, proponer conocimiento. |
| Autor de conocimiento (ingeniería) | Añadir documentos/FAQ, clasificar, editar borradores, proponer publicación/retiro. |
| Revisor/publicador técnico | Validar vigencia, aprobar, publicar, retirar, resolver fuentes contradictorias y restaurar versión. |
| Editor de instrucciones (ingeniería autorizada) | Gestionar perfiles e instrucciones funcionales en borrador, comparar, probar y solicitar publicación. |
| Publicador de instrucciones autorizado | Publicar versión verificada y revertir sin modificar controles de seguridad. |
| Administrador de plataforma | Gestionar permisos, política protegida, proveedor/costes y activación; decisiones sujetas a gobierno. |

Permisos componibles; responsables y separación de revisión a acordar. Contratas/externos no heredan acceso; consulta autorizada expresa y limitada. Permisos efectivos aplicados por servidor, no por interfaz/prompt.

### Fuentes y ciclo de vida

- Documentos iniciales: PDF (incluido escaneado mediante OCR), DOCX, XLSX y Markdown; ampliar formatos según necesidad y pruebas. Mantener original, extracción con referencia a página/hoja/sección, versión, autor, fuente, fecha, vigencia, responsable, etiqueta y clasificación. Validar tamaño/tipo/contenido, aislar procesado, estados y errores, reintentos y reindexación idempotente. No ejecutar macros ni instrucciones de documentos.
- FAQ: pregunta, variantes, respuesta técnica, citas de referencia, etiquetas, ámbito, responsable y vigencia; borrador, revisión, publicación, actualización, retirada. Las preguntas no resueltas y feedback generan sugerencias para el equipo, nunca publicación o entrenamiento automático.
- Ámbitos: organización autorizada, zonas administrativas/operativas, Backhaul/FTTH u otra infraestructura, tecnología, fabricante y etiquetas; fuente global explícita, no acceso por ausencia de etiqueta. ACL y pertenencia verificados en almacenamiento, metadatos, índice, recuperación, enlace y descarga. Rol/ámbito siguen autoridad del servidor y no del texto.
- Ciclo de versiones: borrador → en revisión → publicada/vigente → sustituida/retirada. No recuperar versiones no vigentes salvo consulta histórica explícita autorizada; revocación también en índice, caché y enlaces. Historial de quién/cuándo/motivo, diferencias, restauración y retención/borrado autorizados. No duplicar fuentes activas por reintento.

### Consulta y arquitectura

Flutter reutiliza el chat y patrones de gestión de documentos; backend Supabase/PostgreSQL/Storage privado, colas de extracción/indexado y pasarela de IA en servidor. Propuesta RAG (recuperación textual y semántica según calidad, volumen y coste validados), sin reentrenar por cada aporte. Selección de embedding/modelo/proveedor y ubicación de procesamiento pendientes de aprobación, comparación con requisitos de privacidad y coste; no fallback externo no autorizado. Autenticación, autorización, secretos, límites y auditoría en servidor. No trasladar documentación real fuera del entorno aprobado.

Por consulta: verificar identidad y permisos → resolver contexto/zona/infraestructura de forma explícita → recuperar solo fragmentos vigentes autorizados → componer instrucciones protegidas, instrucciones publicadas y evidencia marcada como datos no confiables → generar respuesta con citas exactas a documento/versión/página/hoja/sección o FAQ/versión → verificar acceso a citas, mostrar límites y registrar metadatos necesarios. Responder que no hay evidencia suficiente si no se encuentra fuente, pedir datos si falta ámbito y señalar contradicción sin inventar. Las fuentes y citas no sustituyen datos transaccionales de SLA, inventario o partidas; para valores reales consultar únicamente servicios autorizados y distinguir hechos de hipótesis.

Casos de uso: procedimientos de diagnóstico y mantenimiento preventivo/correctivo, manuales de fabricantes, protocolos, mediciones, criterios de escalado, sugerencias de resolución con fuentes. No cerrar incidencias, modificar SLA, aprobar partidas, realizar cambios en red ni ejecutar órdenes por inferencia. IA/MCP avanzado y herramientas de escritura quedan fuera.

### Canal de Telegram (23/12/2026, MR-062)

> Sustituido por [ADR-0005](0005-comunicaciones.md): Telegram es ahora un canal de Comunicaciones. Siguen valiendo la privacidad y los permisos.

Telegram es otra forma de preguntar al mismo agente, no otro agente. Decisiones:

- **Sin puerto nuevo.** El servidor pregunta a Telegram si hay mensajes; Telegram no llama al servidor. Sirve también con el acceso restringido.
- **Identidad.** La persona pide en la aplicación un código de un solo uso, que caduca a los diez minutos y del que solo se guarda la huella. Cada pregunta se hace con sus permisos de ese momento: al salir de la empresa deja de tener respuesta. Solo se atienden conversaciones privadas.
- **Privacidad.** Preguntas, fotos y respuestas pasan por Telegram y no van cifradas de extremo a extremo. Por eso está apagado hasta que quien administra lo autorice, y lo restringido no sale por este canal ni para quien puede verlo.
- **Coste.** Los límites, el presupuesto y la tarifa son los de la función usada. Un mensaje se atiende una vez como mucho, y una respuesta ya pagada que no se pudo enviar queda en el historial de la aplicación.
- **Alcance.** Solo consulta. No crea incidencias, no rellena partes y no ejecuta nada.

### Editor de prompt

- Capa protegida gestionada por plataforma: reglas de acceso, privacidad, seguridad, tratamiento de contenido no confiable, límites de herramientas, proveedor y política de fuentes; implementación en servidor fuera del texto editable.
- Capa funcional editable: misión del agente, roles técnicos, perfiles Backhaul/FTTH u otros ámbitos autorizados, metodología, nivel de detalle, terminología, formatos de salida, criterios de escalado. Definir precedencia global/perfil, no permitir ampliación de permisos mediante prompt ni secretos/instrucciones que soliciten datos fuera de ámbito.
- Borrador y comparación de diferencias; laboratorio con casos/fixtures y fuentes autorizadas, resultados comparados con versión activa, revisión, publicación atómica, identificador inmutable de versión usada y rollback auditado. La prueba no cambia el prompt en servicio. El texto exacto operativo y las fuentes privadas no se registran en Git ni logs indiscriminados.

## Gates, decisiones pendientes y no alcance

MR-052 arquitectura/seguridad → MR-053 documentos y MR-054 FAQ → MR-055 consulta RAG → MR-056 prompt/laboratorio → MR-057 validación → MR-046/G4. El diseño puede adelantarse; implementación tras G1/G2/G3. El núcleo MVP de ticket/parte/SLA (G3) no depende del agente. Entrega del agente previa a la apertura real planificada en G4 (DEC-014: el laboratorio de ingeniería es la funcionalidad de pruebas de prompt, no un entorno de infraestructura separado), bloqueada si no se aprueba proveedor/política/controles; mantener feature flag deshabilitada hasta aceptación. No hay autorización para activar agentes, contratar proveedor ni transferir documentos por este ADR.

Validación por ingenieros con casos representativos Backhaul/FTTH y distintas zonas. Medir cobertura y exactitud de citas (incluida ausencia de fuentes), calidad técnica, contradicciones, recuperación de versiones, tiempos y coste; umbrales a acordar y registrar antes de probar. Pruebas negativas: acceso cruzado, documentos retirados y links, carga no válida, instrucciones hostiles en fuentes/mensajes, intento de elevar permisos con prompt, publicación sin autorización y restauración. Exigir cero fugas o acciones no autorizadas y rollback/feature flag comprobados. Revisar preguntas no resueltas, utilidad y vigencia de fuentes con responsables. Documentar evidencia privada de pruebas, no corpus real ni detalles sensibles en repositorio público.

Pendiente de levantar con ingeniería: formatos/volumen de corpus, clasificación, propietarios/revisores, matriz de contratas, fuentes y vigencias, requisitos de proveedor/retención, evaluaciones representativas y criterios técnicos. No se afirma que ninguna de las funcionalidades nuevas esté construida, probada o desplegada.
