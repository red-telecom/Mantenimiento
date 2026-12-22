import nodemailer from "npm:nodemailer@6.9.16";

// Mismo servidor SMTP que Auth (variables SMTP_* de Supabase). No depende de ningún proveedor concreto.
export interface ConfigCorreo {
  host: string;
  port: number;
  user: string;
  pass: string;
  from: { name: string; address: string };
}

export interface Correo {
  to: string;
  subject: string;
  html: string;
  attachments?: Array<{ filename: string; content: string }>; // contenido en base64
}

export function configCorreo(): ConfigCorreo | null {
  const host = Deno.env.get("SMTP_HOST");
  const address = Deno.env.get("SMTP_ADMIN_EMAIL");
  if (!host || !address) return null;
  return {
    host,
    port: Number(Deno.env.get("SMTP_PORT") || "587"),
    user: Deno.env.get("SMTP_USER") ?? "",
    pass: Deno.env.get("SMTP_PASS") ?? "",
    from: { name: Deno.env.get("SMTP_SENDER_NAME") || "MantenimientoRed", address },
  };
}

export async function enviarCorreo(config: ConfigCorreo, correo: Correo): Promise<{ id?: string }> {
  const transporte = nodemailer.createTransport({
    host: config.host,
    port: config.port,
    secure: config.port === 465,
    // Nunca enviar la contraseña en claro. La excepción es el buzón interno de pruebas de Docker.
    requireTLS: config.port !== 465 && config.host !== "supabase-mail",
    auth: config.user ? { user: config.user, pass: config.pass } : undefined,
    disableFileAccess: true,
    disableUrlAccess: true,
  });
  const { messageId } = await transporte.sendMail({
    from: config.from,
    to: correo.to,
    subject: correo.subject,
    html: correo.html,
    attachments: correo.attachments?.map((a) => ({ ...a, encoding: "base64" })),
  });
  return { id: messageId };
}
