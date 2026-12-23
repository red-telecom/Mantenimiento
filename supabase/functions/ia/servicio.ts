// Lo que comparten las funciones «ia» y «comunicaciones»: acceso de servicio, modelos y redacción de respuestas con fuentes.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.43.4";
import { descifrar } from "./cifrado.ts";
import { direccionAdmitida, Fallo, proveedores } from "./proveedores.ts";
import { ejecutar, encargoAgente, type Medios, Rechazo, revisarCitas } from "./orquesta.ts";

export const entorno = (k: string) => Deno.env.get(k) ?? "";
export const servicio = createClient(entorno("SUPABASE_URL"), entorno("SUPABASE_SERVICE_ROLE_KEY"), { auth: { persistSession: false } });

export const resolver = async (nombre: string) => (await Promise.allSettled([Deno.resolveDns(nombre, "A"), Deno.resolveDns(nombre, "AAAA")])).flatMap((r) => (r.status === "fulfilled" ? r.value : []));
export const medios: Medios = {
  rpc: (n, d) => servicio.rpc(n, d) as any,
  ajustes: async (e, f) => (await servicio.from("ia_funciones").select("max_salida, max_segundos").eq("workspace_id", e).eq("funcion", f).eq("activa", true).maybeSingle()).data,
  descifrar: (id, c) => descifrar(entorno("IA_CLAVE"), id, c),
  claveMala: async (id) => { await servicio.from("ia_conexiones").update({ estado: "error", error: "La clave no es válida", comprobada_en: new Date().toISOString() }).eq("id", id); },
  pedir: async (u, o) => {
    // La dirección escrita a mano se vuelve a comprobar en cada uso: el nombre puede apuntar hoy a otro sitio.
    const fija = Object.values(proveedores).some((p) => p.base && String(u).startsWith(p.base + "/"));
    if (!fija && !(await direccionAdmitida(new URL(String(u)).origin, resolver, entorno("IA_ORIGEN_ENSAYO")))) throw new Fallo("La dirección no es pública", "no");
    return fetch(u, o);
  },
};

// Los vectores de dos modelos no se pueden comparar: en la búsqueda no se pasa a otro modelo.
export const soloModelo = (id: string): Medios => ({ ...medios, rpc: async (n, d) => { const r = await medios.rpc(n, d); return n === "ia_candidatas" && r.data ? { ...r, data: r.data.filter((x: any) => x.modelo_id === id) } : r; } });


/** Vector de una pregunta con el modelo de búsqueda. Sin él queda la búsqueda por palabras. */
export async function vectorDe(empresa: string, usuario: string, pregunta: string, peticion: string = crypto.randomUUID()): Promise<{ p_modelo?: string; p_vector?: string }> {
  try {
    const { data: modelo } = await servicio.rpc("ia_modelo_busqueda", { p_workspace: empresa });
    const r = await ejecutar({ empresa, usuario, peticion, funcion: "busqueda", encargo: () => ({ vectores: [pregunta], sesion: usuario }) }, soloModelo(modelo));
    return { p_modelo: modelo, p_vector: JSON.stringify(r.vectores![0]) };
  } catch (e) { if (!(e instanceof Rechazo)) throw e; return {}; }
}

/** Redacta la respuesta a una consulta ya registrada, con las fuentes que puede ver quien la hizo. */
export async function responder(consulta: string, funcion: string, usuario: string, imagen: any, puede: (empresa: string) => Promise<void>) {
  const { data: c } = await servicio.rpc("agente_contexto", { p_consulta: consulta, p_usuario: usuario });
  if (!c) throw new Rechazo("Consulta no disponible", 404);
  if (c.respuesta) return { respuesta: c.respuesta, citas: c.citas, modelo: c.modelo }; // repetir no vuelve a gastar
  await puede(c.empresa);
  if (funcion === "vision") {
    if (!/^image\/(jpeg|png|webp)$/.test(imagen?.tipo) || typeof imagen.datos !== "string" || imagen.datos.length > 6_000_000 || !/^[A-Za-z0-9+/]+=*$/.test(imagen.datos)) throw new Rechazo("La imagen tiene que ser JPG, PNG o WEBP de hasta 4 MB", 400);
    imagen = { tipo: imagen.tipo, datos: imagen.datos };
  } else {
    imagen = undefined;
    if (!c.fuentes.length) throw new Rechazo(c.restringidas ? "Las fuentes encontradas son restringidas y no se envían a la inteligencia artificial" : "No hay fuentes para responder", 409);
  }
  const r = await ejecutar({ empresa: c.empresa, usuario, peticion: consulta, funcion, encargo: (max) => ({ ...encargoAgente(c, funcion, imagen), max, sesion: consulta }) }, medios);
  const v = revisarCitas(r.texto!, c.fuentes.map((f: { n: number }) => f.n));
  if (r.cortada) v.texto += "\n\n(Respuesta cortada: ha llegado a la longitud máxima.)";
  const { error } = await servicio.rpc("agente_responder", { p_consulta: consulta, p_funcion: funcion, p_operacion: r.operacion, p_modelo: r.modelo, p_texto: v.texto, p_citas: v.citas });
  if (error) console.error("ia: respuesta sin guardar", error.code);
  return { respuesta: v.texto, citas: v.citas, modelo: r.modelo };
}

export const enBase64 = (b: Uint8Array) => { let s = ""; for (let i = 0; i < b.length; i += 32768) s += String.fromCharCode(...b.subarray(i, i + 32768)); return btoa(s); };
