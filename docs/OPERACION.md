# Operación de MantenimientoRed

Los scripts están en [`deployment/mantenimientored/`](../deployment/mantenimientored/). En el servidor se ejecutan con `sudo` desde `/opt/mantenimientored/app/deployment/mantenimientored`.

## Alta de la primera cuenta

`sudo ./cuenta.sh` pide correo, nombre y contraseña. Al entrar por primera vez, la aplicación crea la empresa y deja a esa persona como propietaria. El resto entra por invitación. El registro público está cerrado.

## Copias

| Capa | Dónde | Cuándo | Protege de |
|---|---|---|---|
| Copia cifrada (restic) | Servidor | Diaria, 02:30 UTC | Borrados y errores de datos |
| Copia automática de OVH | Mismo proveedor | Diaria | Avería del servidor |
| Copia externa | Equipo del propietario | Diaria (propuesta) | Pérdida del servidor o de la cuenta del proveedor, borrado malicioso |

**Copia externa.** `traer-copia.ps1 -Destino <carpeta>` se ejecuta en el equipo de destino, que va a buscar el almacén ya cifrado. El servidor no tiene acceso a ese equipo, así que no puede alterar ni borrar lo que ya salió. Cada fichero se comprueba con su SHA-256 y se conservan las 30 últimas copias.

**Custodia de la clave.** Está en `/opt/mantenimientored/copias.clave`. Tiene que existir una segunda copia en el gestor de contraseñas del propietario. **No** se guarda en el equipo que recibe las copias, ni en Git, ni en un correo. Sin ella, la copia externa no sirve si se pierde el servidor.

**Objetivos propuestos, pendientes de confirmar:** perder como máximo 24 horas de datos y recuperar el servicio en 4 horas.

**Recuperar en un servidor nuevo:** instalar con `instalar.sh`, extraer la última `copias-*.tar` en `/opt/mantenimientored`, escribir la clave en `copias.clave` (permisos 600) y seguir `probar-restauracion.sh`, que restaura en una base aislada y compara el resultado. El paso completo a un servidor nuevo todavía no se ha ensayado.

## Correo

`sudo ./correo.sh` pide servidor, puerto, usuario, contraseña, remitente y el correo que recibe los avisos de fallo; `sudo ./correo.sh --probar correo@dominio` envía una prueba. El servicio de correo incluido con el dominio solo admite redirecciones: hace falta un buzón autorizado que ya exista.

## Salud

`comprobar.sh` se ejecuta cada 15 minutos. «tareas de la base» falla si una tarea programada ha fallado, está parada o, siendo de cada minuto, lleva diez sin ejecutarse. Justo después de instalar hay que esperar un minuto antes de lanzarlo a mano.

## Android

Cada CI compila un paquete de comprobación con firma de pruebas (artefacto `android-comprobacion`). No sirve para repartir: antes hay que crear la clave de firma definitiva, que custodia el propietario fuera de Git, y probarlo en un teléfono real.

## Rol de ingeniería

El rol «Ingeniería» escribe y publica conocimiento e instrucciones. Se asigna en Equipo. El agente sigue desactivado hasta autorizar un proveedor y cerrar MR-057.

Los PDF escaneados los lee el propio servidor (`reconocer.sh`, cada pocos minutos). Conviene revisar el texto leído antes de publicarlos.

## Inteligencia artificial

Se configura en Ajustes › Inteligencia artificial. Viene sin conexiones y con todas las funciones apagadas. Diseño y privacidad: [ADR-0004](adr/0004-ai-administration.md).

1. **Nombrar a quien presta el servicio:** `sudo ./operador-ia.sh correo`. Tiene que ser ya miembro. Solo quien está nombrado ve costes y tarifa. Nombrar a otra persona no retira a la anterior: hazlo con `--quitar`.
2. **Fijar la tarifa** en la pestaña «Servicio». Sin tarifa no se usan modelos de pago del servicio. Su valor no se escribe en este repositorio.
3. **Conectar:** nueva conexión y poner la clave en el panel; se comprueba al guardarla. Nunca por correo ni por chat.
4. **Autorizar y activar.** Quien administra decide si ese proveedor puede recibir información de la red.
5. **Habilitar modelos,** fijar el presupuesto del mes y activar cada función con sus modelos y límites.

**Clave de cifrado.** `IA_CLAVE` está en el `.env` del servidor y entra en la copia cifrada. Si se pierde o se cambia, hay que volver a escribir las claves de los proveedores.

**Tarea `mr-ia`,** cada 5 minutos: cambio de moneda, costes pendientes, catálogos y búsqueda por significado. Sin conexiones activas no llama a nadie. Lo que siga pendiente se anota a mano en «Servicio», con la factura del proveedor delante.

**Agente por WhatsApp y Telegram:** ver «Comunicaciones».

**Parar todo:** desactivar las conexiones. La aplicación sigue funcionando, con la búsqueda por palabras.

## Comunicaciones

WhatsApp, Telegram y el correo se gestionan en Ajustes › Canales de comunicación. Vienen apagados. Diseño: [ADR-0005](adr/0005-comunicaciones.md).

**WhatsApp.** Hace falta un número dedicado de la empresa. Conectar › escanear el código en el teléfono (Dispositivos vinculados) › Comprobar › activar. No es la conexión oficial y WhatsApp puede suspender el número: usarlo solo con personas de la operación y nunca para envíos masivos.

**Telegram.** Crear el bot con @BotFather, poner su clave en la pantalla y activar. La clave se guarda cifrada.

**Correo.** Hace falta un buzón propio para esto (no el de los avisos ni el de una persona) con acceso IMAP con TLS y SMTP con TLS, y que el proveedor admita entrar con usuario y contraseña (o contraseña de aplicación); OAuth no está contemplado. En el servidor: `sudo ./correo.sh --buzon` pide dirección, usuario, contraseña, servidor y puerto IMAP (993) y SMTP (587 o 465), y las guarda solo en el `.env`. Después, en la pantalla: Conectar › activar. Lee la bandeja de entrada cada minuto en solo lectura (no marca ni borra), solo lo llegado desde que se conectó. Para que las respuestas no acaben en correo no deseado, el dominio debe tener SPF, DKIM y DMARC. Cambiar la contraseña: repetir la orden y pulsar Comprobar. El buzón sigue siendo el archivo de referencia: su conservación y copia son del proveedor.

**Cada persona** vincula su cuenta en Mi perfil o en Ingeniería, con un código de un solo uso. Si pierde el teléfono, quien atiende retira la vinculación en la ficha del contacto y el corte es inmediato.

**Si deja de funcionar,** la aplicación avisa a quien administra los canales y reintenta sola. Comprobar y Reiniciar están en la pantalla. En el servidor: `journalctl -u mr-comunicaciones` y `docker compose logs waha`. Si pide código otra vez, el teléfono ha cerrado la sesión: volver a vincular.

**Actualizar WAHA.** La versión está fijada por huella en `docker-compose.mr.yml`. Cambiarla en una PR; la CI comprueba con esa imagen que arranca y guarda la configuración. Antes de instalar, hacer copia. Volver atrás es volver a la huella anterior.

**Copias.** La sesión de WhatsApp está en `volumes/waha` y entra en la copia cifrada; el contenedor se congela un instante para copiarla entera. Tras restaurar en otro servidor no dejar los dos encendidos: WhatsApp cerraría la sesión.

## Ayuda y asistente

El manual está en `supabase/functions/_shared/manual.json` y se publica con la aplicación. Cada PR que cambia una pantalla actualiza su artículo y añade la novedad; si nadie lo va a notar, un commit lleva «Ayuda: sin cambios visibles». Los pasos de «Guíame» buscan los controles por su texto: si se renombra un botón, hay que cambiarlo también en el manual. El recorrido de la CI ejecuta las guías.

**Asistente con IA.** Ajustes › Inteligencia artificial › función «Asistente de la ayuda»: elegir modelo, límites y activar. Solo recibe la pregunta, la pantalla y los artículos que esa persona puede ver; nunca datos de la red. Al desactivarlo quedan el manual y la búsqueda.

## Puesta en marcha

Ajustes › «Puesta en marcha» (solo administración) comprueba en el servidor lo configurado y enlaza a cada pantalla. La copia, la prueba de restauración y `correo.sh --probar` se anotan en la base de datos al terminar bien; hasta la primera ejecución salen como pendientes. Lo que no puede comprobar (copia externa, entrega del correo, avisos de fallo, conformidad) queda «A comprobar a mano».
