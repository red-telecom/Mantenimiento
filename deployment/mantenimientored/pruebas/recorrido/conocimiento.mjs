// Solo CI: sube un documento sintético de cada formato, comprueba lo que se lee y que la consulta cita el sitio exacto.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { documentos, escaneada, pdf } from './documentos.mjs';

const API = 'http://127.0.0.1:8000', empresa = 'dddddddd-0000-4000-8000-000000000001';
const { CORREO, CORREO_TECNICO, CLAVE, CLAVE_PUBLICA } = process.env;
const tipos = { pdf: 'application/pdf', docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', md: 'text/markdown' };
const pide = async (sesion, ruta, cuerpo, cabeceras = {}) => {
  const r = await fetch(API + ruta, { method: 'POST', headers: { apikey: CLAVE_PUBLICA, authorization: `Bearer ${sesion ?? CLAVE_PUBLICA}`, 'content-type': 'application/json', prefer: 'return=representation', ...cabeceras },
    body: cuerpo instanceof Uint8Array ? cuerpo : JSON.stringify(cuerpo) });
  const t = await r.text(); return { estado: r.status, datos: t ? JSON.parse(t) : null };
};
const entra = async (email) => (await pide(null, '/auth/v1/token?grant_type=password', { email, password: CLAVE })).datos.access_token;
const [admin, tecnico] = await Promise.all([entra(CORREO), entra(CORREO_TECNICO)]);
const lee = (sesion, id) => pide(sesion, '/functions/v1/conocimiento-extraer', { id });

async function sube(titulo, tipo, datos) {
  const ruta = `${empresa}/${randomUUID()}.${tipo}`;
  const s = await pide(admin, `/storage/v1/object/conocimiento/${ruta}`, datos, { 'content-type': tipos[tipo] });
  assert.equal(s.estado, 200, JSON.stringify(s.datos));
  const f = await pide(admin, '/rest/v1/conocimientos', { workspace_id: empresa, clase: 'documento', titulo, ruta, fichero: `${titulo}.${tipo}`, extraccion: 'pendiente', global: true });
  assert.equal(f.estado, 201, JSON.stringify(f.datos));
  return f.datos[0].id;
}

const ids = {};
for (const [titulo, tipo, clave, espera] of [['Manual sintético', 'pdf', 'pdf', ['lista', 2]], ['Copia escaneada', 'pdf', 'escaneado', ['sin_texto', 0]], ['Procedimiento sintético', 'docx', 'docx', ['lista', 2]],
  ['Tabla sintética', 'xlsx', 'xlsx', ['lista', 1]], ['Notas sintéticas', 'md', 'md', ['lista', 2]], ['Fichero falso', 'pdf', 'falso', ['error', 0]]]) {
  const id = ids[clave] = await sube(titulo, tipo, documentos[clave]);
  const r = await lee(admin, id);
  assert.deepEqual([r.estado, r.datos.resultado, r.datos.fragmentos], [200, ...espera], `${titulo}: ${JSON.stringify(r.datos)}`);
}
assert.equal((await lee(admin, ids.pdf)).datos.fragmentos, 2, 'leer otra vez no duplica');
assert.equal((await lee(tecnico, ids.pdf)).estado, 404, 'un técnico no puede leer borradores');
assert.equal((await lee(null, ids.pdf)).estado, 404, 'sin sesión no se lee nada');
for (const clave of ['pdf', 'docx', 'xlsx', 'md']) for (const p_estado of ['revision', 'publicada']) {
  const r = await pide(admin, '/rest/v1/rpc/conocimiento_pasar', { p_id: ids[clave], p_estado }); assert.equal(r.estado, 204, JSON.stringify(r.datos));
}
for (const [pregunta, sitio] of [['reflectometría de enlaces troncales', 'página 2'], ['limpieza de conectores', 'sección «Limpieza de conectores»'], ['potencia recibida', 'hoja «Umbrales», filas 4-4'], ['nivel de agua', 'sección «Arquetas»']]) {
  const r = await pide(tecnico, '/rest/v1/rpc/agente_consultar', { p_workspace: empresa, p_pregunta: pregunta });
  assert.equal(r.datos.fuentes[0]?.ubicacion, sitio, `${pregunta}: ${JSON.stringify(r.datos)}`);
}

// Un PDF que solo es una imagen lo lee la tarea del servidor. La hoja en blanco se atiende antes y se explica.
writeFileSync('/tmp/hoja.pdf', pdf(['Medida de la bandeja de corte']));
execFileSync('pdftoppm', ['-jpeg', '-gray', '-r', '200', '-singlefile', '/tmp/hoja.pdf', '/tmp/hoja']);
const jpg = readFileSync('/tmp/hoja.jpg'); let s = 2; while (jpg[s + 1] < 0xc0 || jpg[s + 1] > 0xc2) s += 2 + jpg.readUInt16BE(s + 2);
ids.imagen = await sube('Medidas escaneadas', 'pdf', escaneada(jpg, jpg.readUInt16BE(s + 7), jpg.readUInt16BE(s + 5), jpg[s + 9]));
assert.equal((await lee(admin, ids.imagen)).datos.resultado, 'sin_texto');
for (let i = 0; i < 2; i++) console.log(execFileSync('sudo', ['../../reconocer.sh']).toString().trim());
const ve = async (id, tabla, campos, clave) => (await fetch(`${API}/rest/v1/${tabla}?select=${campos}&${clave}=eq.${id}`, { headers: { apikey: CLAVE_PUBLICA, authorization: `Bearer ${admin}` } })).json();
assert.deepEqual(await ve(ids.escaneado, 'conocimientos', 'extraccion,extraccion_error', 'id'), [{ extraccion: 'sin_texto', extraccion_error: 'No se reconoce texto en las páginas.' }]);
const [hoja] = await ve(ids.imagen, 'conocimiento_fragmentos', 'ubicacion,texto', 'conocimiento_id');
assert.equal(hoja?.ubicacion, 'página 1 (texto reconocido)'); assert.match(hoja.texto, /bandeja de corte/i);
console.log('Biblioteca técnica: correcto');
