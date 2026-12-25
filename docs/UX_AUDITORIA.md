# Auditoría UX por recorridos (MR-041 y MR-046)

Revisión de partida `b72a548`, 25/12/2026. Alcance: circuitos ya existentes. **Evidencia: lectura del código** y las pruebas de la CI; no se ha probado en un teléfono real ni con lector de pantalla.

Patrones de referencia, tomados del módulo de IA y de sus piezas comunes (`configuracion_comun.dart`): `cuerpoCargado` (sin empresa, sin permiso, error con «Reintentar», cargando), estado vacío con la siguiente acción, `aplicarCambio` (rechazo explicado), confirmación antes de lo irreversible, avisos como región viva y permisos decididos en el servidor.

| Recorrido (rol) | Hallazgo | Estado |
|---|---|---|
| Cualquier ventana de formulario | Un toque fuera, «atrás», Esc o arrastrar la hoja perdía lo escrito | Corregido: pregunta antes de descartar (`test/widgets/formulario_test.dart`) |
| Cualquier ventana de formulario | Cerrarla mientras guardaba no actualizaba la pantalla e invitaba a repetir | Corregido |
| Mi trabajo (técnico) | La cola no decía de qué orden era cada cambio ni qué se había anotado: «Descartar» un conflicto se hacía a ciegas | Corregido |
| Mi trabajo (técnico) | Al cambiar de empresa, las fotos pendientes se enviaban a la nueva y se rechazaban | Corregido |
| Mi trabajo (técnico) | Una sesión caducada marcaba el cambio como rechazado («ya no está a tu cargo») | Corregido: se conserva y se reintenta |
| Mi trabajo (técnico) | Si fallaba el guardado en el teléfono, el cambio podía enviarse igualmente y repetirse | Corregido |
| Mi trabajo (técnico) | Con las órdenes caducadas, la ficha decía que ya no eran suyas | Corregido |
| Órdenes (coordinación) | Filtro activo invisible y «Aún no hay órdenes» con filtro; error sin reintento; letra de 10–11 | Corregido |
| Planificación (coordinación) | Guardia o ausencia eliminada de un toque | Corregido: confirmación |
| Todas | El aviso de «Sin conexión» no se anunciaba | Corregido |

## Pendiente

- Android puede cerrar la aplicación mientras la cámara está abierta y esa foto se pierde (`retrieveLostData` sin tratar). Necesita teléfono real.
- Un conflicto de punto o ficha solo se resuelve descartando y volviendo a anotar; «Reintentar» vuelve a chocar.
- Crear incidencia u orden no lleva clave de repetición: si se pierde la respuesta, repetir puede duplicar.
- Cerrar sesión con cambios pendientes no avisa (se conservan para la misma persona).
- Volver de una ficha a su lista pierde búsqueda y filtros (navegación con `go`).
- Órdenes de trabajo no tiene buscador.
- Las fichas de incidencia y de orden no distinguen «sin permiso» como `cuerpoCargado` (segunda pasada, al integrar el circuito operativo).
- Pantallas nuevas de avisos/parte/revisión, materiales, informes y comunicaciones: sin auditar hasta que estén integradas.
- Móvil real, lector de pantalla y volumen real (MR-046); firma de Android y prueba en teléfono (MR-041).

Ayuda: el botón flotante, el manual y «Guíame» ya se prueban en `test/services/manual_test.dart` y en el recorrido con sesión de la CI.
