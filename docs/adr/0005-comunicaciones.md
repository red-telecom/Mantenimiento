# ADR-0005 — Comunicaciones multicanal

**Estado:** aceptada (23/12/2026) · **Tareas:** MR-062, MR-063 · **Requisito:** DEC-015

## Contexto

Técnicos y contratas escriben por WhatsApp y Telegram. Hace falta una sola bandeja para quien coordina, con el agente de ingeniería que ya existe, y sin que una cuenta personal o un teléfono den acceso a la información de la red.

## Decisiones

- **Un núcleo y un adaptador por canal.** Contactos, conversaciones, mensajes, adjuntos, entregas y asignaciones viven en las tablas `com_*`. WhatsApp y Telegram solo saben enviar, recibir y descargar ([`canales.ts`](../../supabase/functions/comunicaciones/canales.ts)). Pasar a la API oficial de WhatsApp Business es escribir otro adaptador, como se hizo con el correo.
- **WAHA propio para WhatsApp.** Contenedor dedicado, versión fijada por huella, sin puertos publicados, en una red interna que solo comparte con las funciones. La clave se guarda como huella; los avisos llegan firmados. No es la conexión oficial: WhatsApp puede suspender el número. Por eso se usa uno dedicado y no se intenta eludir ningún límite.
- **Una conversación por contacto,** aunque use los dos canales. Dos identidades solo se juntan cuando la misma persona las verifica con un código de un solo uso; nunca por nombre o teléfono.
- **Quien no está identificado no recibe información.** Se guarda lo que escribe, se le contesta como mucho una vez al día con un texto fijo y queda pendiente de una persona.
- **Una sola voz.** La conversación la lleva el agente, una persona o nadie. Responder es asumir: lo que el agente tuviera en cola se cancela. El agente no cierra incidencias, no aprueba partes ni mueve material.
- **La nota interna no tiene canal.** La base de datos no permite que una nota lo lleve, así que no hay forma de enviarla.
- **Cola en la base de datos.** El identificador del mensaje lo pone la aplicación: repetir no duplica. Hay límites por minuto, hora y día. Si no se sabe si un mensaje llegó, queda «sin confirmar» y decide una persona.
- **Mismos permisos y mismo consumo.** El agente responde con los permisos actuales de la persona vinculada, con la misma biblioteca e instrucciones. Cada operación de IA guarda canal y conversación; un mensaje repetido no se cobra dos veces.
- **Notas de voz.** La transcripción es una función más de la administración de IA, apagada hasta asignarle un modelo que admita audio.
- **Fuera por defecto:** grupos, difusiones y envíos masivos.

## Correo (25/12/2026)

- **Otro adaptador** ([`buzon.ts`](../../supabase/functions/comunicaciones/buzon.ts)): IMAP en solo lectura y SMTP. Misma bandeja, cola, límites, asignación y permisos. La cuenta está en el `.env` del servidor, como la del correo de avisos.
- **El remitente no identifica.** Una dirección nunca se verifica (lo impide la base de datos): no hay código, el agente no contesta por correo y no sale ninguna respuesta automática. Una persona contesta, solo al remitente.
- **Contenido no fiable.** Del HTML solo se guarda el texto; los ficheros se reconocen por su contenido; el original se conserva como `.eml` para descargar.
- **Sin duplicados.** Se recuerda el último correo leído y cada uno se reconoce por su identificador y remitente. Si el buzón renumera, se busca por fecha desde la conexión: el historial no se importa. Lo que la base de datos no admite entra como aviso con su original.
- **Estados.** El correo no confirma entrega ni lectura: queda «Enviado», o «No enviado» si el servidor lo rechaza o llega la devolución.
- **Hilos.** Se mantiene una conversación por contacto; la respuesta lleva el asunto y las cabeceras del último correo recibido. Varios asuntos de un mismo remitente comparten conversación y se vinculan a sus tickets.

## Consecuencias

- El contenido pasa por los servidores de cada canal. Cada uno se autoriza y se apaga por separado, y apagarlo conserva el historial.
- La sesión de WhatsApp entra en la copia cifrada y en la prueba de restauración.
- Una cuenta de cada canal en toda la instalación. Si hiciera falta una por empresa, hay que llevar la empresa en la dirección del aviso.
- La bandeja pregunta al servidor cada pocos segundos. Con muchos operadores a la vez convendrá pasar a avisos en directo.
