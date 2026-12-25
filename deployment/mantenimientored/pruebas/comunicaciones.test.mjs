// Canales y agente sin red ni base de datos: node --test pruebas/comunicaciones.test.mjs
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import { test } from "node:test";
import { atender, trocear } from "../../../supabase/functions/comunicaciones/agente.ts";
import { acuse, firmaValida, MAXIMO, NoEnviado, ordenDeVinculo, telegram, tipoReal, vuelta, whatsapp } from "../../../supabase/functions/comunicaciones/canales.ts";
import { buzon, entregar, leerCorreo, sinHtml } from "../../../supabase/functions/comunicaciones/buzon.ts";
import { Rechazo } from "../../../supabase/functions/ia/orquesta.ts";
import { buzonFalso } from "./buzon-falso.mjs";

const json = (o, status = 200) => new Response(JSON.stringify(o), { status });
const red = (responde) => { const pedido = []; const f = async (u, o) => { const p = { url: String(u), metodo: o?.method ?? "GET", cabeceras: o?.headers, cuerpo: typeof o?.body === "string" ? JSON.parse(o.body) : o?.body }; pedido.push(p); return responde(p); }; return Object.assign(f, { pedido }); };
const estadoDe = (p) => p.then(() => "enviado", (e) => { assert.ok(e instanceof NoEnviado, e.stack); return e.estado; });

test("Telegram: solo conversaciones privadas con personas, con sus ficheros", async () => {
  const t = telegram("k"), m = { chat: { id: 7, type: "private" }, from: { first_name: "Ana", username: "ana" }, message_id: 3 };
  assert.equal(await t.leer({ ...m, chat: { id: -1, type: "group" }, text: "x" }), null);
  assert.equal(await t.leer({ ...m, from: { is_bot: true }, text: "x" }), null);
  assert.deepEqual(await t.leer({ ...m, text: " hola\0 " }), { externo: "7", id: "k|7|3", texto: "hola", adjuntos: [], alias: "Ana (@ana)" });
  const f = await t.leer({ ...m, caption: "¿qué es?", photo: [{ file_id: "p", file_size: 1 }, { file_id: "g", file_size: 9 }] });
  assert.deepEqual([f.texto, f.adjuntos], ["¿qué es?", [{ nombre: "foto.jpg", mime: "image/jpeg", tamano: 9, referencia: { fichero: "g" } }]]);
  assert.equal((await t.leer({ ...m, document: { file_id: "d", file_size: MAXIMO + 1 } })).adjuntos[0].estado, "no_admitido");
  assert.equal((await t.leer({ ...m, location: { latitude: 41.1, longitude: 2.2 } })).texto, "Ubicación: 41.1, 2.2");
  assert.match((await t.leer({ ...m, sticker: {} })).texto, /no admitido/);
});
test("Telegram: qué fallos se pueden repetir", async () => {
  const con = (s, j = {}) => estadoDe(telegram("k", "http://t", red(() => json({ ok: false, ...j }, s))).enviar("7", "x"));
  assert.deepEqual([await con(429), await con(401), await con(403), await con(400), await con(502)], ["pendiente", "pendiente", "fallido", "fallido", "desconocido"]);
  const cae = (e) => estadoDe(telegram("k", "http://t", async () => { throw e; }).enviar("7", "x"));
  assert.equal(await cae(new TypeError("error trying to connect: tcp connect error")), "pendiente");
  assert.equal(await cae(new DOMException("t", "TimeoutError")), "desconocido");
  assert.equal(await telegram("k", "http://t", red(() => json({ ok: true, result: { message_id: 5 } }))).enviar("7", "x"), "k|7|5");
});
test("WhatsApp: ni grupos, ni estados, ni lo propio; el número oculto se pregunta", async () => {
  const f = red(() => json({ pn: "34600000000@c.us" })), w = whatsapp("http://waha", "k", "default", f), m = { id: "false_9@lid_ABC", from: "9@lid", body: "hola", _data: { Info: { PushName: "Ana" } } };
  for (const de of ["1@g.us", "status@broadcast", "1@newsletter"]) assert.equal(await w.leer({ ...m, from: de }), null);
  assert.equal(await w.leer({ ...m, fromMe: true }), null);
  assert.deepEqual(await w.leer(m), { externo: "9@lid", id: "9@lid|ABC", telefono: "+34600000000", alias: "Ana", texto: "hola", adjuntos: [] });
  assert.equal(f.pedido[0].cabeceras["X-Api-Key"], "k");
  assert.equal((await w.leer({ ...m, from: "34600000000@s.whatsapp.net" })).externo, "34600000000@c.us");
  const v = await w.leer({ ...m, body: "", hasMedia: true, media: { url: "http://x/api/files/a.oga", mimetype: "audio/ogg; codecs=opus" } });
  assert.deepEqual([v.texto, v.adjuntos[0].nombre, v.adjuntos[0].mime], ["", "nota de voz", "audio/ogg"]);
});
test("WhatsApp: el fichero solo se pide a WAHA y se vuelve a pedir si ha caducado", async () => {
  const f = red((p) => p.url.endsWith("/viejo") ? json({}, 404) : p.url.includes("downloadMedia") ? json({ media: { url: "http://otro.example/api/files/nuevo" } }) : new Response("hola")), w = whatsapp("http://waha", "k", "default", f);
  assert.equal(new TextDecoder().decode(await w.descargar({ chat: "9@lid", id: "i", url: "http://otro.example/api/files/viejo" })), "hola");
  assert.deepEqual(f.pedido.map((p) => new URL(p.url).host), ["waha", "waha", "waha"]);
  await assert.rejects(whatsapp("http://waha", "k", "default", red(() => json({ media: { url: "http://waha/api/sessions" } }))).descargar({ chat: "9@lid", id: "i", url: "http://waha/api/sessions" }));
});
test("WhatsApp: envío, identificador y fallos", async () => {
  const f = red(() => json({ id: { _serialized: "true_9@lid_XYZ" } })), w = whatsapp("http://waha", "k", "default", f);
  assert.equal(await w.enviar("9@lid", "hola"), "XYZ");
  await w.enviar("9@lid", "pie", { nombre: "a.pdf", mime: "application/pdf", datos: new Uint8Array([65]) });
  assert.deepEqual([f.pedido[1].url, f.pedido[1].cuerpo.file.data], ["http://waha/api/sendFile", "QQ=="]);
  const con = (s, m = "") => estadoDe(whatsapp("http://waha", "k", "default", red(() => json({ exception: { message: m } }, s))).enviar("9@lid", "x"));
  assert.deepEqual([await con(422), await con(401), await con(500, "server returned error 463"), await con(500), await con(400)], ["pendiente", "pendiente", "fallido", "desconocido", "fallido"]);
  assert.deepEqual([-1, 0, 1, 2, 3, 4].map(acuse), ["fallido", null, "enviado", "entregado", "leido", "leido"]);
});
test("la firma del aviso es obligatoria y sobre el cuerpo exacto", async () => {
  const c = Buffer.from('{"a":1}'), h = createHmac("sha512", "clave").update(c).digest("hex");
  assert.deepEqual([await firmaValida(c, h, "clave"), await firmaValida(Buffer.from('{"a": 1}'), h, "clave"), await firmaValida(c, "", "clave"), await firmaValida(c, createHmac("sha512", "").update(c).digest("hex"), "")], [true, false, false, false]);
});
test("el tipo del fichero sale de su contenido", () => {
  const b = (s) => Uint8Array.from(s, (c) => c.charCodeAt(0));
  assert.equal(tipoReal(b("\xff\xd8\xff\xe0"), "a.pdf").mime, "image/jpeg");
  assert.equal(tipoReal(b("PK\x03\x04"), "tabla.xlsx").ext, "xlsx");
  for (const [d, n] of [["PK\x03\x04", "a.zip"], ["<svg onload=x>", "a.svg"], ["<html>", "a.jpg"], ["MZ", "a.exe"], ["\0\0\0\x18ftypmp42", "a.mp4"]]) assert.equal(tipoReal(b(d), n), null, n);
  assert.equal(tipoReal(b("\0\0\0\x18ftypM4A "), "a", "audio/mp4").ext, "m4a");
});
test("vincular y desvincular se reconocen y nada más", () => {
  const c = "a".repeat(32);
  assert.deepEqual([ordenDeVinculo("/start " + c), ordenDeVinculo("VINCULAR " + c), ordenDeVinculo("/desvincular"), ordenDeVinculo("vincular la caja"), ordenDeVinculo("/start")], [{ codigo: c }, { codigo: c }, { olvidar: true }, null, null]);
});

const dos = [1, 2].map((n) => ({ n, titulo: `Manual ${n}`, version: 3, ubicacion: "página 4", texto: `Texto ${n}` }));
async function turno(t, { consulta, error, falla, voz } = {}) {
  const pedido = [];
  const r = await atender({ mensaje: "m", canal: "whatsapp", texto: "", usuario: "u", empresa: "e", ia: [], funciones: [], adjuntos: [], ...t }, {
    consultar: async (_, p) => { pedido.push(["consultar", p]); return { data: { id: "q", fuentes: [], ...consulta }, error: error ?? null }; },
    trabajos: async () => [{ orden: "OT-1", titulo: "Reparar", zona: "Norte", vence: "2026-12-23T10:00:00Z" }],
    imagen: async (a) => ({ tipo: a.mime, datos: "x" }), transcribir: async () => { if (voz instanceof Error) throw voz; return voz; },
    responder: async (...a) => { pedido.push(["responder", ...a]); if (falla) throw falla; return { respuesta: "Limpia el conector [2].", citas: [2] }; },
  });
  return { dicho: r.textos.join("|"), persona: r.a_persona, pedido };
}
const adj = (mime, mas) => ({ id: "a", mime, ruta: "r", estado: "listo", tamano: 9, propio: true, ...mas });
test("agente: respuesta con las fuentes citadas y nada más", async () => {
  const r = await turno({ texto: "¿Qué hago?", ia: ["consulta"] }, { consulta: { fuentes: dos } });
  assert.match(r.dicho, /Fuentes:\n\[2\] Manual 2, versión 3, página 4/);
  assert.doesNotMatch(r.dicho, /Manual 1/);
  assert.equal(r.persona, false);
  assert.deepEqual((await turno({ texto: "/diagnóstico sin luz", ia: ["diagnostico"] }, { consulta: { fuentes: dos } })).pedido, [["consultar", "sin luz"], ["responder", "q", "diagnostico", "u", undefined]]);
});
test("agente: sin IA enseña la documentación; sin fuentes no inventa y avisa a una persona", async () => {
  assert.match((await turno({ texto: "x" }, { consulta: { fuentes: dos } })).dicho, /documentación publicada[^]*Texto 1/);
  assert.match((await turno({ texto: "x", ia: ["consulta"] }, { consulta: { fuentes: dos }, falla: new Rechazo("El presupuesto del mes no alcanza", 409) })).dicho, /presupuesto[^]*Texto 1/);
  assert.equal((await turno({ texto: "x", ia: ["consulta"] })).persona, true);
  const s = await turno({ texto: "x" }, { consulta: { restringidas: true } });
  assert.match(s.dicho, /restringida/);
  assert.equal((await turno({ texto: "x" }, { error: { code: "42501" } })).persona, true);
  assert.equal((await turno({ texto: "x", ia: ["consulta"] }, { consulta: { fuentes: dos }, falla: new Error("red") })).persona, true);
});
test("agente: pedir una persona, los trabajos y las órdenes desconocidas no gastan", async () => {
  for (const [texto, dicho, persona] of [["Persona", /Te contestará una persona/, true], ["/trabajos", /OT-1 Reparar \(Norte\)\. Vence: 23\/12\/26, 11:00/, false], ["/cerrar OT-1", /No cierro incidencias/, false]]) {
    const r = await turno({ texto, ia: ["consulta"] });
    assert.match(r.dicho, dicho); assert.equal(r.persona, persona); assert.deepEqual(r.pedido, []);
  }
});
test("agente: fotos, notas de voz y ficheros", async () => {
  assert.match((await turno({ adjuntos: [adj("image/jpeg")] })).dicho, /¿Qué quieres saber/);
  const f = await turno({ texto: "¿qué es?", ia: ["vision"], adjuntos: [adj("image/jpeg", { propio: false })] });
  assert.deepEqual(f.pedido[1], ["responder", "q", "vision", "u", { tipo: "image/jpeg", datos: "x" }]);
  assert.match((await turno({ texto: "x", adjuntos: [adj("image/jpeg")] })).dicho, /No puedo analizar imágenes/);
  const v = await turno({ ia: ["transcripcion", "consulta"], adjuntos: [adj("audio/ogg")] }, { voz: " sin luz en la caja ", consulta: { fuentes: dos } });
  assert.match(v.dicho, /He entendido: «sin luz en la caja»[^]*Limpia/);
  for (const [t, o] of [[{ adjuntos: [adj("audio/ogg")] }], [{ ia: ["transcripcion"], adjuntos: [adj("audio/ogg")] }, { voz: new Rechazo("no", 409) }], [{ adjuntos: [adj("application/pdf")] }], [{ texto: "x", adjuntos: [adj("image/jpeg", { estado: "fallido" })] }]]) {
    const r = await turno(t, o); assert.equal(r.persona, true); assert.deepEqual(r.pedido, []);
  }
});
test("los textos largos se parten sin perder nada", () => {
  assert.deepEqual(trocear("aaaa\nbbb", 6), ["aaaa", "bbb"]);
  assert.equal(trocear("x".repeat(9001)).join("").length, 9001);
});

const ref = { validez: 7, uid: 3 };
test("correo: del HTML solo queda el texto, el remitente es el de la cabecera y el original se conserva", () => {
  assert.equal(sinHtml("<style>p{}</style><p>Sin&nbsp;luz &lt;aqu&#237;&gt;</p><script>alert(1)</script><img src=x onerror=alert(2)>"), "Sin luz <aquí>");
  const crudo = Buffer.from("crudo"), p = { from: { address: "Ana@Example.com", name: "La Jefa\r\nBcc: x@y.z" }, subject: "Avería\r\nBcc: z@y.z", messageId: "<1@example.com>", html: "<b>Hola</b>", cc: [{ address: "otro@example.com" }], attachments: [{ filename: "a.png", mimeType: "image/png", content: new ArrayBuffer(3) }] };
  const { entrada: e } = leerCorreo(p, crudo, "avisos@example.com", ref);
  assert.deepEqual([e.externo, e.id, e.texto, e.alias], ["ana@example.com", "<1@example.com>|ana@example.com", "Hola", "La Jefa Bcc: x@y.z <ana@example.com>"]);
  assert.deepEqual([e.correo.asunto, e.correo.cc], ["Avería Bcc: z@y.z", "otro@example.com"]);
  assert.deepEqual(e.adjuntos.map((a) => [a.nombre, a.referencia]), [["a.png", { ...ref, n: 0 }], ["correo original.eml", { ...ref, original: true }]]);
  assert.equal(leerCorreo({ from: { address: "avisos@example.com" } }, crudo, "Avisos@example.com", ref), null);
  assert.equal(leerCorreo({}, crudo, "a@example.com", ref).entrada.externo, "desconocido");
  const nuestro = "<mr.0f0f0f0f-0000-4000-8000-000000000001@example.com>", rebote = (accion) => leerCorreo({ from: { address: "MAILER-DAEMON@mx.example.com" } }, Buffer.from(`Action: ${accion}\r\n\r\nMessage-ID: ${nuestro}\r\n`), "a@example.com", ref);
  assert.deepEqual(rebote("failed"), { rebote: nuestro });
  assert.ok(rebote("delayed").entrada);
});
test("correo: IMAP en solo lectura, desde el último leído, y vuelve a empezar si el buzón renumera", async (t) => {
  const f = buzonFalso('con "comillas"'.replaceAll('"', '\\"'));
  await new Promise((s) => f.imap.listen(0, "127.0.0.1", s));
  t.after(() => f.imap.close());
  const cuenta = { direccion: "avisos@example.com", usuario: "avisos", clave: 'con "comillas"', seguro: false, imap: { host: "127.0.0.1", puerto: f.imap.address().port }, smtp: { host: "", puerto: 0 } };
  const analizar = async (crudo) => { const s = crudo.toString(); if (s.includes("ROTO")) throw new Error("roto"); return { from: { address: "a@example.com" }, subject: s.match(/Subject: (.*)/)[1].trim(), messageId: s.match(/Message-ID: (.*)/)?.[1].trim(), attachments: [{ filename: "x", content: "hola" }] }; };
  const b = buzon(cuenta, analizar, async () => {}), leidos = [], por = async (validez, uid, m) => leidos.push([validez, uid, m?.entrada.correo.asunto ?? null]), conectado = new Date(Date.now() - 60_000);
  f.llega("Subject: uno\nMessage-ID: <1@x>\n\n" + "línea larga\n".repeat(500)); f.llega("Subject: dos\nMessage-ID: <2@x>\n\nROTO");
  assert.deepEqual(await b.estado(), { validez: 7, siguiente: 3 });
  await b.nuevos(2, 7, conectado, por);
  await b.nuevos(3, 7, conectado, por);
  assert.deepEqual(leidos.splice(0), [[7, 2, "Correo que no se ha podido leer"]]);
  f.validez = 8;
  f.llega("Subject: historial\nMessage-ID: <0@x>\n\nviejo", new Date(Date.now() - 40 * 86_400_000));
  f.llega("Subject: de antes\nMessage-ID: <9@x>\n\nhace una hora", new Date(Date.now() - 3_600_000));
  await b.nuevos(3, 7, conectado, por);
  // Al renumerar solo entra lo llegado desde la conexión: ni el historial ni lo anterior del mismo día.
  assert.deepEqual(leidos.map((l) => [l[1], l[2]]), [[1, "uno"], [2, "Correo que no se ha podido leer"], [4, null]]);
  assert.equal(new TextDecoder().decode(await b.descargar({ validez: 8, uid: 1, n: 0 })), "hola");
  assert.equal((await b.descargar({ validez: 8, uid: 1, original: true })).length, f.correos[0].length);
  await assert.rejects(b.descargar({ validez: 7, uid: 1, n: 0 }), /ya no está/);
  assert.ok(f.ordenes.every((o) => /^(LOGIN|EXAMINE|LOGOUT|UID SEARCH|UID FETCH \d+ (\(RFC822\.SIZE|BODY\.PEEK))/.test(o)), f.ordenes.join("; "));
  await assert.rejects(buzon({ ...cuenta, clave: "otra" }, analizar).estado(), /rechaza LOGIN/);
});
test("correo: envío en el hilo y qué fallos se pueden repetir", async () => {
  const cuenta = { direccion: "avisos@example.com" }, puesto = [];
  const b = buzon(cuenta, null, async (m) => puesto.push(m));
  assert.equal(await b.enviar("a@example.com", "Vamos", undefined, { id: "i", asunto: "Re: Avería", responde_a: "<1@x>" }), "<mr.i@example.com>");
  assert.deepEqual([puesto[0].subject, puesto[0].inReplyTo, puesto[0].references, puesto[0].to], ["Re: Avería", "<1@x>", "<1@x>", "a@example.com"]);
  assert.equal(await estadoDe(b.enviar("desconocido", "x")), "fallido");
  const con = (e) => estadoDe(buzon(cuenta, null, async () => { throw e; }).enviar("a@example.com", "x"));
  assert.deepEqual(await Promise.all([{ code: "EAUTH" }, { responseCode: 450 }, { responseCode: 550 }, { code: "ETIMEDOUT", command: "CONN", message: "Connection timeout" }, { code: "ETIMEDOUT", command: "DATA" }].map(con)), ["pendiente", "pendiente", "fallido", "pendiente", "desconocido"]);
});
test("correo: un HTML hostil cuesta lo que ocupa", () => {
  const antes = Date.now();
  for (const x of ["<", "<!--", "<script", "<style>", "&#", "<a"]) sinHtml(x.repeat(200_000));
  leerCorreo({ from: { address: "mailer-daemon@x.example" } }, Buffer.from("\n".repeat(200_000)), "a@example.com", ref);
  assert.ok(Date.now() - antes < 3000, `${Date.now() - antes} ms`);
  assert.equal(sinHtml("a<b>c</b><!-- x --><STYLE>p{}</STYLE ><br>d < e"), "ac\nd e");
});
test("correo: nada de lo que llega puede atascar la base, y lo que no admite queda a la vista", async () => {
  const p = { from: { address: "a@example.com", name: "x".repeat(99) + "😀" }, subject: "y".repeat(499) + "😀", html: "a&#xD800;b&#0;c", cc: [], attachments: [{ filename: "z".repeat(199) + "😀", content: "x" }] };
  const { entrada } = leerCorreo(p, Buffer.from("x"), "avisos@example.com", ref);
  const textos = JSON.stringify(entrada);
  assert.ok(!/\\ud[89a-f]|\\u0000/i.test(textos), textos.match(/.{9}\\u.{9}/i)?.[0]);
  assert.equal(entrada.texto, "a\ufffdbc");
  const puesto = [];
  await entregar(entrada, ref, async (e) => { puesto.push(e); if (puesto.length === 1) throw Object.assign(new Error("x"), { code: "22P05" }); });
  assert.deepEqual([puesto[1].id, puesto[1].externo, puesto[1].adjuntos.map((a) => a.nombre)], ["rechazado 7 3", "a@example.com", ["correo original.eml"]]);
  assert.match(puesto[1].texto, /no se ha podido guardar/);
  await assert.rejects(entregar(entrada, ref, async () => { throw Object.assign(new Error("x"), { code: "57P01" }); }));
});
test("correo: un corte después de entregar el mensaje no se repite", async () => {
  const con = (code, command, message, responseCode) => estadoDe(buzon({ direccion: "avisos@example.com" }, null, async () => { throw Object.assign(new Error(message), { code, command, responseCode }); }).enviar("a@example.com", "x"));
  assert.deepEqual(await Promise.all([con("ETIMEDOUT", "CONN", "Timeout"), con("ECONNECTION", "CONN", "Connection closed unexpectedly"), con("ESOCKET", "CONN", "read ECONNRESET"), con("ECONNECTION", "CONN", "x", 250)]), ["desconocido", "desconocido", "desconocido", "desconocido"]);
  assert.deepEqual(await Promise.all([con("ETIMEDOUT", "CONN", "Connection timeout"), con("ETIMEDOUT", "CONN", "Greeting never received"), con("ESOCKET", "CONN", "connect ECONNREFUSED 1.2.3.4:587"), con("EENVELOPE", "RCPT TO", "x")]), ["pendiente", "pendiente", "pendiente", "pendiente"]);
});
test("un buzón atascado no para las colas de los demás canales", async () => {
  let procesado = 0;
  const [resto] = vuelta(async () => {}, () => new Promise(() => {}), async () => { procesado++; });
  await resto;
  assert.equal(procesado, 1);
});
