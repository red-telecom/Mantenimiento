// El agente de ingeniería por Telegram. Solo conversaciones privadas y vinculadas; permisos, fuentes y registro los pone la base de datos.
import { Rechazo } from "./orquesta.ts";

type Imagen = { tipo: string; datos: string };
type Fuente = { n: number; titulo: string; version: number; ubicacion: string | null; texto: string };
export type Canal = {
  rpc: (nombre: string, datos: Record<string, unknown>) => PromiseLike<{ data: any; error: { code?: string; message: string } | null }>;
  enviar: (chat: number, texto: string) => Promise<void>;
  consultar: (chat: number, pregunta: string) => PromiseLike<{ data: any; error: { code?: string; message: string } | null }>;
  imagen: (id: string) => Promise<Imagen>;
  responder: (consulta: string, funcion: string, usuario: string, imagen?: Imagen) => Promise<{ respuesta: string; citas: number[] }>;
};
const MAX_IMAGEN = 4_000_000;
export const ayuda = "Soy el agente de consulta técnica de MantenimientoRed.\n\n• Escribe una pregunta y busco en la documentación publicada.\n• /diagnostico seguido de los síntomas: causas posibles y comprobaciones.\n• Una foto con la pregunta en el mismo mensaje: la analizo.\n• /desvincular: olvido este chat.\n\nNo cierro incidencias ni cambio datos. No envíes datos de clientes.";
const sinVincular = "Este chat no está vinculado. En MantenimientoRed abre Conocimiento y pulsa «Telegram».";

/** Trozos que admite Telegram, cortados en un salto de línea si lo hay. */
export function trocear(texto: string, max = 4000): string[] {
  const r: string[] = [];
  while (texto.length > max) {
    const corte = texto.lastIndexOf("\n", max), n = corte > max / 2 ? corte : max;
    r.push(texto.slice(0, n)); texto = texto.slice(n).trimStart();
  }
  return texto ? [...r, texto] : r;
}
const cita = (f: Fuente) => `[${f.n}] ${[f.titulo, `versión ${f.version}`, f.ubicacion].filter(Boolean).join(", ")}`;

export async function atender(m: any, c: Canal): Promise<void> {
  if (m?.chat?.type !== "private" || m.from?.is_bot) return;
  const chat: number = m.chat.id, decir = async (t: string) => { for (const x of trocear(t)) await c.enviar(chat, x); };
  let texto = String(m.text ?? m.caption ?? "").trim();
  const [orden, resto] = [texto.match(/^\/(\w+)/)?.[1]?.toLowerCase(), texto.replace(/^\/\w+(@\w+)?\s*/, "")];
  let guardada = false;
  try {
    if (orden === "start" && resto) {
      const { data, error } = await c.rpc("telegram_vincular", { p_codigo: resto, p_chat: chat });
      if (error) throw error;
      return await decir(data ? `Chat vinculado a ${data}. Lo que preguntes queda a su nombre. Si no eres tú, envía /desvincular.\n\n${ayuda}` : "El código no vale o ha caducado. Pide otro en MantenimientoRed.");
    }
    if (orden === "desvincular") { const { error } = await c.rpc("telegram_olvidar", { p_chat: chat }); if (error) throw error; return await decir("Chat desvinculado."); }
    if (orden && orden !== "diagnostico") return await decir(ayuda);
    if (orden) texto = resto;
    const foto = m.photo?.filter((f: any) => !(f.file_size > MAX_IMAGEN)).at(-1) ?? (/^image\/(jpeg|png|webp)$/.test(m.document?.mime_type) ? m.document : null);
    if (!texto) return await decir(foto ? "Envía la foto con la pregunta en el mismo mensaje." : "Escribe la pregunta o envía una foto con la pregunta en el mismo mensaje.");
    if (texto.length > 2000) return await decir("La pregunta es demasiado larga: 2.000 caracteres como máximo.");
    if (foto?.file_size > MAX_IMAGEN) return await decir("La imagen tiene que ser de hasta 4 MB.");

    const { data: q, error } = await c.consultar(chat, texto);
    if (error?.code === "42501") return await decir(sinVincular);
    if (error?.code === "23514") return await decir(error.message);
    if (error) throw error;
    const fuentes: Fuente[] = q.fuentes, funcion = foto ? "vision" : orden ?? "consulta";
    let aviso = "";
    if (q.ia.includes(funcion) && (foto || fuentes.length)) {
      try {
        const r = await c.responder(q.id, funcion, q.usuario, foto ? await c.imagen(foto.file_id) : undefined);
        guardada = true;
        const citadas = fuentes.filter((f) => r.citas.includes(f.n));
        return await decir([r.respuesta, citadas.length ? `Fuentes:\n${citadas.map(cita).join("\n")}` : "", "Respuesta de IA: compruébala antes de actuar."].filter(Boolean).join("\n\n"));
      } catch (e) {
        if (!(e instanceof Rechazo)) throw e;
        aviso = `${e.message}.\n\n`;
      }
    } else if (foto) aviso = "El análisis de imágenes no está activado. Busco solo por el texto.\n\n";
    if (fuentes.length) return await decir(`${aviso}Esto dice la documentación publicada:\n\n${fuentes.slice(0, 3).map((f) => `${cita(f)}\n${f.texto.slice(0, 900)}`).join("\n\n")}`);
    await decir(aviso + (q.restringidas ? "La documentación que trata esto es restringida. Consúltala en la aplicación." : "No hay ninguna fuente publicada que trate esto. La pregunta queda apuntada para ingeniería."));
  } catch (e) {
    console.error("telegram", (e as { code?: string }).code ?? (e as Error).name);
    // Una respuesta ya pagada no se vuelve a pedir: está en el historial.
    await decir(guardada ? "La respuesta no se ha podido enviar completa. La tienes en MantenimientoRed, en el historial de Conocimiento." : "No se ha podido completar. Inténtalo de nuevo dentro de un momento.");
  }
}
