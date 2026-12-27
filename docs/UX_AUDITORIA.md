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

## Tercera pasada: deuda pendiente (27/12/2026)

| Recorrido (rol) | Hallazgo | Estado y evidencia |
|---|---|---|
| Mi trabajo (técnico) | Si Android cerraba la aplicación con la cámara abierta, la foto se perdía | Corregido (`retrieveLostData`), probado con una cámara simulada. **Falta teléfono real** |
| Mi trabajo (técnico) | Un conflicto de punto o ficha solo se resolvía descartando y volviendo a anotar | Corregido: enseña lo que hay en el servidor y «Usar la mía» con confirmación (`test/services/cola_campo_test.dart`) |
| Crear incidencia u orden (coordinación) | Repetir tras perder la respuesta podía duplicar | Corregido: identificador por formulario; el repetido no duplica |
| Cerrar sesión (todos) | No avisaba de los cambios sin enviar | Corregido: aviso antes de cerrar |
| Incidencias, órdenes, red, contratas, comunicaciones | Volver de una ficha perdía búsqueda y filtros | Corregido por persona y empresa, hasta recargar la aplicación. Incluye el estado elegido en la revisión de oficina |
| Órdenes de trabajo | Sin buscador | Corregido |
| Comunicaciones | Sin auditar; en el móvil un error de carga dejaba sin vuelta atrás y «Desvincular» no preguntaba | Auditada (código y capturas) y corregidos ambos |
| Móvil, todos | El botón flotante de cada pantalla quedaba **oculto tras la barra inferior** | Corregido y comprobado en el recorrido |
| Móvil, todos | La pestaña de ayuda tapaba datos | Corregido: botón en la fila superior por debajo de 600 px; desde 600 px el contenido deja hueco a la pestaña lateral |
| Panel, operaciones, avisos, barra inferior, plazos, proyectos, tarea | Palabras partidas, textos recortados y controles superpuestos a 320–390 px | Corregido |

## Revisión independiente (27/12/2026)

| Defecto | Corrección |
|---|---|
| Un ticket ya convertido por otra persona daba por creada una incidencia inexistente | Solo el identificador propio cuenta como alta repetida |
| «Usar la mía» pisaba una ficha devuelta sin enseñar el motivo | Se enseña el motivo y lo propio se guarda como borrador, sin entregar |
| Al confirmar se recalculaba sobre qué se escribía | Se usa lo que se enseñó |
| Un cambio rechazado anterior podía pisar al reciente ya enviado | Se conserva, marcado, y solo se puede descartar |
| Repetir un alta ignoraba el proyecto de la orden y dejaba el plazo del primer intento sin avisar | El proyecto se actualiza; el plazo aplicado se conserva y se avisa |
| La foto rescatada se perdía si fallaba al guardarse | Sigue apuntada y se reintenta al volver a abrir |

## Matriz por módulo, ancho y perfil

Capturas del recorrido con sesión de la CI (datos sintéticos), antes y después. «A» es administración y «T» técnico. Solo existen esas dos cuentas de prueba: **coordinación e ingeniería no se han recorrido con su propio perfil**.

| Módulos | 320 (A, T) | 390 (A, T) | 768 (A) | 1440 (A) |
|---|---|---|---|---|
| Acceso y recuperación | Sí | Sí | Sí | Sí |
| Panel, operaciones, avisos, ayuda | Sí | Sí | Sí | Sí |
| Mi trabajo y orden de campo | Sí | Sí, con sin cobertura | Sí | Sí |
| Incidencias, órdenes, cuadrillas, preventivo, planificación, revisión | Sí | Sí | Sí | Sí |
| Comunicaciones, mensajes, canales | Sí | Sí, con respuesta y nota | Sí | Sí |
| Proyectos, tareas, calendario | Sí | Sí | Sí | Sí |
| Red, zonas, plazos, ingeniería, IA, partidas | Sí | Sí | Sí | Sí |
| Clientes, contratas, catálogo, inventario, equipos | Sí | Sí | Sí | Sí |
| Equipo, roles, ajustes, auditoría, informes, plantillas, archivos | Sí | Sí | Sí | Sí |

El técnico recibe «No tienes permiso» (o vuelve a su trabajo con un aviso) al abrir por dirección las pantallas que no le corresponden.

## Veredicto (FRONTEND DESIGN AUDIT 002)

**PENDIENTE DE VALIDACIÓN.** No quedan P0 ni P1 conocidos en lo recorrido, pero no hay evidencia de teléfono real, lector de pantalla, zoom del 200 %, teclado completo ni volumen real.

## Pendiente

- Los recuentos anotados antes de la migración `20261231090000` no guardaron lo enviado: su reenvío se acepta como antes.
- El recorrido anota a veces en la consola el aviso del service worker (4 s) y una excepción sin nombre del compilado en pestañas de proyecto; ya ocurrían en la rama principal.
- Móvil real (incluida la foto rescatada), lector de pantalla y volumen real (MR-046); firma de Android y prueba en teléfono (MR-041).

Ayuda: el botón flotante, el manual y «Guíame» ya se prueban en `test/services/manual_test.dart` y en el recorrido con sesión de la CI.

## Revisión del acceso (26/12/2026, MR-046)

- Observación web sin credenciales a 1363 × 936 CSS px: entradas de 48 px, control de visibilidad de 40 × 40 sin nombre accesible, recuperación de 223 × 32 y botón Entrar de 326 × 34; sin desbordamiento horizontal. La fuente del acceso en `main` y la última versión documentada desplegada coincide; no se verificó el SHA del binario servido.
- Corrección propuesta: nombre contextual en español para mostrar/ocultar la contraseña, objetivos de 48 unidades lógicas para acciones de acceso y borde de campos habilitados con el token existente de mayor contraste (estimación de 5,17:1 sobre el relleno, antes 1,12:1; falta medición renderizada del candidato). El icono no necesita aumentar de tamaño.
- Se incorpora al recorrido de CI una comprobación sin credenciales a 320, 390, 768 y 1440 CSS px: nombres, alternancia de estado, objetivo de al menos 44 × 44 y capturas. Pendiente de ejecutar la compilación, el recorrido y la prueba en dispositivo real. No se toca autenticación ni se despliega.
