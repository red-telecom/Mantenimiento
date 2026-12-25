// El adaptador del correo: IMAP para leer (sin marcar ni borrar nada en el buzón) y SMTP para contestar. Sin acceso a la base de datos.
// Todo lo que llega es contenido no fiable: el remitente se puede falsificar, del HTML solo se guarda el texto y los ficheros se reconocen por su contenido.
import { Buffer } from "node:buffer";
import { connect as tcp } from "node:net";
import { connect as tls } from "node:tls";
import { type Adjunto, type Entrada, MAXIMO, NoEnviado, type Proveedor } from "./canales.ts";

type Datos = Record<string, any>;
export type Cuenta = { direccion: string; usuario: string; clave: string; imap: { host: string; puerto: number }; smtp: { host: string; puerto: number }; seguro: boolean };
export type Leido = { entrada: Entrada } | { rebote: string };
export type Buzon = Pick<Proveedor, "enviar" | "descargar"> & {
  estado: () => Promise<{ validez: number; siguiente: number }>;
  /** Entrega por orden los correos desde «desde»; si el buzón ha renumerado, desde el principio. «por» recibe null cuando no hay nada que guardar. */
  nuevos: (desde: number, validez: number | null, por: (validez: number, uid: number, m: Leido | null) => Promise<void>, maximo?: number) => Promise<void>;
};
// shortcut: la función tiene 150 MB de memoria; un correo mayor se guarda solo con sus cabeceras y se abre en el buzón.
const MAXIMO_CORREO = MAXIMO;

// IMAP ---------------------------------------------------------------------------------------------------------------------------------------
type Linea = { texto: string; literal?: Buffer };
/** Lo imprescindible de IMAP4rev1. Cada llamada a «orden» devuelve las líneas sin etiqueta, con su literal si lo traen. */
async function imap(c: Cuenta) {
  const s: any = c.seguro ? tls({ host: c.imap.host, port: c.imap.puerto, servername: c.imap.host }) : tcp({ host: c.imap.host, port: c.imap.puerto });
  s.setTimeout(30_000, () => s.destroy(new Error("tiempo agotado")));
  const trozos = s[Symbol.asyncIterator]();
  let cola = Buffer.alloc(0);
  const mas = async () => { const { value, done } = await trozos.next(); if (done) throw new Error("conexión cerrada"); return value as Buffer; };
  const linea = async (): Promise<Linea> => {
    let texto = "", literal: Buffer | undefined;
    for (;;) {
      let fin;
      while ((fin = cola.indexOf("\r\n")) < 0) cola = Buffer.concat([cola, await mas()]);
      const l = cola.subarray(0, fin).toString("latin1"), n = l.match(/\{(\d+)\}$/);
      cola = cola.subarray(fin + 2); texto += l;
      if (!n) return { texto, literal };
      const largo = Number(n[1]), partes = [cola];
      if (largo > MAXIMO_CORREO) throw new Error("respuesta demasiado grande");
      for (let hay = cola.length; hay < largo; hay += partes.at(-1)!.length) partes.push(await mas());
      const todo = Buffer.concat(partes);
      literal = todo.subarray(0, largo); cola = todo.subarray(largo);
    }
  };
  let numero = 0;
  const orden = async (que: string) => {
    const etiqueta = `A${++numero}`, lineas: Linea[] = [];
    s.write(`${etiqueta} ${que}\r\n`);
    for (;;) {
      const l = await linea();
      if (l.texto.startsWith(etiqueta + " ")) { if (!l.texto.startsWith(etiqueta + " OK")) throw new Error("el servidor IMAP rechaza " + que.split(" ")[0]); return lineas; }
      lineas.push(l);
    }
  };
  const comillas = (t: string) => { if (/[\r\n\0]/.test(t)) throw new Error("usuario o contraseña no válidos"); return `"${t.replace(/[\\"]/g, "\\$&")}"`; };
  try {
    if (!(await linea()).texto.startsWith("* OK")) throw new Error("no es un servidor IMAP");
    await orden(`LOGIN ${comillas(c.usuario)} ${comillas(c.clave)}`);
  } catch (e) { s.destroy(); throw e; }
  return { orden, cerrar: () => { s.end(`A${++numero} LOGOUT\r\n`); setTimeout(() => s.destroy(), 1000); } };
}

/** Abre la bandeja de entrada en solo lectura. */
async function entrar(c: Cuenta) {
  const x = await imap(c);
  try {
    const dicho = (await x.orden("EXAMINE INBOX")).map((l) => l.texto).join("\n");
    const validez = Number(dicho.match(/\[UIDVALIDITY (\d+)\]/i)?.[1]), siguiente = Number(dicho.match(/\[UIDNEXT (\d+)\]/i)?.[1]);
    if (!validez || !siguiente) throw new Error("el buzón no da su numeración");
    return { ...x, validez, siguiente };
  } catch (e) { x.cerrar(); throw e; }
}
type Abierto = Awaited<ReturnType<typeof entrar>>;
const traer = async (x: Abierto, uid: number, parte: string) => (await x.orden(`UID FETCH ${uid} BODY.PEEK[${parte}]`)).find((l) => l.literal)?.literal;

// Contenido ----------------------------------------------------------------------------------------------------------------------------------
const limpio = (t: unknown) => String(t ?? "").replaceAll("\0", "").trim();
const unaLinea = (t: unknown, max = 500) => limpio(t).replace(/\s+/g, " ").slice(0, max);
const entidades: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " };
const caracter = (todo: string, e: string) => {
  if (e[0] !== "#") return entidades[e.toLowerCase()] ?? todo;
  const n = Number(/^#x/i.test(e) ? "0" + e.slice(1) : e.slice(1));
  return n <= 0x10ffff ? String.fromCodePoint(n) : todo;
};
/** Quita hasta que no quede nada: al borrar un trozo se puede formar otro igual. */
const quitar = (t: string, patron: RegExp) => { let antes; do { antes = t; t = t.replace(patron, ""); } while (t !== antes); return t; };
/** El texto de un correo que solo trae HTML. El HTML no se guarda ni se pinta. Solo se miran los primeros 200.000 caracteres: se guardan 8.000. */
export const sinHtml = (html: string) => {
  const util = quitar(quitar(html.slice(0, 200_000), /<(script|style|head|title)\b[^]*?<\/\1\s*>/gi), /<!--[^]*?-->/g);
  return quitar(util.replace(/<(br|\/p|\/div|\/li|\/tr|\/h\d)\b[^>]*>/gi, "\n"), /<[^>]*>/g)
    .replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, caracter).replace(/[^\S\n]+/g, " ").replace(/ ?\n ?/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
};
const direccion = (d: Datos | undefined) => { const a = limpio(d?.address).toLowerCase(); return /^[^\s<>@,;"]+@[^\s<>@,;"]+$/.test(a) && a.length <= 254 ? a : ""; };
const direcciones = (l: Datos[] | undefined) => (l ?? []).map(direccion).filter(Boolean).slice(0, 20).join(", ");

/** null: es nuestro propio correo y no se guarda. Un aviso de no entrega de algo enviado desde aquí solo marca aquel envío. */
export function leerCorreo(p: Datos, crudo: Uint8Array, propia: string, ref: { validez: number; uid: number }, completo = true): Leido | null {
  const de = direccion(p.from);
  if (de === propia.toLowerCase()) return null;
  if (/^(mailer-daemon|postmaster)@/.test(de)) {
    const texto = Buffer.from(crudo).toString("latin1"), id = texto.match(/^Message-ID:\s*(<mr\.[0-9a-f-]{36}@[^>\s]+>)/im)?.[1];
    if (id && /^Action:\s*failed/im.test(texto)) return { rebote: id };
  }
  const asunto = unaLinea(p.subject), mensaje_id = unaLinea(p.messageId, 300);
  const adjuntos: Adjunto[] = (p.attachments ?? []).slice(0, 10).map((a: Datos, n: number) => {
    const tamano = typeof a.content === "string" ? a.content.length : a.content?.byteLength ?? 0;
    return { nombre: unaLinea(a.filename, 200) || "fichero", mime: unaLinea(a.mimeType, 100) || "application/octet-stream", tamano, referencia: { ...ref, n }, ...(tamano > MAXIMO ? { estado: "no_admitido" as const } : {}) };
  });
  // El original se guarda entero, para descargar: es la evidencia de lo que llegó.
  if (completo) adjuntos.push({ nombre: "correo original.eml", mime: "message/rfc822", tamano: crudo.length, referencia: { ...ref, original: true } });
  let texto = limpio(p.text) || sinHtml(limpio(p.html));
  if (!completo) texto = "[Correo demasiado grande: ábrelo en el buzón]";
  else if (texto.length > 8000) texto = texto.slice(0, 7900) + "\n\n[Texto recortado: el original está adjunto]";
  return {
    entrada: {
      externo: de || "desconocido", id: `${mensaje_id || `sin-id ${unaLinea(p.date, 40)} ${asunto}`}|${de}`, texto: texto || "[Correo sin texto]", adjuntos,
      alias: de ? [unaLinea(p.from?.name, 100), `<${de}>`].filter(Boolean).join(" ") : "Remitente no válido",
      correo: { asunto, mensaje_id: mensaje_id || undefined, referencias: unaLinea(p.references, 2000) || undefined, de, para: direcciones(p.to) || undefined, cc: direcciones(p.cc) || undefined },
    },
  };
}

// Adaptador ----------------------------------------------------------------------------------------------------------------------------------
/** «analizar» descompone el MIME y «mandar» entrega por SMTP: los pone quien tiene las librerías. */
export function buzon(cuenta: Cuenta, analizar: (crudo: Uint8Array) => Promise<Datos>, mandar: (correo: Datos) => Promise<unknown>): Buzon {
  const con = async <T>(f: (x: Abierto) => Promise<T>) => { const x = await entrar(cuenta); try { return await f(x); } finally { x.cerrar(); } };
  return {
    estado: () => con(async ({ validez, siguiente }) => ({ validez, siguiente })),
    nuevos: (desde, validez, por, maximo = 20) => con(async (x) => {
      if (validez !== null && validez !== x.validez) desde = 1; // lo ya guardado se reconoce por su identificador
      if (desde >= x.siguiente) return;
      const busca = (await x.orden(`UID SEARCH UID ${desde}:*`)).map((l) => l.texto.match(/^\* SEARCH(.*)$/i)?.[1] ?? "").join(" ");
      for (const uid of busca.split(/\s+/).map(Number).filter((n) => n >= desde).sort((a, b) => a - b).slice(0, maximo)) {
        const tamano = Number((await x.orden(`UID FETCH ${uid} RFC822.SIZE`)).map((l) => l.texto.match(/RFC822\.SIZE (\d+)/i)?.[1]).find(Boolean) ?? 0);
        const completo = tamano <= MAXIMO_CORREO, crudo = await traer(x, uid, completo ? "" : "HEADER");
        if (!crudo) continue; // borrado entre la búsqueda y la lectura
        const ref = { validez: x.validez, uid };
        let leido: Leido | null;
        try { leido = leerCorreo(await analizar(crudo), crudo, cuenta.direccion, ref, completo); } catch {
          // Un correo que no se entiende no puede parar a los siguientes: se guarda su original para que lo mire una persona.
          leido = leerCorreo({ subject: "Correo que no se ha podido leer" }, crudo, cuenta.direccion, ref, completo);
          if (leido && "entrada" in leido) leido.entrada.id = `ilegible ${x.validez} ${uid}`;
        }
        await por(x.validez, uid, leido);
      }
    }),
    descargar: ({ validez, uid, n, original }) => con(async (x) => {
      const crudo = x.validez === validez ? await traer(x, Number(uid), "") : undefined;
      if (!crudo) throw new Error("el correo ya no está en el buzón");
      const a = original ? crudo : (await analizar(crudo)).attachments?.[n]?.content;
      if (a === undefined) throw new Error("fichero no encontrado");
      const datos = typeof a === "string" ? new TextEncoder().encode(a) : new Uint8Array(a);
      if (datos.length > MAXIMO) throw new Error("fichero demasiado grande");
      return datos;
    }),
    enviar: async (externo, texto, fichero, extra = {}) => {
      if (!direccion({ address: externo })) throw new NoEnviado("La dirección del remitente no es válida", "fallido");
      const id = `<mr.${extra.id}@${cuenta.direccion.split("@")[1]}>`; // siempre el mismo: un reintento no parece otro correo
      try {
        await mandar({
          from: cuenta.direccion, to: externo, subject: unaLinea(extra.asunto) || "Sin asunto", text: texto, messageId: id,
          ...(extra.responde_a ? { inReplyTo: extra.responde_a, references: extra.referencias ?? extra.responde_a } : {}),
          ...(fichero ? { attachments: [{ filename: fichero.nombre, contentType: fichero.mime, content: Buffer.from(fichero.datos) }] } : {}),
          disableFileAccess: true, disableUrlAccess: true,
        });
      } catch (e) {
        const x = e as { code?: string; command?: string; responseCode?: number };
        if (x.code === "EAUTH") throw new NoEnviado("El servidor de correo no acepta la cuenta o la contraseña", "pendiente", 300, true);
        if (x.responseCode) throw new NoEnviado(`El servidor de correo ha rechazado el mensaje (${x.responseCode})`, x.responseCode < 500 ? "pendiente" : "fallido", 60);
        const nada = x.command === "CONN" || x.code === "EDNS" || x.code === "ETLS";
        throw new NoEnviado("El servidor de correo no responde", nada ? "pendiente" : "desconocido", 60);
      }
      return id;
    },
  };
}
