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
  /** Entrega por orden los correos desde «desde» llegados después de «conectado»; si el buzón ha renumerado, se buscan por esa fecha. «por» recibe null cuando no hay nada que guardar. */
  nuevos: (desde: number, validez: number | null, conectado: Date, por: (validez: number, uid: number, m: Leido | null) => Promise<void>, maximo?: number) => Promise<void>;
};
// shortcut: la función tiene 150 MB de memoria; un correo mayor se guarda solo con sus cabeceras y se abre en el buzón.
const MAXIMO_CORREO = MAXIMO;
const DIA = 86_400_000;
const diaImap = (d: Date) => `${d.getUTCDate()}-${"Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(" ")[d.getUTCMonth()]}-${d.getUTCFullYear()}`;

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
/** El texto de un correo que solo trae HTML. El HTML no se guarda ni se pinta. Una sola pasada: el contenido es ajeno y no puede costar más que su tamaño. */
export const sinHtml = (html: string) => {
  const h = html.slice(0, 200_000), trozos: string[] = []; // se guardan 8.000 caracteres
  for (let i = 0; i < h.length;) {
    const abre = h.indexOf("<", i);
    if (abre < 0) { trozos.push(h.slice(i)); break; }
    trozos.push(h.slice(i, abre));
    if (h.startsWith("<!--", abre)) { const fin = h.indexOf("-->", abre + 4); i = fin < 0 ? h.length : fin + 3; continue; }
    const cierra = h.indexOf(">", abre + 1);
    if (cierra < 0) { trozos.push(h.slice(abre)); break; }
    const [, barra, nombre = ""] = h.slice(abre, abre + 12).match(/^<(\/?)([a-z0-9]+)/i) ?? [], etiqueta = nombre.toLowerCase();
    i = cierra + 1;
    if (!barra && /^(script|style|title)$/.test(etiqueta)) {
      const final = new RegExp(`</${etiqueta}[^a-z0-9]`, "gi");
      final.lastIndex = i;
      const donde = final.exec(h)?.index, fin = donde === undefined ? -1 : h.indexOf(">", donde);
      i = fin < 0 ? h.length : fin + 1;
    } else if (etiqueta === "br" || (barra && /^(p|div|li|tr|h\d)$/.test(etiqueta))) trozos.push("\n");
  }
  return trozos.join("").replace(/</g, "").replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, caracter).replace(/[^\S\n]+/g, " ").replace(/ ?\n ?/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
};
/** Lo que la base de datos no admite (NUL y medios caracteres, de una entidad o de un recorte) se sanea al final, en todos los textos. */
const sano = (v: any): any => typeof v === "string" ? v.replaceAll("\0", "").toWellFormed() : Array.isArray(v) ? v.map(sano) : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, sano(x)])) : v;
const direccion = (d: Datos | undefined) => { const a = limpio(d?.address).toLowerCase(); return /^[^\s<>@,;"]+@[^\s<>@,;"]+$/.test(a) && a.length <= 254 ? a : ""; };
const direcciones = (l: Datos[] | undefined) => (l ?? []).map(direccion).filter(Boolean).slice(0, 20).join(", ");

/** null: es nuestro propio correo y no se guarda. Un aviso de no entrega de algo enviado desde aquí solo marca aquel envío. */
export function leerCorreo(p: Datos, crudo: Uint8Array, propia: string, ref: { validez: number; uid: number }, completo = true): Leido | null {
  const de = direccion(p.from);
  if (de === propia.toLowerCase()) return null;
  if (/^(mailer-daemon|postmaster)@/.test(de)) {
    const texto = Buffer.from(crudo).toString("latin1"), id = texto.match(/^Message-ID:[ \t]*(<mr\.[0-9a-f-]{36}@[^>\s]+>)/im)?.[1];
    if (id && /^Action:[ \t]*failed/im.test(texto)) return { rebote: id };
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
    entrada: sano({
      externo: de || "desconocido", id: `${mensaje_id || `sin-id ${unaLinea(p.date, 40)} ${asunto}`}|${de}`, texto: texto || "[Correo sin texto]", adjuntos,
      alias: de ? [unaLinea(p.from?.name, 100), `<${de}>`].filter(Boolean).join(" ") : "Remitente no válido",
      correo: { asunto, mensaje_id: mensaje_id || undefined, referencias: unaLinea(p.references, 2000) || undefined, de, para: direcciones(p.to) || undefined, cc: direcciones(p.cc) || undefined },
    }),
  };
}

/** Guarda un correo. Si la base de datos no admite lo que trae, entra un aviso con su original: nunca se pierde sin que se vea. */
export async function entregar(entrada: Entrada, ref: { validez: number; uid: number }, recibir: (e: Entrada) => Promise<unknown>) {
  try { await recibir(entrada); } catch (e) {
    if (!/^2[23]/.test((e as { code?: string }).code ?? "")) throw e; // no es el contenido: se vuelve a leer
    console.error("comunicaciones: correo no admitido", (e as { code?: string }).code);
    await recibir({
      externo: entrada.externo, alias: entrada.externo, id: `rechazado ${ref.validez} ${ref.uid}`, texto: "[Correo que no se ha podido guardar: descarga el original o ábrelo en el buzón]",
      adjuntos: entrada.adjuntos.filter((a) => a.referencia?.original), correo: {},
    });
  }
}

// Adaptador ----------------------------------------------------------------------------------------------------------------------------------
/** «analizar» descompone el MIME y «mandar» entrega por SMTP: los pone quien tiene las librerías. */
export function buzon(cuenta: Cuenta, analizar: (crudo: Uint8Array) => Promise<Datos>, mandar: (correo: Datos) => Promise<unknown>): Buzon {
  const con = async <T>(f: (x: Abierto) => Promise<T>) => { const x = await entrar(cuenta); try { return await f(x); } finally { x.cerrar(); } };
  return {
    estado: () => con(async ({ validez, siguiente }) => ({ validez, siguiente })),
    nuevos: (desde, validez, conectado, por, maximo = 20) => con(async (x) => {
      if (validez !== null && validez !== x.validez) desde = 1; // renumerado: manda la fecha, y lo ya guardado se reconoce por su identificador
      if (desde >= x.siguiente) return;
      const busca = (await x.orden(`UID SEARCH UID ${desde}:* SINCE ${diaImap(new Date(conectado.getTime() - DIA))}`)).map((l) => l.texto.match(/^\* SEARCH(.*)$/i)?.[1] ?? "").join(" ");
      for (const uid of busca.split(/\s+/).map(Number).filter((n) => n >= desde).sort((a, b) => a - b).slice(0, maximo)) {
        const ficha = (await x.orden(`UID FETCH ${uid} (RFC822.SIZE INTERNALDATE)`)).map((l) => l.texto).join(" ");
        const tamano = Number(ficha.match(/RFC822\.SIZE (\d+)/i)?.[1] ?? 0), llegada = Date.parse(ficha.match(/INTERNALDATE "([^"]+)"/i)?.[1].replace(/(?<=\w)-/g, " ") ?? "");
        // Anterior a la conexión (con margen por los relojes): no se importa.
        if (llegada < conectado.getTime() - 300_000) { await por(x.validez, uid, null); continue; }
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
        if (x.responseCode! >= 400) throw new NoEnviado(`El servidor de correo ha rechazado el mensaje (${x.responseCode})`, x.responseCode! < 500 ? "pendiente" : "fallido", 60);
        // Nodemailer llama «CONN» también a un corte después de entregar el mensaje: solo se repite lo que seguro no llegó a DATA.
        const nada = x.code === "EDNS" || x.code === "ETLS" || /^(EHLO|HELO|STARTTLS|AUTH\b|MAIL FROM|RCPT TO)/.test(x.command ?? "")
          || /ECONNREFUSED|ENOTFOUND|EHOSTUNREACH|ENETUNREACH|^Connection timeout|^Greeting never received/.test((e as Error).message ?? "");
        throw new NoEnviado("El servidor de correo no responde", nada ? "pendiente" : "desconocido", 60);
      }
      return id;
    },
  };
}
