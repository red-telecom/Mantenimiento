// Envía los avisos pendientes de email_notification_queue, un correo por persona.
// La llama correos.sh desde el servidor con la clave de servicio; nadie más puede.
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.43.4";
import { buildEmail, escapeHtml } from "../_shared/email_template.ts";
import { configCorreo, enviarCorreo } from "../_shared/correo.ts";

type Pendiente = {
  id: string;
  user_id: string;
  subject: string;
  preview_text: string | null;
  cta_label: string | null;
  cta_url: string | null;
};

const CLAVE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const SITIO = Deno.env.get("SITE_URL") || "https://mantenimientored.es";
const responder = (estado: number, cuerpo: unknown) =>
  new Response(JSON.stringify(cuerpo), { status: estado, headers: { "Content-Type": "application/json" } });

const seccion = (p: Pendiente) => `
  <div style="border-left: 4px solid #0d4f8b; padding: 12px 16px; margin: 0 0 14px 0; background: #f5f8fc; border-radius: 0 8px 8px 0;">
    <p style="margin: 0 0 4px 0; font-weight: 600; color: #1f2937;">${escapeHtml(p.subject)}</p>
    ${p.preview_text ? `<p style="margin: 0 0 6px 0; color: #4b5563; font-size: 14px;">${escapeHtml(p.preview_text)}</p>` : ""}
    ${p.cta_url?.startsWith("/") ? `<a href="${SITIO}/#${escapeHtml(p.cta_url)}" style="color: #0d4f8b; font-weight: 600;">${escapeHtml(p.cta_label ?? "Abrir")}</a>` : ""}
  </div>`;

serve(async (req: Request) => {
  if (req.headers.get("authorization") !== `Bearer ${CLAVE}`) return responder(401, { error: "Solo para el servidor" });
  const correo = configCorreo();
  if (!correo) return responder(500, { error: "SMTP sin configurar" });

  const base = createClient(Deno.env.get("SUPABASE_URL")!, CLAVE);
  const { data, error } = await base.rpc("correos_pendientes");
  if (error) return responder(500, { error: error.message });

  const porPersona = new Map<string, Pendiente[]>();
  for (const p of (data ?? []) as Pendiente[]) porPersona.set(p.user_id, [...(porPersona.get(p.user_id) ?? []), p]);

  let enviados = 0;
  const fallos: string[] = [];
  for (const [persona, avisos] of porPersona) {
    const ids = avisos.map((p) => p.id);
    try {
      const { data: u, error: e } = await base.from("users").select("email").eq("id", persona).maybeSingle();
      if (e || !u?.email) throw new Error(e?.message ?? "La persona no tiene correo");
      const asunto = avisos.length === 1 ? avisos[0].subject : `${avisos.length} avisos de plazo`;
      await enviarCorreo(correo, {
        to: u.email,
        subject: `MantenimientoRed: ${asunto}`,
        html: buildEmail({
          preheader: asunto,
          title: "Avisos de plazo",
          bodyHtml: avisos.map(seccion).join(""),
          ctaLabel: "Abrir MantenimientoRed",
          ctaUrl: `${SITIO}/#/notifications`,
        }),
      });
      const { error: marca } = await base.rpc("mark_digest_emails_delivered", { p_ids: ids });
      if (marca) throw new Error(marca.message);
      enviados += ids.length;
    } catch (e) {
      const motivo = e instanceof Error ? e.message : String(e);
      fallos.push(motivo);
      await base.rpc("mark_digest_emails_failed", { p_ids: ids, p_error: motivo });
    }
  }
  return responder(fallos.length ? 502 : 200, { enviados, fallos });
});
