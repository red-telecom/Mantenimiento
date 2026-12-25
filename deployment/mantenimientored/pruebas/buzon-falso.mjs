// Un buzón de ensayo: lo justo de IMAP (solo lectura) y de SMTP para las pruebas. No guarda nada en disco.
import { createServer } from "node:net";

export function buzonFalso(clave = "clave de ensayo") {
  const b = { validez: 7, correos: [], fechas: [], enviados: [], ordenes: [], rechazo: null, corta: false };
  const meses = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(" ");
  /** Añade un correo al buzón y devuelve su número. */
  b.llega = (crudo, fecha = new Date()) => { b.fechas.push(fecha); return b.correos.push(Buffer.from(crudo.replaceAll("\n", "\r\n"))); };
  b.imap = createServer((s) => {
    let resto = "";
    s.on("error", () => {});
    s.write("* OK listo\r\n");
    s.on("data", (d) => {
      const lineas = (resto + d).split("\r\n");
      resto = lineas.pop();
      for (const l of lineas) {
        const [, etiqueta, orden] = l.match(/^(\S+) (.*)$/) ?? [];
        if (!etiqueta) continue;
        b.ordenes.push(orden.startsWith("LOGIN") ? "LOGIN" : orden);
        const bien = () => s.write(`${etiqueta} OK hecho\r\n`);
        let m;
        if (orden.startsWith("LOGIN")) { if (orden.endsWith(`"${clave}"`)) bien(); else s.write(`${etiqueta} NO credenciales\r\n`); }
        else if (orden === "EXAMINE INBOX") { s.write(`* OK [UIDVALIDITY ${b.validez}] ok\r\n* OK [UIDNEXT ${b.correos.length + 1}] ok\r\n`); bien(); }
        else if ((m = orden.match(/^UID SEARCH UID (\d+):\* SINCE (\S+)$/))) {
          const desde = +m[1], dia = Date.parse(m[2].replaceAll("-", " ") + " UTC");
          s.write(`* SEARCH ${b.correos.map((_, i) => i + 1).filter((u) => u >= desde && b.fechas[u - 1] >= dia).join(" ")}\r\n`); bien();
        } else if ((m = orden.match(/^UID FETCH (\d+) \(RFC822\.SIZE INTERNALDATE\)$/))) {
          const f = new Date(b.fechas[m[1] - 1].getTime() - 5 * 3_600_000).toISOString(), [a, mes, d] = f.slice(0, 10).split("-");
          s.write(`* ${m[1]} FETCH (UID ${m[1]} RFC822.SIZE ${b.correos[m[1] - 1].length} INTERNALDATE "${d}-${meses[mes - 1]}-${a} ${f.slice(11, 19)} -0500")\r\n`); bien();
        }
        else if ((m = orden.match(/^UID FETCH (\d+) BODY\.PEEK\[(HEADER)?\]$/))) {
          let c = b.correos[m[1] - 1];
          if (m[2]) c = c.subarray(0, c.indexOf("\r\n\r\n") + 4);
          // En dos trozos, para que el cliente tenga que juntarlos.
          s.write(`* ${m[1]} FETCH (UID ${m[1]} BODY[] {${c.length}}\r\n`); s.write(c.subarray(0, 40)); setTimeout(() => { s.write(c.subarray(40)); s.write(")\r\n"); bien(); }, 5);
        } else if (orden === "LOGOUT") { bien(); s.end(); }
        else s.write(`${etiqueta} BAD no admitido\r\n`); // cualquier orden que marque o borre falla aquí
      }
    });
  });
  b.smtp = createServer((s) => {
    let resto = "", datos = null, para = [];
    s.on("error", () => {});
    s.write("220 ensayo\r\n");
    s.on("data", (d) => {
      const lineas = (resto + d).split("\r\n");
      resto = lineas.pop();
      for (const l of lineas) {
        if (datos !== null) {
          if (l !== ".") { datos.push(l.replace(/^\./, "")); continue; }
          b.enviados.push({ para, texto: datos.join("\n") }); datos = null;
          if (b.corta) s.destroy(); else s.write("250 ok\r\n"); // el corte: ya lo tiene, pero no lo confirma
        } else if (/^EHLO/i.test(l)) s.write("250-ensayo\r\n250 AUTH PLAIN LOGIN\r\n");
        else if (/^AUTH/i.test(l)) s.write("235 ok\r\n");
        else if (/^RCPT/i.test(l)) { if (b.rechazo) s.write(b.rechazo + "\r\n"); else { para.push(l.match(/<(.*)>/)[1]); s.write("250 ok\r\n"); } }
        else if (/^DATA/i.test(l)) { datos = []; s.write("354 sigue\r\n"); }
        else if (/^QUIT/i.test(l)) { s.write("221 adiós\r\n"); s.end(); }
        else { if (/^(MAIL|RSET)/i.test(l)) para = []; s.write("250 ok\r\n"); }
      }
    });
  });
  return b;
}
