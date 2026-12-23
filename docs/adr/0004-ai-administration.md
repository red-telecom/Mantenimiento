# ADR-0004 — Administración de la inteligencia artificial

**Fecha:** 2026-12-22 · **Estado:** aceptado e implementado; sin proveedores conectados.  
**Referencias:** [ADR-0003](0003-agent-knowledge.md), [BACKLOG](../BACKLOG.md) MR-058 a MR-061.

## Decisiones

1. **Una sola puerta.** Solo la función `ia` del servidor habla con los proveedores. Hay un adaptador para cada uno: OpenRouter (principal), OpenCode Go, OpenAI, Anthropic, Google Gemini, DeepSeek y cualquier servicio con API compatible. Ningún modelo está escrito en el código: salen del catálogo del proveedor.
2. **Claves.** Se cifran con AES-256-GCM y una clave que está en el servidor, fuera de la base de datos. Cada una queda ligada a su conexión. La aplicación solo recibe los cuatro últimos caracteres. Al cambiar la dirección de un servicio compatible se borra la clave.
3. **Dos permisos distintos.** Una conexión no se usa si no está **activa** y **autorizada para información de la red**. La autorización la da quien administra la plataforma, no quien presta el servicio de IA. Si este cambia después las condiciones de privacidad, hay que volver a autorizarla. Lo marcado «Solo para ingeniería» no se envía nunca.
4. **Orquestación.** Cada función tiene sus modelos por orden, preferencia por gratuitos, permiso para pasar a modelos de pago, capacidades exigidas y límites de tokens, tiempo y coste. Solo se prueban los modelos de esa lista.
5. **Límites que se cumplen.** Antes de llamar se reserva el coste máximo posible, de una en una por empresa. Si no cabe en el límite de la petición, de la función o del mes, no se llama. Sin presupuesto mensual, solo se usan modelos gratuitos.
6. **Coste conocido o pendiente.** Se guarda el que comunica el proveedor. Si no lo comunica, la operación queda pendiente y cuenta por su máximo. OpenRouter se consulta después de forma automática; los demás se anotan a mano. Los precios de catálogo sirven para limitar, nunca como coste cobrado. Un error 500 o 502 del proveedor puede haberse cobrado y también queda pendiente.
7. **Tarifa.** Las conexiones **del servicio** se facturan multiplicando el coste efectivo por la tarifa vigente al empezar la petición. La tarifa se configura en la instalación y su valor no se publica aquí. Cambiarla no afecta a lo anterior. Las conexiones **propias** no generan cargo: las factura el proveedor.
8. **Quién ve el dinero.** El coste de adquisición, la tarifa y el margen solo los ve quien presta el servicio, nombrado desde el servidor. Quien administra la plataforma ve el importe facturable y se le indica que lleva aplicada la tarifa del servicio. La base de datos lo impone; no depende de ocultar pantallas. Límite conocido: con el importe, el modelo y los tokens de una operación, que se enseñan a propósito, y los precios públicos del proveedor se puede estimar la tarifa. Evitarlo exigiría ocultar el modelo o los tokens a quien paga.
9. **Conversión.** Los costes en dólares se pasan a euros con el cambio de referencia diario del Banco Central Europeo. Se guardan la moneda original, el cambio y su fecha.
10. **La IA propone.** Redacta con fuentes citadas, propone clasificación e informes. No cambia incidencias, plazos ni la red. Una cita que no corresponde a una fuente enviada se elimina.

## Riesgo aceptado

La dirección de un servicio compatible se comprueba en cada uso, pero el nombre se resuelve otra vez al conectar. El riesgo es bajo: se exige HTTPS con certificado válido para ese nombre, no se siguen redirecciones y solo la escribe quien administra.

## OpenCode Go

El adaptador sigue su API oficial y separa lo incluido en la suscripción de lo cobrado aparte. **Está bloqueado para este servicio.** Sus condiciones, consultadas el 22/12/2026, lo destinan a agentes de programación y al uso interno de quien se suscribe, sin beneficio de terceros ni reventa. La base de datos impide activarlo hasta anotar una autorización por escrito de OpenCode.

## Modelos gratuitos y retención

Solo se usan proveedores que no conservan lo enviado ni entrenan con ello. El 23/12/2026, de los 17 modelos gratuitos de OpenRouter solo uno de texto cumplía esa condición, y estaba saturado. Por eso cada función prueba primero ese modelo y pasa a uno de pago con la misma garantía si no responde, no tiene la capacidad necesaria o se ha agotado. Admitir más gratuitos exige aceptar que el proveedor conserve los datos: es una decisión de quien es titular de la información.

El catálogo publica el precio mínimo de cada modelo. Si ningún proveedor con garantía lo ofrece a ese precio, el modelo se rechaza sin cargo y se pasa al siguiente.

## Origen

El panel de modelos de otro producto propio sirvió de referencia funcional: una ficha por proveedor con su estado y prueba, la clave que no se vuelve a mostrar y el consumo junto a sus límites. No se han traído código, datos, credenciales ni identidad. Se corrigieron tres cosas de aquel diseño: allí un coste sin comunicar contaba como cero, los intentos fallidos no se guardaban y dos peticiones a la vez podían superar el límite.

## Consecuencias

- Los proveedores directos no publican precios en su API: hay que anotarlos para poder usarlos con límite.
- Perder la clave del servidor obliga a escribir de nuevo las claves de los proveedores; no se pierde nada más.
- La búsqueda por significado se calcula con un solo modelo. Cambiarlo rehace el índice poco a poco; mientras tanto se busca por palabras.
