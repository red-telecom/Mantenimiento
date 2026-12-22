# Mantenimiento Red · Especificación territorial, infraestructura y SLA

**Proyecto:** Mantenimiento Fibraport / Mantenimiento Red  
**Repositorio:** red-telecom/Mantenimiento  
**Fecha de revisión:** 2026-12-16  
**Estado:** definición funcional y preparación de infraestructura; no se acredita un entorno operativo ni funcionalidades adaptadas en producción.

El [BLUEPRINT](../BLUEPRINT.md) es el documento maestro canónico y punto de entrada; [KB-001](KNOWLEDGE_BASE_001.md) conserva el proceso y las decisiones. Este documento desarrolla la especificación territorial y SLA; los [ADR](adr/) conservan las decisiones técnicas, el [roadmap](../roadmap.md) las fases y [BACKLOG](BACKLOG.md) los pendientes. Mantenerlos coherentes; distinguir lo confirmado de lo propuesto, lo implementado de lo probado y lo desplegado.

## 1. Alcance y decisiones del propietario

- Plataforma de uso interno de Fibraport, empresa independiente. No es un SaaS multiempresa destinado a comercialización.
- El núcleo inicial es el mantenimiento **preventivo y correctivo de infraestructura de fibra**, incluyendo **Backhaul y FTTH**.
- Instalaciones y averías de abonados podrán incorporarse como módulos independientes en el futuro. Sus ciclos de vida, reglas y estados no se deben mezclar con averías de infraestructura.
- No integrar ni depender de Dealer, Vicestream ni de otras plataformas de Red Telecom. Cualquier conector futuro requiere decisión expresa. Usuarios, credenciales, datos e infraestructura serán autónomos.
- No incorporar casos de abonado, CRM de abonados ni facturación comercial al MVP por defecto.
- Se permite reutilizar FieldFleet como base candidata, sujeto a validar el código y las condiciones de su licencia Elastic License 2.0. Mantener atribución y avisos, e identificar las modificaciones. Si el servicio se aloja o gestiona por otra entidad para terceros, resolver la compatibilidad con la licencia.
- Ocultar por configuración módulos heredados ajenos al uso operativo; evitar eliminar componentes innecesariamente o replicar otros sistemas.
- Nombre comercial y visible definitivo: **MantenimientoRed** (sin espacio). Castellanización integral es-ES y sustitución de marca comercial heredada en superficies habilitadas, sin alterar ni ocultar licencia, copyright, atribución ni avisos obligatorios (DEC-012, MR-014/MR-051).

- Base de conocimiento del agente técnico alimentada por ingeniería con documentación y FAQ; se recomienda editor de prompt funcional, permisos, versiones, entorno de pruebas y publicación controlada. Ámbitos territoriales e infraestructuras como filtros de autorización/búsqueda, no sustituyen SLA configurados. Ver [ADR-0003](adr/0003-agent-knowledge.md); MR-052–057.

## 2. Modelo territorial, infraestructura y SLA (decisión 2026-12-16)

### Requisito confirmado

El administrador debe poder crear, editar y gestionar desde un panel las zonas territoriales de mantenimiento y los tipos de infraestructura que mantiene en ellas, y configurar uno o varios SLA para sus distintas combinaciones. Un mismo tipo de infraestructura puede existir en múltiples zonas, y una zona puede tener varios tipos de infraestructura y condiciones SLA diferentes. **No codificar plazos SLA, zonas ni catálogos de infraestructura como constantes del programa.**

Tipos iniciales confirmados: Backhaul y FTTH. El catálogo debe admitir nuevos tipos sin redefinir el flujo base.

### Diseño propuesto para validación

**Configuración → Zonas**
- Jerarquía geográfica de referencia: comunidad autónoma → provincia → municipio/localidad; admitir ámbitos y zonas operativas definidas por el administrador, con uno o varios municipios/tramos, sin forzar a que una cuadrilla coincida con los límites administrativos.
- Identificador, nombre, tipo/nivel, padre cuando proceda, vigencia/estado, ámbito geográfico y responsables si se utilizan. Impedir incoherencias de jerarquía.
- Diferenciar geografía administrativa y zona operativa de mantenimiento. Si una infraestructura atraviesa varias zonas, permitir delimitar partes/tramos mantenibles y definir quién es responsable sin duplicar el activo.

**Configuración → Tipos de infraestructura**
- Catálogo editable, con Backhaul y FTTH como valores iniciales. Cada tipo puede tener subtipos de activos, formularios, requisitos de evidencia y planes de mantenimiento particulares.
- Distinguir tipo de infraestructura de tipo de activo. Ejemplos no exhaustivos: Backhaul (nodos, enlaces/tramos, cámaras, empalmes); FTTH (nodos, OLT/PON, feeders, distribución, splitters, CTO, fibras y puertos). Validar el inventario real antes de fijar taxonomía y campos.
- Relación muchos-a-muchos zona ↔ tipo de infraestructura, con vigencia, responsable y alcance; una zona puede incluir Backhaul y FTTH y cada uno utilizar sus propios SLA. Conservar históricos cuando se desactiva una asignación.

**Configuración → Acuerdos de nivel de servicio (SLA)**
- Catálogo de políticas SLA versionadas. Definir nombre, vigencia, calendario (24/7 o franja/hábiles según acuerdo), zona horaria, prioridad/severidad, tipo de intervención, reglas de pausa/reanudación autorizadas y uno o varios objetivos (respuesta, atención in situ si procede, restablecimiento, resolución definitiva; cada objetivo configurable y no necesariamente aplicable).
- Asociar políticas a zona(s) + infraestructura(s) + criterios adicionales cuando sea necesario: severidad/prioridad, tipo de intervención y contrato/operador, si existen y se confirman. No presuponer que toda la red de una provincia tiene un solo SLA ni que dos contratos tienen la misma obligación.
- Permitir crear, editar, clonar, activar, desactivar y programar la vigencia de políticas y asignaciones; registrar actor, fecha y motivo de cambios.
- Diseñar selección determinista: una regla explícita en la zona e infraestructura prevalece sobre una regla general compatible; niveles geográficos amplios solo actuarán como fallback si la administración lo ha configurado deliberadamente. Evitar precedencia silenciosa ante zonas solapadas o reglas igualmente específicas: detectar ambigüedad y exigir resolución.
- Al registrar una incidencia, resolver zona/infraestructura y política aplicable en servidor, conservar la versión/objetivos de SLA y el contexto aplicados. Cambiar una política no debe recalcular retroactivamente ni reiniciar los relojes de incidencias abiertas por defecto. Toda excepción requiere permiso y motivo auditado.
- Si no existe asignación SLA válida, mostrar «SLA sin configurar» como estado explícito y avisar al responsable; no inventar un plazo ni etiquetar como cumplimiento. Permitir registrar la incidencia para evitar perder avisos y exigir validación antes de tratarla como cubierta por SLA.
- Mostrar vencimientos por objetivo, tiempo restante, estado/en riesgo/incumplido, escalados y trazabilidad de pausas. Computar plazos en servidor con calendario y zona horaria; sin depender del navegador abierto.
- Alertas y escalado configurables; informe de cumplimiento por territorio, infraestructura, política, severidad y periodo.

**Ejemplo exclusivamente ilustrativo, sin compromisos contractuales reales:**

| Zona | Tipo | Política asignada |
|---|---|---|
| Provincia A | Backhaul | SLA-BH-A; severidades y plazos configurados |
| Provincia A | FTTH | SLA-FTTH-A; distintos plazos |
| Municipio B, dentro de Provincia A | FTTH | SLA-FTTH-B; excepción específica deliberada |
| Provincia C | Backhaul | SLA-BH-C |
| Provincia C | FTTH | SLA-FTTH-C |

Los valores de tiempo, calendarios y escalados concretos no están definidos; se introducirán en el panel por usuarios autorizados. No incluir datos de contratos/clientes ni elementos de red reales en este repositorio público.

### Entidades conceptuales (no esquema SQL definitivo)

- **Zona**: jerarquía administrativa y/o ámbito operativo.
- **Tipo de infraestructura**: catálogo ampliable.
- **ZonaInfraestructura**: cobertura de un tipo en una zona; permite N:M y vigencia.
- **Activo o tramo**: elemento de red georreferenciado con tipo, relaciones, historial, identificadores y alcance de mantenimiento.
- **PoliticaSLA / VersionSLA / AsignacionSLA**: objetivos, calendario, criterios de aplicación y vigencia independientes de las incidencias.
- **Incidencia / SLAAplicado / ObjetivoSLA**: clasificación y snapshot de la versión aplicable, instantes, cómputo, pausas, escalado y resultado.
- **OrdenTrabajo**: una incidencia puede tener una o varias OT; también puede existir OT preventiva autónoma. La hora de resolución de una OT no implica automáticamente resolución de toda la incidencia.
- **PlanMantenimiento**: preventivo por activo/tramo/infraestructura, con periodicidad, formularios, generación de OT y registro de anomalías.
- **Cuadrilla, técnico, calendario y material**: recursos compartidos por flujos autorizados.

## 3. Módulos operativos propuestos

1. **Operaciones / centro de control:** incidencias, prioridades, reloj SLA, afectación, OT, mapa, asignación, estado y alarmas.
2. **Inventario de red / GIS:** activos, nodos, tramos, topología, relaciones y ubicaciones; altas/ediciones/importación/exportación e histórico según permisos.
3. **Mantenimiento preventivo:** planes, calendarios, inspecciones, OT automáticas, anomalías y estado de mantenimiento.
4. **Planificación y técnicos:** cuadrillas, zonas, disponibilidad, agenda, tareas, movilidad, formularios, mediciones, fotos, partes y cierre, con capacidad offline fiable para los flujos que la apertura real requiera.
5. **Almacén:** materiales, consumos por OT, equipos, seriales, devolución y transferencias, incluyendo stock de furgonetas si procede.
6. **Informes:** SLA, reincidencia, tiempo de respuesta/restablecimiento, preventivos pendientes, carga y trazabilidad por zona e infraestructura.
7. **Configuración:** estructura territorial, catálogo de infraestructura/activos, SLA, severidades, calendarios, permisos, formularios, tipos de actuación y parametrización.

### Circuito de ticket, subcontrata y oficina (proceso confirmado)

La operativa comunicada por el propietario se conserva en [KB-001, secciones 2–4](KNOWLEDGE_BASE_001.md): entrega anticipada de material, recepción de correo/ticket con ID externo obligatorio, asignación a contrata, parte/fichero ejecutado, material propio o entregado, revisión, mapeo entre dos catálogos de partidas que pueden no coincidir y generación del fichero final por oficina. Preservar el aviso original y la realidad documentada por separado; incidencias/OT/partes pueden tener relaciones múltiples. No inventar columnas, tarifas o reglas contractuales. Véanse MR-023…037 del backlog y G3. El circuito conserva el SLA de la incidencia sin confundirlo con las horas de una OT o de la revisión.

### Flujos de negocio (propuestos)
- Correctivo: aviso/detección → identificación de zona, infraestructura, elemento y afectación → clasificación/severidad → SLA aplicable → asignación de una o varias OT → diagnóstico, mediciones, material y reparación → restitución → validación de evidencias → cierre de incidencia y métricas.
- Preventivo: activo/tramo y plan → vencimiento → OT programada → checklist/inspección y mediciones → corrección o incidencia vinculada → registro de próxima inspección.
- El técnico ve sus intervenciones y plazos; el coordinador ve las incidencias completas y puede reasignar según permisos. La administración mantiene los catálogos y las políticas.

## 4. Infraestructura y base tecnológica

- Base heredada: FieldFleet, Flutter/Dart, Supabase/PostgreSQL, Storage, Realtime y Edge Functions. Aún requiere adaptación empresarial y validación funcional.
- Instalación directa en el VPS definitivo activo/vacío según propietario, sin otro entorno intermedio (DEC-014). El acceso por Claude Code/MCP aún no está verificado. Infraestructura acordada: consultar [ADR-0001](adr/0001-infrastructure.md), que documenta VPS, dominio, stack propuesto y pasos de seguridad. Todavía no se afirma ninguna instalación ni puesta en producción.
- Pruebas y producción deben estar separados. No guardar datos, credenciales ni secretos en Git. Administración del entorno privada. Mantener permisos por ámbito y rol también en el backend/RLS.
- Antes de habilitar datos reales: instalación reproducible, migraciones versionadas, CI y pruebas de aislamiento, validación de autorizaciones, gestión segura de evidencias, backups cifrados fuera del servidor, restauración probada y rollback. Hallazgos de seguridad detallados deben mantenerse privados.
- No confundir código de origen con funcionalidad aceptada: la auditoría inicial fue estática, sin ejecución de Flutter/Supabase ni E2E.

## 5. Hitos y criterios de aceptación

Consultar el [roadmap integral (F0–F5)](../roadmap.md) y [registro de 57 tareas](BACKLOG.md), que sustituyen la secuencia resumida inicial: fundamentos → FieldFleet seguro → configuración territorial/SLA (MR-015–022) → vertical ticket/parte/material/mapeo/fichero final (MR-023–037) → operativa avanzada, preventivo y agente técnico → aceptación en VPS definitivo preoperativo y apertura real autorizada (DEC-014). Esta especificación no constituye un segundo roadmap.

Pruebas mínimas del requisito territorial/SLA:
- Configurar dos zonas con Backhaul y FTTH, asignar políticas distintas y comprobar que cada incidencia recibe la correcta.
- Crear excepción de municipio explícita; verificar fallback configurado de provincia y CCAA. Detectar solapamientos ambiguos; no seleccionar arbitrariamente.
- Prioridades/calendarios y múltiples objetivos por política, cómputo de pausas auditadas y alertas sin sesión de usuario activa.
- Cambiar una política y verificar que una incidencia anterior preserva SLA/versionado y que nuevas incidencias aplican la versión vigente.
- Detectar ausencia de SLA, impedir acceso no autorizado y verificar histórico de configuración.
- Verificar incidencia multi-OT y multi-tramo sin duplicar tiempos ni cerrar automáticamente la incidencia por cierre parcial.
- Verificar preventivo que detecta anomalía y genera correctivo vinculado; distinguir ambos compromisos.

## 6. Pendientes de levantamiento

- Inventario existente y formatos: GIS/KML/KMZ, hojas de cálculo u otro sistema; modelar topología real y datos legítimamente disponibles.
- Zonas reales y su estructura operativa; contratos de mantenimiento, tipos de intervención, severidades y objetivos del SLA por combinación.
- Quién notifica/valida averías, cómo funciona coordinación con operadores y cómo gestionar afectación simultánea de infraestructuras.
- Política de calendario, pausas, escalado y reapertura de SLA; definir instantes exactos de cada objetivo.
- Roles de administración/coordinación/técnicos, cuadrillas, formularios, mediciones, protocolos, acceso externo si procede (no aprobado por defecto).
- Identificación final de VPS efectivo, permisos, DNS, pruebas y despliegue; consultar ADR-0001.

## 7. Registro de decisiones y cambios

| Fecha | Decisión / estado | Referencia |
|---|---|---|
| 2026-12-16 | Infraestructura y dominio iniciales, pendientes de activación/verificación | ADR-0001 |
| 2026-12-16 | Uso interno de Fibraport; independencia de Dealer/Vicestream. Mantenimiento de infraestructura como núcleo; instalaciones/averías de abonados extensibles como módulos separados | Confirmado por propietario |
| 2026-12-16 | Backhaul y FTTH; zonas administrativas y operativas, varios tipos de infraestructura por zona, varios SLA parametrizables por combinación | Confirmado por propietario; diseño detallado propuesto |

Actualizar este documento con cambios confirmados, dependencias, hitos y referencias a pruebas/PR/releases cuando existan. No insertar información privada ni describir vulnerabilidades no resueltas en abierto.
