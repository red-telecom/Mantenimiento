// Un adaptador por proveedor: direcciones, cabeceras, catálogo, petición y lectura de lo que ha costado. Sin acceso a la base de datos.
// Ningún modelo está escrito aquí: salen del catálogo de cada proveedor.

export type Modelo = {
  modelo: string; nombre?: string; contexto?: number | null; salida_max?: number | null; capacidades?: string[];
  precio_entrada?: number | null; precio_salida?: number | null; precio_peticion?: number | null; // dólares por unidad
};
export type Encargo = { sistema: string; texto: string; imagen?: { tipo: string; datos: string }; audio?: { formato: string; datos: string }; max: number; sesion: string };
export type Conexion = {
  tipo: string; url?: string | null; clave: string; modelo: string; sin_retencion?: boolean; proveedores?: string[];
  precio_entrada?: number | null; precio_salida?: number | null; precio_peticion?: number | null;
};
export type Resultado = {
  texto?: string; vectores?: number[][]; cortada?: boolean; modelo?: string; proveedor?: string; id?: string;
  entrada?: number; salida?: number; coste?: number | null; incluido?: number | null;
};
type Datos = Record<string, any>;
type Adaptador = {
  base: string; cabeceras: (clave: string) => Record<string, string>;
  comprobar: string; catalogo: string; leerCatalogo: (j: Datos) => Modelo[];
  redactar: (c: Conexion, e: Encargo) => { ruta: string; cuerpo: Datos; cabeceras?: Record<string, string> };
  leer: (j: Datos) => Resultado;
  vectores?: (c: Conexion, textos: string[], sesion: string) => { ruta: string; cuerpo: Datos; cabeceras?: Record<string, string> };
};

/** cobro: «no» si el proveedor la rechazó sin generar; «dudoso» si se envió y no se sabe si se ha cobrado. */
export class Fallo extends Error {
  cobro: "no" | "dudoso"; estado: number; resultado: Resultado;
  constructor(mensaje: string, cobro: "no" | "dudoso", estado = 0, resultado: Resultado = {}) { super(mensaje); this.cobro = cobro; this.estado = estado; this.resultado = resultado; }
}

const portador = (clave: string) => ({ Authorization: `Bearer ${clave}` });
const numero = (v: unknown) => { const n = typeof v === "string" ? Number(v) : v; return typeof n === "number" && Number.isFinite(n) && n >= 0 ? n : null; };
const mayor = (...v: (number | null)[]) => v.reduce((a, b) => (b === null ? a : a === null ? b : Math.max(a, b)), null);

const mensajes = (e: Encargo) => [
  { role: "system", content: e.sistema },
  {
    role: "user", content: e.imagen || e.audio ? [{ type: "text", text: e.texto }, ...(e.imagen ? [{ type: "image_url", image_url: { url: `data:${e.imagen.tipo};base64,${e.imagen.datos}` } }] : []),
      ...(e.audio ? [{ type: "input_audio", input_audio: { data: e.audio.datos, format: e.audio.formato } }] : [])] : e.texto,
  },
];
const leerChat = (j: Datos): Resultado => {
  const c = j.choices?.[0], t = c?.message?.content;
  return {
    texto: typeof t === "string" ? t : Array.isArray(t) ? t.map((p: Datos) => p.text ?? "").join("") : "", cortada: c?.finish_reason === "length",
    vectores: Array.isArray(j.data) ? [...j.data].sort((a, b) => a.index - b.index).map((d) => d.embedding) : undefined,
    modelo: j.model, proveedor: j.provider, id: j.id, entrada: j.usage?.prompt_tokens, salida: j.usage?.completion_tokens ?? (j.data ? 0 : undefined),
  };
};
/** La API de chat que comparten OpenAI, DeepSeek, Gemini y los servicios compatibles. Sus respuestas no dicen cuánto han cobrado. */
const chat = (base: string, extra: Partial<Adaptador> = {}, limite = "max_tokens", fijo: Datos = {}): Adaptador => ({
  base, cabeceras: portador, comprobar: "/models", catalogo: "/models",
  leerCatalogo: (j) => (j.data ?? []).map((m: Datos) => ({ modelo: String(m.id).replace(/^models\//, "") })),
  redactar: (c, e) => ({ ruta: "/chat/completions", cuerpo: { model: c.modelo, messages: mensajes(e), [limite]: e.max, ...fijo } }),
  vectores: (c, textos) => ({ ruta: "/embeddings", cuerpo: { model: c.modelo, input: textos } }),
  leer: leerChat, ...extra,
});

// OpenRouter reparte entre muchos proveedores: solo los que no guardan los datos para entrenar, los admitidos y sin pasar del precio con el que se ha reservado.
const reparto = (c: Conexion) => ({
  provider: {
    data_collection: "deny", ...(c.sin_retencion ? { zdr: true } : {}), ...(c.proveedores?.length ? { only: c.proveedores } : {}),
    // También con precio cero: si un modelo gratuito pasa a ser de pago, se rechaza en vez de cobrarse.
    ...(c.precio_entrada != null && c.precio_salida != null
      ? { max_price: { prompt: Number((c.precio_entrada * 1e6).toFixed(6)), completion: Number((c.precio_salida * 1e6).toFixed(6)), request: c.precio_peticion ?? 0 } } : {}),
  },
});
/** Si OpenRouter usa una clave nuestra de otro proveedor, su coste es solo la comisión: hay que sumar lo que cobra ese proveedor o dejarlo por conocer. */
export const costeOpenRouter = (coste: unknown, claveAjena: unknown, ajeno: unknown): number | null => {
  const a = numero(coste), b = numero(ajeno);
  return claveAjena !== true ? a : a === null || b === null ? null : a + b;
};
const sesionGo = (sesion: string) => ({ "x-opencode-session": sesion });

export const proveedores: Record<string, Adaptador> = {
  openrouter: {
    ...chat("https://openrouter.ai/api/v1"), comprobar: "/key", catalogo: "/models/user?output_modalities=text,embeddings",
    leerCatalogo: (j) => (j.data ?? []).map((m: Datos) => {
      const p = m.pricing ?? {}, tramos: Datos[] = p.overrides ?? [];
      const precio = (k: string) => numero(p[k]) === null ? null : mayor(numero(p[k]), ...tramos.map((t) => numero(t[k])));
      const entra = m.architecture?.input_modalities ?? [], sale = m.architecture?.output_modalities ?? [], admite = m.supported_parameters ?? [];
      return {
        modelo: m.id, nombre: m.name, contexto: m.context_length, salida_max: m.top_provider?.max_completion_tokens,
        capacidades: [sale.includes("text") && "texto", entra.includes("image") && "imagen", entra.includes("audio") && "audio", (admite.includes("structured_outputs") || admite.includes("response_format")) && "json", sale.includes("embeddings") && "vectores"].filter(Boolean),
        precio_entrada: precio("prompt"), precio_salida: precio("completion"), precio_peticion: numero(p.request) ?? 0,
      };
    }),
    redactar: (c, e) => ({ ruta: "/chat/completions", cuerpo: { model: c.modelo, messages: mensajes(e), max_tokens: e.max, ...reparto(c) } }),
    vectores: (c, textos) => ({ ruta: "/embeddings", cuerpo: { model: c.modelo, input: textos, ...reparto(c) } }),
    leer: (j) => ({ ...leerChat(j), coste: costeOpenRouter(j.usage?.cost, j.usage?.is_byok, j.usage?.cost_details?.upstream_inference_cost) }),
  },
  // «cost» es lo cobrado al saldo: cero dentro de la suscripción. «allowance» es lo que gasta del cupo y «list_cost», una tarifa teórica que no se usa.
  opencode_go: {
    ...chat("https://opencode.ai/inference/go"), comprobar: "/v1/usage", catalogo: "/v1/models",
    leerCatalogo: (j) => (j.data ?? []).map((m: Datos) => {
      const t = m.cost?.text, factor = Math.max(1, ...(m.cost?.multipliers ?? []).map((x: Datos) => numero(x.factor) ?? 1));
      const precio = (v: unknown) => { const n = numero(v); return n === null ? null : (n * factor) / 1e6; };
      const entra: string[] = m.modalities?.input ?? [], sale: string[] = m.modalities?.output ?? [];
      return {
        modelo: m.id, nombre: m.name, contexto: m.limit?.context, salida_max: m.limit?.output, precio_entrada: precio(t?.input?.price), precio_salida: precio(t?.output?.price ?? (m.type === "embedding" ? 0 : null)),
        capacidades: [sale.includes("text") && "texto", entra.some((x) => x.startsWith("image")) && "imagen", entra.some((x) => x.startsWith("audio")) && "audio", m.capabilities?.structured_output && "json", m.type === "embedding" && "vectores"].filter(Boolean),
      };
    }),
    redactar: (c, e) => ({ ruta: "/openai/v1/chat/completions", cuerpo: { model: c.modelo, messages: mensajes(e), max_tokens: e.max }, cabeceras: sesionGo(e.sesion) }),
    vectores: (c, textos, sesion) => ({ ruta: "/openai/v1/embeddings", cuerpo: { model: c.modelo, input: textos }, cabeceras: sesionGo(sesion) }),
    leer: (j) => ({ ...leerChat(j), coste: j.usage?.opencode?.estimated ? null : numero(j.usage?.cost), incluido: numero(j.usage?.opencode?.allowance) }),
  },
  openai: chat("https://api.openai.com/v1", {}, "max_completion_tokens", { store: false }),
  deepseek: chat("https://api.deepseek.com"),
  gemini: chat("https://generativelanguage.googleapis.com/v1beta/openai"),
  anthropic: {
    base: "https://api.anthropic.com/v1", cabeceras: (clave) => ({ "x-api-key": clave, "anthropic-version": "2023-06-01" }), comprobar: "/models", catalogo: "/models?limit=1000",
    leerCatalogo: (j) => (j.data ?? []).map((m: Datos) => ({ modelo: m.id, nombre: m.display_name, contexto: numero(m.max_input_tokens), salida_max: numero(m.max_tokens) })),
    redactar: (c, e) => ({
      ruta: "/messages",
      cuerpo: { model: c.modelo, max_tokens: e.max, system: e.sistema, messages: [{ role: "user", content: [...(e.imagen ? [{ type: "image", source: { type: "base64", media_type: e.imagen.tipo, data: e.imagen.datos } }] : []), { type: "text", text: e.texto }] }] },
    }),
    leer: (j) => ({
      texto: (j.content ?? []).filter((p: Datos) => p.type === "text").map((p: Datos) => p.text).join(""), cortada: j.stop_reason === "max_tokens", modelo: j.model, id: j.id,
      entrada: j.usage && (j.usage.input_tokens ?? 0) + (j.usage.cache_read_input_tokens ?? 0) + (j.usage.cache_creation_input_tokens ?? 0), salida: j.usage?.output_tokens,
    }),
  },
  compatible: chat(""),
};

const explicacion = (estado: number) =>
  estado === 401 ? "La clave no es válida" : estado === 402 ? "La cuenta no tiene saldo" : estado === 403 ? "El proveedor no permite esta petición" : estado === 404 ? "El modelo o la dirección no existen"
    : estado === 408 || estado === 504 ? "El proveedor ha tardado demasiado" : estado === 429 ? "El proveedor está saturado o se ha alcanzado su límite" : estado >= 500 ? "El proveedor no funciona en este momento" : `El proveedor ha rechazado la petición (${estado})`;

/** Llama al proveedor. Los mensajes de error no incluyen nunca lo que responde, que podría repetir la clave o los datos enviados. */
export async function llamar(c: Conexion, ruta: string, opciones: { cuerpo?: Datos; cabeceras?: Record<string, string>; segundos: number; pedir?: typeof fetch }): Promise<Datos> {
  const a = proveedores[c.tipo];
  if (!a) throw new Fallo("Proveedor desconocido", "no");
  let r: Response;
  try {
    r = await (opciones.pedir ?? fetch)((c.url || a.base) + ruta, {
      method: opciones.cuerpo ? "POST" : "GET", redirect: "error", signal: AbortSignal.timeout(opciones.segundos * 1000),
      headers: { ...a.cabeceras(c.clave), ...opciones.cabeceras, "User-Agent": "mantenimiento/1.0", ...(opciones.cuerpo ? { "Content-Type": "application/json" } : {}) },
      ...(opciones.cuerpo ? { body: JSON.stringify(opciones.cuerpo) } : {}),
    });
  } catch (e) {
    const sinEnviar = /dns error|error trying to connect|tcp connect|connection refused|ECONNREFUSED|ENOTFOUND|certificate|redirect/i.test(String((e as Error).message) + String((e as any).cause?.code ?? ""));
    throw new Fallo((e as Error).name === "TimeoutError" ? "El proveedor ha tardado demasiado" : "No se ha podido hablar con el proveedor", sinEnviar ? "no" : "dudoso");
  }
  if (!r.ok) {
    await r.body?.cancel();
    throw new Fallo(explicacion(r.status), [408, 500, 502, 504, 520, 522, 524].includes(r.status) ? "dudoso" : "no", r.status);
  }
  try { return await r.json(); } catch { throw new Fallo("La respuesta del proveedor no se entiende o ha llegado cortada", "dudoso"); }
}

/** Una petición completa: devuelve lo generado con sus tokens y su coste, o un Fallo que dice si puede haberse cobrado. */
export async function generar(c: Conexion, e: Encargo | { vectores: string[]; sesion: string }, segundos: number, pedir?: typeof fetch): Promise<Resultado> {
  const a = proveedores[c.tipo], vectores = "vectores" in e;
  if (!a || (vectores && !a.vectores)) throw new Fallo("Este proveedor no ofrece esta función", "no");
  const p = vectores ? a.vectores!(c, e.vectores, e.sesion) : a.redactar(c, e);
  const j = await llamar(c, p.ruta, { cuerpo: p.cuerpo, cabeceras: p.cabeceras, segundos, pedir });
  const r = a.leer(j);
  const mal = j.error || j.choices?.[0]?.error;
  const vacio = vectores ? r.vectores?.length !== e.vectores.length || r.vectores.some((v) => !Array.isArray(v) || v.length === 0 || !v.every((x) => Number.isFinite(x))) : !r.texto?.trim();
  if (mal || vacio) throw new Fallo(mal ? "El proveedor ha devuelto un error" : "El modelo no ha respondido nada", "dudoso", 0, r);
  return r;
}

/** Una dirección escrita a mano solo puede ser de internet: el servidor no debe hacer de puente hacia su propia red. */
export async function direccionAdmitida(url: string, resolver: (nombre: string) => Promise<string[]>, ensayo = ""): Promise<boolean> {
  let u: URL;
  try { u = new URL(url); } catch { return false; }
  if (ensayo && u.origin === ensayo) return true;
  if (u.protocol !== "https:" || u.username || u.password || u.search || u.hash || !/^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z][a-z0-9-]*$/i.test(u.hostname)) return false;
  const ips = await resolver(u.hostname).catch(() => []);
  return ips.length > 0 && ips.every((ip) => ip.includes(":")
    ? /^[23]/.test(ip) && !/^2002:|^2001:(0{0,3}:|db8:)/i.test(ip)
    : !/^(0|10|127|22[4-9]|2[3-5]\d)\.|^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|^169\.254\.|^172\.(1[6-9]|2\d|3[01])\.|^192\.(168|0)\.|^198\.1[89]\./.test(ip));
}
