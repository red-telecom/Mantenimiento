// Lee el texto de un documento de la biblioteca técnica. Trabaja con la sesión de quien lo pide: no usa la clave de servicio.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.43.4";
import { unzipSync } from "npm:fflate@0.8.2";
import { extractText, getDocumentProxy } from "npm:unpdf@0.12.1";
import { extraer, type Fragmento } from "./extraer.ts";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type" };
const responde = (estado: number, cuerpo: unknown) => new Response(JSON.stringify(cuerpo), { status: estado, headers: { ...cors, "Content-Type": "application/json" } });

async function paginas(datos: Uint8Array): Promise<string[]> {
  try {
    const { text } = await extractText(await getDocumentProxy(datos), { mergePages: false });
    return text as string[];
  } catch {
    throw new Error("No se ha podido abrir el PDF: está dañado o protegido con contraseña.");
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const bd = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } }, auth: { persistSession: false },
    });
    const { id } = await req.json();
    const { data: doc } = await bd.from("conocimientos").select("ruta, estado").eq("id", String(id)).eq("clase", "documento").maybeSingle();
    if (!doc) return responde(404, { error: "Documento no disponible" });
    if (doc.estado !== "borrador") return responde(409, { error: "Solo se lee un borrador" });
    let fragmentos: Fragmento[] = [], resultado = "lista", error: string | null = null;
    try {
      const { data: fichero, error: fallo } = await bd.storage.from("conocimiento").download(doc.ruta);
      if (fallo || !fichero) throw new Error("No se encuentra el fichero.");
      fragmentos = await extraer(doc.ruta.split(".").pop()!, new Uint8Array(await fichero.arrayBuffer()), { descomprimir: (d, filter) => unzipSync(d, { filter }), paginas });
    } catch (e) {
      resultado = "error"; error = (e as Error).message;
    }
    const { data: n, error: rechazo } = await bd.rpc("conocimiento_indexar", { p_id: id, p_ruta: doc.ruta, p_fragmentos: fragmentos, p_resultado: resultado, p_error: error });
    if (rechazo) return responde(rechazo.code === "42501" ? 403 : 409, { error: rechazo.message });
    return responde(200, { fragmentos: n, resultado: resultado === "lista" && n === 0 ? "sin_texto" : resultado, error });
  } catch (e) {
    console.error("conocimiento-extraer", (e as Error).name);
    return responde(500, { error: "No se ha podido leer el documento" });
  }
});
