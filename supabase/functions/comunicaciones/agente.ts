// El agente de ingeniería en una conversación, igual en todos los canales. Permisos, fuentes, registro y a quién le toca contestar los pone la base de datos.
import { Rechazo } from "../ia/orquesta.ts";

type Fuente = { n: number; titulo: string; version: number; ubicacion: string | null; texto: string };
type Adjunto = { id: string; mime: string; ruta: string | null; estado: string; tamano: number | null; propio: boolean };
export type Turno = { mensaje: string; canal: string; texto: string; usuario: string; empresa: string; ia: string[]; funciones: string[]; adjuntos: Adjunto[] };
export type Medios = {
  consultar: (t: Turno, pregunta: string) => PromiseLike<{ data: any; error: { code?: string; message: string } | null }>;
  trabajos: (t: Turno) => Promise<{ orden: string; titulo: string; incidencia: string | null; zona: string | null; vence: string | null }[]>;
  imagen: (a: Adjunto) => Promise<{ tipo: string; datos: string }>;
  transcribir: (t: Turno, a: Adjunto) => Promise<string>;
  responder: (consulta: string, funcion: string, usuario: string, imagen?: { tipo: string; datos: string }) => Promise<{ respuesta: string; citas: number[] }>;
};
export type Respuesta = { textos: string[]; a_persona: boolean };
export const MAX_IMAGEN = 4_000_000, MAX_AUDIO = 2_000_000;
export const ayuda = "Soy el agente de consulta técnica de MantenimientoRed.\n\n• Escribe una pregunta y busco en la documentación publicada.\n• Una foto con la pregunta: la analizo.\n• /diagnostico seguido de los síntomas: causas posibles y comprobaciones.\n• /trabajos: tus órdenes abiertas.\n• /persona: te atiende alguien del equipo.\n• /desvincular: olvido este chat.\n\nNo cierro incidencias ni cambio datos. No envíes datos de clientes.";

/** Trozos que admite un mensaje, cortados en un salto de línea si lo hay. */
export function trocear(texto: string, max = 4000): string[] {
  const r: string[] = [];
  while (texto.length > max) {
    const corte = texto.lastIndexOf("\n", max), n = corte > max / 2 ? corte : max;
    r.push(texto.slice(0, n)); texto = texto.slice(n).trimStart();
  }
  return texto ? [...r, texto] : r;
}
const cita = (f: Fuente) => `[${f.n}] ${[f.titulo, `versión ${f.version}`, f.ubicacion].filter(Boolean).join(", ")}`;
const fecha = (v: string) => new Date(v).toLocaleString("es-ES", { timeZone: "Europe/Madrid", dateStyle: "short", timeStyle: "short" });

export async function atender(t: Turno, c: Medios): Promise<Respuesta> {
  let inicio = "";
  const decir = (x: string, a_persona = false) => ({ textos: trocear(inicio + x), a_persona });
  try {
    let texto = t.texto.trim();
    const suelta = texto.match(/^\/?(ayuda|trabajos|persona)$/i)?.[1], orden = (suelta ?? texto.match(/^\/([\wáéíóú]+)/)?.[1])?.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    if (orden === "persona") return decir("Aviso al equipo. Te contestará una persona por aquí.", true);
    if (orden === "trabajos") {
      const l = await c.trabajos(t);
      return decir(l.length ? `Tus órdenes abiertas:\n\n${l.slice(0, 15).map((o) => `• ${o.orden} ${o.titulo}${o.zona ? ` (${o.zona})` : ""}${o.vence ? `. Vence: ${fecha(o.vence)}` : ""}`).join("\n")}${l.length > 15 ? `\n\nY ${l.length - 15} más en la aplicación.` : ""}` : "No tienes órdenes abiertas.");
    }
    if (orden && orden !== "diagnostico") return decir(ayuda);
    if (orden) texto = texto.replace(/^\/\S+\s*/, "");
    const propios = t.adjuntos.filter((a) => a.propio), voz = propios.find((a) => a.mime.startsWith("audio/"));
    if (propios.some((a) => a.estado !== "listo")) return decir("No he podido leer el fichero. Admito fotos, notas de voz, PDF y documentos de oficina de hasta 20 MB. Lo revisará una persona.", true);
    if (voz && !texto) {
      if (!t.ia.includes("transcripcion") || (voz.tamano ?? 0) > MAX_AUDIO) return decir("No puedo escuchar esta nota de voz. La oirá una persona; si es urgente, escribe la pregunta.", true);
      try { texto = (await c.transcribir(t, voz)).trim(); } catch (e) { if (!(e instanceof Rechazo)) throw e; return decir("No he podido entender la nota de voz. La oirá una persona; si es urgente, escribe la pregunta.", true); }
      inicio = `He entendido: «${texto.slice(0, 600)}»\n\n`;
    } else if (propios.some((a) => !a.mime.startsWith("image/"))) return decir("He recibido el fichero. Lo revisará una persona.", true);
    const foto = t.adjuntos.find((a) => /^image\/(jpeg|png|webp)$/.test(a.mime) && a.estado === "listo");
    if (!texto) return decir(foto ? "He recibido la foto. ¿Qué quieres saber de ella?" : "Escribe la pregunta o envía una foto con la pregunta.");
    if (texto.length > 2000) return decir("La pregunta es demasiado larga: 2.000 caracteres como máximo.");
    if ((foto?.tamano ?? 0) > MAX_IMAGEN) return decir("La imagen tiene que ser de hasta 4 MB.");

    const { data: q, error } = await c.consultar(t, texto);
    if (error?.code === "42501") return decir("Tu usuario no tiene acceso a la documentación técnica. Te contestará una persona.", true);
    if (error?.code === "23514") return decir(error.message);
    if (error) throw error;
    const fuentes: Fuente[] = q.fuentes, funcion = foto ? "vision" : orden ?? "consulta";
    let aviso = "";
    if (t.ia.includes(funcion) && (foto || fuentes.length)) {
      try {
        const r = await c.responder(q.id, funcion, t.usuario, foto && await c.imagen(foto)), citadas = fuentes.filter((f) => r.citas.includes(f.n));
        return decir([r.respuesta, citadas.length ? `Fuentes:\n${citadas.map(cita).join("\n")}` : "", "Respuesta de IA: compruébala antes de actuar."].filter(Boolean).join("\n\n"));
      } catch (e) {
        if (!(e instanceof Rechazo)) throw e;
        aviso = `${e.message}.\n\n`;
      }
    } else if (foto) aviso = "No puedo analizar imágenes por este canal. Busco solo por el texto.\n\n";
    if (fuentes.length) return decir(`${aviso}Esto dice la documentación publicada:\n\n${fuentes.slice(0, 3).map((f) => `${cita(f)}\n${f.texto.slice(0, 900)}`).join("\n\n")}`);
    return q.restringidas ? decir(`${aviso}La documentación que trata esto es restringida. Consúltala en la aplicación.`) : decir(`${aviso}No hay documentación publicada que trate esto. Lo revisará una persona.`, true);
  } catch (e) {
    console.error("agente", (e as { code?: string }).code ?? (e as Error).name);
    return decir("No se ha podido completar. Lo revisará una persona.", true);
  }
}
