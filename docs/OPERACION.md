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
