# ADR-0002 — Configuración territorial y SLA de infraestructura

**Fecha:** 2026-12-16 · **Estado:** requisito confirmado por propietario (DEC-010); diseño de implementación propuesto sujeto a levantamiento y pruebas.  
**Fuentes:** [BLUEPRINT](../../BLUEPRINT.md), [KB-001](../KNOWLEDGE_BASE_001.md), [especificación territorial/SLA](../PROJECT_MASTER.md), [MR-015–022](../BACKLOG.md).

## Contexto

Fibraport mantiene distintos ámbitos administrativos y operativos de red. Una zona puede contener varias infraestructuras (Backhaul/FTTH inicialmente) y cada tipo aparecer en varias zonas, con SLA distintos. Es necesario permitir parametrización desde administración sin modificar código. El ciclo de abonados queda fuera y es independiente.

## Decisión y propuesta de diseño

- **Confirmado:** panel editable de zonas, tipos de infraestructura y políticas SLA; múltiples asignaciones por zona e infraestructura. Catálogos y plazos no hardcoded. Sin dependencia de otras empresas.
- **Propuesto:** diferenciar jerarquía CCAA/provincia/localidad de agrupación operativa; relación N:M con vigencia; activos/tramos georreferenciados sujetos a ámbito, sin duplicar infraestructura física.
- Modelo de políticas y versiones inmutables al aplicarse, objetivos múltiples, calendarios y pausas, asignación por ámbito, tipo, severidad/actuación y contrato si se confirma.
- Resolución servidor: coincidencia explícita más específica, fallback deliberado y compatible, alerta de ausencia, ambigüedad bloqueada para cómputo definitivo (el aviso se registra). No inventar plazo. Snapshot del SLA aplicado a incidencia; cambio de regla no reinicia ni recalcula por defecto; excepciones autorizadas/auditadas.
- Separar ticket externo, incidencia, OT y parte. Una incidencia puede incluir múltiples OT y activos/tramos; los objetivos SLA responden al ciclo de incidencia y contrato, no al cierre parcial de una OT.
- Cómputo, notificaciones y escalados en servidor, independiente del navegador. Los tiempos, calendario, pausas, criterios y requisitos de contrato reales quedan pendientes de Q-007/Q-008.

## Alternativas descartadas o no preferidas

SLA global fijo, un SLA por provincia, un SLA por tipo de infraestructura codificado, duplicación de activos por zona y cómputo exclusivo en cliente. No resuelven variabilidad, vigencia, reproducibilidad ni auditoría.

## Consecuencias y aceptación

Requiere modelo específico (reutilizar pantallas/settings, permisos, calendario y activos de FieldFleet donde encajen), pruebas SQL/RPC y UI, y control de conflictos de asignación. Configurar dos zonas con Backhaul/FTTH, varias políticas, excepción municipal explícita, ausencia de regla, calendario/pausa, cambio de versión y multi-OT. Probar privacidad/roles y no publicar condiciones, mapas de red ni datos reales.

La definición de datos física y la precedencia exacta con solapamientos deben ratificarse con casos de Fibraport durante F2. La aprobación del requisito no acredita implementación.
