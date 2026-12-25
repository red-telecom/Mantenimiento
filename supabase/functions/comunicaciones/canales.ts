// Un adaptador por canal, con la misma forma: leer lo que llega, enviar y descargar. Cambiar WAHA por la API oficial de WhatsApp es escribir otro. Sin acceso a la base de datos.
type Datos = Record<string, any>;
export type Adjunto = { nombre: string; mime: string; tamano?: number; referencia?: Datos; estado?: "no_admitido" };
export type Entrada = { externo: string; telefono?: string; alias?: string; id: string; texto: string; adjuntos: Adjunto[]; correo?: Datos };
export type Fichero = { nombre: string; mime: string; datos: Uint8Array };
export type Proveedor = {
  leer: (m: Datos) => Promise<Entrada | null>; // null: no es una conversación privada con una persona
  enviar: (externo: string, texto: string, fichero?: Fichero, extra?: Datos) => Promise<string>; // «extra»: asunto e hilo de un correo
  descargar: (referencia: Datos) => Promise<Uint8Array>;
};
/** estado: «pendiente» si seguro que no ha salido y se puede repetir; «desconocido» si pudo salir: eso no se repite solo. */
export class NoEnviado extends Error {
  estado: "pendiente" | "fallido" | "desconocido"; espera: number; clave: boolean;
  constructor(mensaje: string, estado: "pendiente" | "fallido" | "desconocido", espera = 0, clave = false) { super(mensaje); this.estado = estado; this.espera = espera; this.clave = clave; }
}
export const MAXIMO = 20 * 1024 * 1024;
const limpio = (t: unknown) => String(t ?? "").replaceAll("\0", "").trim();
const mapa = (l: unknown) => { const u = l as Datos, a = u?.latitude ?? u?.lat, b = u?.longitude ?? u?.lng; return Number.isFinite(Number(a)) && Number.isFinite(Number(b)) && a != null ? `Ubicación: ${a}, ${b}` : ""; };

async function pedir(url: string, opciones: RequestInit, segundos: number, hacer: typeof fetch): Promise<Response> {
  try { return await hacer(url, { redirect: "error", ...opciones, signal: AbortSignal.timeout(segundos * 1000) }); } catch (e) {
    const nada = /dns error|error trying to connect|tcp connect|connection refused|ECONNREFUSED|ENOTFOUND/i.test(String((e as Error).message) + String((e as any).cause?.code ?? ""));
    throw new NoEnviado("El canal no responde", nada ? "pendiente" : "desconocido", 60);
  }
}
/** Lee como mucho lo permitido, diga lo que diga la cabecera. */
async function leerHasta(r: Response): Promise<Uint8Array> {
  if (!r.ok || !r.body) { await r.body?.cancel(); throw new Error("fichero " + r.status); }
  const trozos: Uint8Array[] = []; let n = 0;
  for await (const t of r.body as any as AsyncIterable<Uint8Array>) { n += t.length; if (n > MAXIMO) throw new Error("fichero demasiado grande"); trozos.push(t); }
  const todo = new Uint8Array(n); let i = 0;
  for (const t of trozos) { todo.set(t, i); i += t.length; }
  return todo;
}

/** Tipo según el contenido. Lo que no sea una imagen, un audio, un PDF o un documento de oficina no se guarda. */
export function tipoReal(b: Uint8Array, nombre: string, dicho = ""): { mime: string; ext: string } | null {
  const s = String.fromCharCode(...b.subarray(0, 12)), ext = nombre.toLowerCase().match(/\.([a-z0-9]{2,4})$/)?.[1] ?? "";
  const oficina: Record<string, string> = { docx: "vnd.openxmlformats-officedocument.wordprocessingml.document", xlsx: "vnd.openxmlformats-officedocument.spreadsheetml.sheet", pptx: "vnd.openxmlformats-officedocument.presentationml.presentation", odt: "vnd.oasis.opendocument.text", ods: "vnd.oasis.opendocument.spreadsheet", doc: "msword", xls: "vnd.ms-excel" };
  if (s.startsWith("\xff\xd8\xff")) return { mime: "image/jpeg", ext: "jpg" };
  if (s.startsWith("\x89PNG")) return { mime: "image/png", ext: "png" };
  if (s.startsWith("RIFF")) return s.slice(8) === "WEBP" ? { mime: "image/webp", ext: "webp" } : s.slice(8) === "WAVE" ? { mime: "audio/wav", ext: "wav" } : null;
  if (s.startsWith("%PDF-")) return { mime: "application/pdf", ext: "pdf" };
  if (s.startsWith("OggS")) return { mime: "audio/ogg", ext: "ogg" };
  if (s.startsWith("ID3") || (b[0] === 0xff && (b[1] & 0xe6) === 0xe2)) return { mime: "audio/mpeg", ext: "mp3" };
  if (s.slice(4, 8) === "ftyp" && dicho.startsWith("audio/")) return { mime: "audio/mp4", ext: "m4a" };
  if ((s.startsWith("PK\x03\x04") && /^(docx|xlsx|pptx|odt|ods)$/.test(ext)) || (s.startsWith("\xd0\xcf\x11\xe0") && /^(doc|xls)$/.test(ext))) return { mime: "application/" + oficina[ext], ext };
  return null;
}

// Telegram -----------------------------------------------------------------------------------------------------------------------------------
export type Telegram = Proveedor & { api: (metodo: string, datos?: Datos | FormData, segundos?: number) => Promise<any> };
export function telegram(clave: string, base = "https://api.telegram.org", hacer: typeof fetch = fetch): Telegram {
  const api = async (metodo: string, datos: Datos | FormData = {}, segundos = 20) => {
    const forma = datos instanceof FormData, r = await pedir(`${base}/bot${clave}/${metodo}`, { method: "POST", ...(forma ? { body: datos } : { headers: { "Content-Type": "application/json" }, body: JSON.stringify(datos) }) }, segundos, hacer);
    const j = await r.json().catch(() => ({}));
    if (j.ok) return j.result;
    if (r.status === 401 || r.status === 404) throw new NoEnviado("Telegram no reconoce la clave del bot", "pendiente", 300, true);
    if (r.status === 429) throw new NoEnviado("Telegram pide esperar", "pendiente", Number(j.parameters?.retry_after) || 30);
    if (r.status === 403) throw new NoEnviado("La persona ha bloqueado el bot o no ha iniciado el chat", "fallido");
    throw r.status >= 500 ? new NoEnviado("Telegram no funciona en este momento", "desconocido") : new NoEnviado(`Telegram ha rechazado el mensaje (${r.status})`, "fallido");
  };
  const yo = clave.split(":")[0]; // cada bot numera sus mensajes desde el principio
  return {
    api,
    leer: async (m) => {
      if (m?.chat?.type !== "private" || !m.from || m.from.is_bot) return null;
      const adjuntos: Adjunto[] = [], poner = (f: Datos, nombre: string, mime: string) => adjuntos.push({ nombre, mime, tamano: f.file_size, referencia: { fichero: f.file_id }, ...(f.file_size > MAXIMO ? { estado: "no_admitido" as const } : {}) });
      const foto = m.photo?.at(-1);
      if (foto) poner(foto, "foto.jpg", "image/jpeg");
      else if (m.voice) poner(m.voice, "nota de voz.ogg", "audio/ogg");
      else if (m.audio) poner(m.audio, m.audio.file_name ?? "audio", m.audio.mime_type ?? "audio/mpeg");
      else if (m.document) poner(m.document, m.document.file_name ?? "documento", m.document.mime_type ?? "application/octet-stream");
      else if (m.video ?? m.video_note) adjuntos.push({ nombre: "vídeo", mime: "video/mp4", tamano: (m.video ?? m.video_note).file_size, estado: "no_admitido" });
      const texto = limpio(m.text ?? m.caption) || mapa(m.location);
      return {
        externo: String(m.chat.id), id: `${yo}|${m.chat.id}|${m.message_id}`, texto: texto || (adjuntos.length ? "" : "[Mensaje de un tipo no admitido]"), adjuntos,
        alias: limpio([m.from.first_name, m.from.last_name].filter(Boolean).join(" ") + (m.from.username ? ` (@${m.from.username})` : "")),
      };
    },
    enviar: async (externo, texto, f) => {
      let r;
      if (f) { // el texto que acompaña a un fichero ya llega limitado a 1.024 caracteres
        const d = new FormData(), foto = /^image\/(jpeg|png)$/.test(f.mime);
        d.set("chat_id", externo); d.set("caption", texto); d.set(foto ? "photo" : "document", new Blob([f.datos as any], { type: f.mime }), f.nombre);
        r = await api(foto ? "sendPhoto" : "sendDocument", d, 60);
      } else r = await api("sendMessage", { chat_id: externo, text: texto, link_preview_options: { is_disabled: true } });
      return `${yo}|${externo}|${r.message_id}`;
    },
    descargar: async ({ fichero }) => {
      const { file_path } = await api("getFile", { file_id: fichero });
      return leerHasta(await pedir(`${base}/file/bot${clave}/${file_path}`, {}, 60, hacer));
    },
  };
}

// WhatsApp con WAHA --------------------------------------------------------------------------------------------------------------------------
export type Sesion = { estado: "parado" | "arrancando" | "esperando_qr" | "conectado" | "error"; cuenta?: string; error?: string };
export type WhatsApp = Proveedor & {
  sesion: () => Promise<Sesion>; crear: (aviso: { url: string; firma: string; pase: string }) => Promise<void>; orden: (cual: "start" | "restart" | "logout" | "stop") => Promise<void>;
  qr: () => Promise<string | null>;
};
const ultimo = (id: unknown) => { const t = typeof id === "object" && id ? (id as Datos)._serialized ?? (id as Datos).id : id; return limpio(t).split("_").at(-1)!; };
export const idWhatsApp = ultimo;
export const acuse = (n: unknown) => ({ "-1": "fallido", "1": "enviado", "2": "entregado", "3": "leido", "4": "leido" } as Record<string, string>)[String(n)] ?? null;
const estados: Record<string, Sesion["estado"]> = { STOPPED: "parado", STARTING: "arrancando", SCAN_QR_CODE: "esperando_qr", WORKING: "conectado", FAILED: "error", PASSKEY_REQUIRED: "error" };
export const leerSesion = (j: Datos): Sesion => ({
  estado: estados[j.status] ?? "error", cuenta: j.me?.id ? "+" + String(j.me.id).replace(/[:@].*$/, "") : undefined,
  error: j.status === "FAILED" ? "WhatsApp ha cerrado la sesión" : j.status === "PASSKEY_REQUIRED" ? "La cuenta pide una llave de acceso en el teléfono" : undefined,
});
export function whatsapp(base: string, clave: string, sesion = "default", hacer: typeof fetch = fetch): WhatsApp {
  const pide = (metodo: string, ruta: string, cuerpo?: Datos, segundos = 20) =>
    pedir(base + ruta, { method: metodo, headers: { "X-Api-Key": clave, Accept: "application/json", ...(cuerpo ? { "Content-Type": "application/json" } : {}) }, ...(cuerpo ? { body: JSON.stringify(cuerpo) } : {}) }, segundos, hacer);
  const api = async (metodo: string, ruta: string, cuerpo?: Datos, segundos?: number): Promise<any> => {
    const r = await pide(metodo, ruta, cuerpo, segundos), j = await r.json().catch(() => ({}));
    if (r.ok) return j;
    const motivo = String(j.exception?.message ?? j.message ?? "");
    if (r.status === 401 || r.status === 403) throw new NoEnviado("El servidor de WhatsApp no acepta la clave interna", "pendiente", 300, true);
    if (/\b(463|475)\b/.test(motivo)) throw new NoEnviado("WhatsApp ha limitado esta cuenta. Espera antes de volver a escribir a quien no te ha escrito", "fallido");
    if (r.status === 422) throw new NoEnviado("WhatsApp no está conectado", "pendiente", 60);
    throw r.status >= 500 ? new NoEnviado("El servidor de WhatsApp ha fallado", "desconocido") : new NoEnviado(`WhatsApp ha rechazado el mensaje (${r.status})`, "fallido");
  };
  // Solo se descarga de WAHA, aunque el aviso traiga otra dirección.
  const fichero = async (url: unknown) => {
    const ruta = (() => { try { return new URL(String(url)).pathname; } catch { return ""; } })();
    if (!ruta.startsWith("/api/files/")) throw new Error("dirección no admitida");
    return leerHasta(await pide("GET", ruta, undefined, 60));
  };
  const con = encodeURIComponent;
  return {
    sesion: async () => {
      const r = await pide("GET", `/api/sessions/${con(sesion)}`);
      if (r.status === 404) { await r.body?.cancel(); return { estado: "parado" }; }
      if (!r.ok) { await r.body?.cancel(); return { estado: "error", error: "El servidor de WhatsApp no responde bien" }; }
      return leerSesion(await r.json());
    },
    crear: async (aviso) => {
      const cuerpo = {
        name: sesion, start: true, config: {
          ignore: { status: true, groups: true, channels: true, broadcast: true },
          webhooks: [{ url: aviso.url, events: ["message", "message.ack", "session.status"], hmac: { key: aviso.firma }, retries: { policy: "exponential", delaySeconds: 2, attempts: 10 }, customHeaders: [{ name: "Authorization", value: "Bearer " + aviso.pase }] }],
        },
      };
      const r = await pide("GET", `/api/sessions/${con(sesion)}`);
      await r.body?.cancel();
      if (r.status === 404) return void await api("POST", "/api/sessions", cuerpo);
      await api("PUT", `/api/sessions/${con(sesion)}`, cuerpo);
      await api("POST", `/api/sessions/${con(sesion)}/restart`);
    },
    orden: async (cual) => void await api("POST", `/api/sessions/${con(sesion)}/${cual}`),
    qr: async () => { const j = await api("GET", `/api/${con(sesion)}/auth/qr`); return j.data && /^image\//.test(j.mimetype) ? `data:${j.mimetype};base64,${j.data}` : null; },
    leer: async (m) => {
      const de = limpio(m.from).replace("@s.whatsapp.net", "@c.us");
      if (m.fromMe || m.participant || !/@(c\.us|lid)$/.test(de)) return null;
      let telefono = de.endsWith("@c.us") ? de : null;
      // WhatsApp oculta el número detrás de un identificador: se pregunta, pero no hace falta para contestar.
      if (!telefono) telefono = await api("GET", `/api/${con(sesion)}/lids/${con(de)}`, undefined, 5).then((j) => j.pn ?? null).catch(() => null);
      const id = ultimo(m.id), adjuntos: Adjunto[] = [], mime = String(m.media?.mimetype ?? "").split(";")[0];
      if (m.hasMedia) {
        const video = mime.startsWith("video/");
        adjuntos.push({ nombre: limpio(m.media?.filename) || (mime.startsWith("image/") ? "foto" : mime.startsWith("audio/") ? "nota de voz" : video ? "vídeo" : "documento"), mime: mime || "application/octet-stream", ...(video ? { estado: "no_admitido" as const } : { referencia: { chat: de, id: String(m.id), url: m.media?.url } }) });
      }
      return {
        externo: de, id: `${de}|${id}`, telefono: telefono ? "+" + telefono.replace(/[:@].*$/, "") : undefined, alias: limpio(m._data?.Info?.PushName ?? m._data?.pushName ?? m._data?.notifyName) || undefined,
        texto: limpio(m.body) || mapa(m.location) || (adjuntos.length ? "" : "[Mensaje de un tipo no admitido]"), adjuntos,
      };
    },
    enviar: async (externo, texto, f) => {
      const comun = { session: sesion, chatId: externo };
      const j = f
        ? await api("POST", /^image\/(jpeg|png)$/.test(f.mime) ? "/api/sendImage" : "/api/sendFile", { ...comun, caption: texto, file: { mimetype: f.mime, filename: f.nombre, data: aBase64(f.datos) } }, 60)
        : await api("POST", "/api/sendText", { ...comun, text: texto, linkPreview: false });
      return ultimo(j.id ?? j.key?.id ?? "");
    },
    // El fichero que anuncia el aviso caduca a los pocos minutos: si ya no está, se vuelve a pedir el mensaje.
    descargar: async ({ chat, id, url }) => {
      if (url) try { return await fichero(url); } catch { /* se pide otra vez */ }
      return fichero((await api("GET", `/api/${con(sesion)}/chats/${con(chat)}/messages/${con(id)}?downloadMedia=true`, undefined, 60)).media?.url);
    },
  };
}
const aBase64 = (b: Uint8Array) => { let s = ""; for (let i = 0; i < b.length; i += 32768) s += String.fromCharCode(...b.subarray(i, i + 32768)); return btoa(s); };

const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
/** Firma del aviso de WAHA: HMAC SHA-512 del cuerpo tal como llega. */
export async function firmaValida(cuerpo: Uint8Array, firma: string, clave: string): Promise<boolean> {
  if (!clave || !/^[0-9a-f]{128}$/i.test(firma)) return false;
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(clave), { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  const buena = hex(await crypto.subtle.sign("HMAC", k, cuerpo as any)), dada = firma.toLowerCase();
  let d = 0;
  for (let i = 0; i < buena.length; i++) d |= buena.charCodeAt(i) ^ dada.charCodeAt(i);
  return d === 0;
}
/** Lo que se escribe para vincular o desvincular la cuenta. No se guarda en la conversación. */
export function ordenDeVinculo(texto: string): { codigo?: string; olvidar?: boolean } | null {
  const c = texto.match(/^(?:\/start|vincular)\s+([0-9a-f]{32})$/i)?.[1];
  return c ? { codigo: c.toLowerCase() } : /^\/?desvincular$/i.test(texto) ? { olvidar: true } : null;
}

/** Lo que se hace en cada vuelta. El buzón va por su lado: si se atasca o falla, las colas de los demás canales siguen. */
export const vuelta = (vigilar: () => Promise<unknown>, buzon: () => Promise<unknown>, procesar: () => Promise<unknown>) => [vigilar().then(procesar), buzon().then(procesar)];
