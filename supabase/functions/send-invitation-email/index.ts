import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.43.4";
import {
  buildEmail,
  escapeHtml,
} from "../_shared/email_template.ts";
import { configCorreo, enviarCorreo } from "../_shared/correo.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

// Mismos nombres que lib/models/user_role.dart
const ROLES: Record<string, string> = {
  master_admin: "Administrador principal",
  admin: "Administrador",
  project_manager: "Coordinación",
  field_technician: "Técnico",
  client: "Cliente",
  vendor: "Contrata",
};

serve(async (req: Request) => {
  // Handle CORS preflight
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // Verify the JWT token using Supabase client
    const authHeader = req.headers.get("authorization");
    if (!authHeader) {
      return new Response(
        JSON.stringify({ error: "Missing authorization header" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Get Supabase URL and anon key from environment
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");

    if (!supabaseUrl || !supabaseAnonKey) {
      console.error("Supabase configuration missing");
      return new Response(
        JSON.stringify({ error: "Server configuration error" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // Create Supabase client with the user's JWT
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: {
        headers: { Authorization: authHeader },
      },
    });

    // Verify the user is authenticated by getting their info
    const { data: { user }, error: authError } = await supabase.auth.getUser();

    if (authError || !user) {
      console.error("Auth verification failed:", authError?.message);
      return new Response(
        JSON.stringify({ error: "Invalid or expired authentication token" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    console.log(`Request authenticated for user: ${user.id}`);

    const correo = configCorreo();
    const SITE_URL = Deno.env.get("SITE_URL") || "https://mantenimientored.es";

    if (!correo) {
      console.error("SMTP sin configurar");
      return new Response(
        JSON.stringify({ error: "Email service not configured" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { token } = await req.json();

    // Los datos salen de la invitación guardada y RLS solo se la muestra a quien administra el espacio:
    // así nadie puede usar esta función para enviar correos arbitrarios.
    const { data: invitacion } = await supabase
      .from("workspace_invitations")
      .select("email, role, workspaces(name), workspace_role_templates(name)")
      .eq("token", String(token ?? ""))
      .eq("status", "pending")
      .maybeSingle();

    if (!invitacion) {
      return new Response(
        JSON.stringify({ error: "Invitation not found or access denied" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { data: autor } = await supabase.from("users").select("display_name, email").eq("id", user.id).maybeSingle();
    const email = invitacion.email as string;
    const workspaceName = (invitacion.workspaces as unknown as { name: string }).name;
    const inviterName = autor?.display_name || autor?.email || user.email || "El equipo";

    const inviteUrl = `${SITE_URL}/#/invite/${token}`;
    const displayRole = (invitacion.workspace_role_templates as unknown as { name: string } | null)?.name ??
      ROLES[invitacion.role as string] ?? "Miembro del equipo";
    const safeWorkspaceName = escapeHtml(workspaceName);
    const safeInviterName = escapeHtml(inviterName);
    const safeEmail = escapeHtml(email);
    const safeDisplayRole = escapeHtml(displayRole);

    const html = buildEmail({
      preheader: `${inviterName} te invita a ${workspaceName}`,
      title: "Invitación a MantenimientoRed",
      bodyHtml: `
        <p style="margin: 0 0 12px 0;"><strong>${safeInviterName}</strong> te invita a unirte a <strong>${safeWorkspaceName}</strong>.</p>
        <p style="margin: 0 0 12px 0;">
          Rol asignado:
          <span style="display: inline-block; background: #e7eef7; color: #0d4f8b; border-radius: 999px; padding: 4px 12px; font-size: 13px; font-weight: 600;">
            ${safeDisplayRole}
          </span>
        </p>
        <p style="margin: 0 0 12px 0;">La invitación caduca en 7 días.</p>
        <p style="margin: 0; font-size: 13px; color: #516173;">Si el botón no funciona, abre este enlace:<br/><a href="${inviteUrl}" style="color: #0d4f8b; word-break: break-all;">${inviteUrl}</a></p>
      `,
      ctaLabel: "Aceptar invitación",
      ctaUrl: inviteUrl,
      footerHtml: `<p style="margin: 0;">Invitación enviada a <strong>${safeEmail}</strong>.</p><p style="margin: 8px 0 0 0;">Si no la esperabas, puedes ignorar este correo.</p>`,
    });

    const result = await enviarCorreo(correo, {
      to: email,
      subject: `MantenimientoRed: invitación a ${workspaceName}`,
      html,
    });

    return new Response(
      JSON.stringify({ success: true, id: result.id }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error("Error sending invitation email:", error);
    return new Response(
      JSON.stringify({ error: message }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
