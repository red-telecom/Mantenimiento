// Solo CI: proveedor de IA simulado, con la API de chat que comparten los servicios compatibles. Cuenta lo que se le pide.
import { createServer } from 'node:http';

let pedidas = 0;
const vector = (t) => { const v = Array(8).fill(0.01); for (const c of t.toLowerCase()) v[c.charCodeAt(0) % 8]++; return v; };
createServer(async (req, res) => {
  let cuerpo = ''; for await (const t of req) cuerpo += t;
  const manda = (estado, j) => { res.writeHead(estado, { 'content-type': 'application/json' }); res.end(JSON.stringify(j)); };
  if (req.url === '/pedidas') return manda(200, { pedidas });
  if (req.headers.authorization !== 'Bearer clave-de-ensayo-0001') return manda(401, { error: 'no' });
  if (req.url === '/v1/models') return manda(200, { data: [{ id: 'ensayo-gratuito' }, { id: 'ensayo-pago' }, { id: 'ensayo-vectores' }] });
  pedidas++;
  const j = JSON.parse(cuerpo);
  if (req.url === '/v1/embeddings') return manda(200, { model: j.model, data: j.input.map((t, index) => ({ index, embedding: vector(t) })), usage: { prompt_tokens: 5 } });
  const sistema = j.messages[0].content;
  const texto = sistema.includes('asistente de uso') ? '{"texto": "Abre Incidencias y pulsa «Incidencia».", "articulos": ["crear-incidencia", "no-existe"]}' : sistema.includes('"prioridad"') ? '{"tipo": 1, "prioridad": "high", "motivo": "El aviso habla de un corte."}'
    : sistema.includes('informes técnicos') ? 'Resumen: incidencia sintética. Faltan datos de cierre.' : 'Se mide con reflectometría en los dos sentidos [1]. No consta en ninguna fuente [99].';
  manda(200, { id: `e-${pedidas}`, model: j.model, choices: [{ message: { content: texto }, finish_reason: 'stop' }], usage: { prompt_tokens: 120, completion_tokens: 30 } });
}).listen(9911, '0.0.0.0');
