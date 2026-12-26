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

## Segunda pasada (25/12/2026, tras integrar avisos, parte y revisión, material e informes)

Misma evidencia: lectura del código y CI. Comunicaciones queda fuera: se estaba cambiando en paralelo.

| Recorrido (rol) | Hallazgo | Estado |
|---|---|---|
| Fichas de incidencia y de orden, lista de incidencias | «Sin permiso» y «sin empresa» se mostraban como un fallo con «Reintentar» o como «no existe» | Corregido: usan `cuerpoCargado` |
| Revisión de oficina (coordinación) | Al cambiar deprisa de estado, podía quedar la cola del anterior | Corregido |
| Informes (coordinación) | Volver a «Elige un informe» mientras cargaba dejaba la rueda girando; el error no se anunciaba | Corregido |
| Almacén (entrada, traslado, recuento, entrega, devolución) | Reenviar con la misma clave y otras series, u otro recuento, devolvía éxito sin anotar nada | Corregido (`supabase/tests/almacenes.sql`) |
| Recorrido de CI de las guías | Fallos intermitentes en «crear-cliente» y «personalizar-panel»: con el equipo cargado un clic vencía ya entregado y se repetía, saltando un paso | Corregido: un solo envío y se espera el resultado |
| Registro de avisos, parte y material por orden | Revisados sin defectos que corregir | — |

## Pendiente

- Android puede cerrar la aplicación mientras la cámara está abierta y esa foto se pierde (`retrieveLostData` sin tratar). Necesita teléfono real.
- Un conflicto de punto o ficha solo se resuelve descartando y volviendo a anotar; «Reintentar» vuelve a chocar.
- Crear incidencia u orden no lleva clave de repetición: si se pierde la respuesta, repetir puede duplicar.
- Cerrar sesión con cambios pendientes no avisa (se conservan para la misma persona).
- Volver de una ficha a su lista pierde búsqueda y filtros (navegación con `go`).
- Órdenes de trabajo no tiene buscador.
- Comunicaciones: sin auditar.
- Los recuentos anotados antes de la migración `20261231090000` no guardaron lo enviado: su reenvío se acepta como antes.
- El botón flotante de ayuda puede tapar el final de las fichas largas en el móvil (la revisión ya deja margen).
- Móvil real, lector de pantalla y volumen real (MR-046); firma de Android y prueba en teléfono (MR-041).

Ayuda: el botón flotante, el manual y «Guíame» ya se prueban en `test/services/manual_test.dart` y en el recorrido con sesión de la CI.

## Revisión del acceso (26/12/2026, MR-046)

- Observación web sin credenciales a 1363 × 936 CSS px: entradas de 48 px, control de visibilidad de 40 × 40 sin nombre accesible, recuperación de 223 × 32 y botón Entrar de 326 × 34; sin desbordamiento horizontal. La fuente del acceso en `main` y la última versión documentada desplegada coincide; no se verificó el SHA del binario servido.
- Corrección propuesta: nombre contextual en español para mostrar/ocultar la contraseña, objetivos de 48 unidades lógicas para acciones de acceso y borde de campos habilitados con el token existente de mayor contraste (estimación de 5,17:1 sobre el relleno, antes 1,12:1; falta medición renderizada del candidato). El icono no necesita aumentar de tamaño.
- Se incorpora al recorrido de CI una comprobación sin credenciales a 320, 390, 768 y 1440 CSS px: nombres, alternancia de estado, objetivo de al menos 44 × 44 y capturas. Pendiente de ejecutar la compilación, el recorrido y la prueba en dispositivo real. No se toca autenticación ni se despliega.
