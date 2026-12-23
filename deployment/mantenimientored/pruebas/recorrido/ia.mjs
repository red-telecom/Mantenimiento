// Solo CI: configura la IA como lo hace el panel, con un proveedor simulado, y comprueba respuestas, permisos, consumo y tarifa.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { execFileSync } from 'node:child_process';

const API = 'http://127.0.0.1:8000', empresa = 'dddddddd-0000-4000-8000-000000000001', secreto = 'clave-de-ensayo-0001';
const { CORREO, CORREO_TECNICO, CLAVE, CLAVE_PUBLICA } = process.env;
const pide = async (sesion, ruta, cuerpo) => {
  const r = await fetch(API + ruta, { method: 'POST', headers: { apikey: CLAVE_PUBLICA, authorization: `Bearer ${sesion}`, 'content-type': 'application/json' }, body: JSON.stringify(cuerpo) });
  const t = await r.text(); return { estado: r.status, datos: t ? JSON.parse(t) : null };
};
const entra = async (email) => (await pide(CLAVE_PUBLICA, '/auth/v1/token?grant_type=password', { email, password: CLAVE })).datos.access_token;
const [admin, tecnico] = await Promise.all([entra(CORREO), entra(CORREO_TECNICO)]);
const bien = async (sesion, funcion, cuerpo = {}) => { const r = await pide(sesion, `/rest/v1/rpc/${funcion}`, cuerpo); assert.ok(r.estado < 300, `${funcion}: ${r.estado} ${JSON.stringify(r.datos)}`); return r.datos; };
const ia = (sesion, accion, datos) => pide(sesion, '/functions/v1/ia', { accion, empresa, ...datos });
const iaBien = async (...a) => { const r = await ia(...a); assert.equal(r.estado, 200, `${a[1]}: ${JSON.stringify(r.datos)}`); return r.datos; };
const pedidas = async () => (await (await fetch('http://127.0.0.1:9911/pedidas')).json()).pedidas;
const p_workspace = empresa;

console.log(execFileSync('sudo', ['../../operador-ia.sh', CORREO]).toString().trim());
await bien(admin, 'ia_fijar_tarifa', { p_workspace, p_multiplicador: 3, p_nota: 'Ensayo' });

const modelos = {};
for (const [gestion, nombre] of [['propia', 'Proveedor propio de ensayo'], ['operador', 'Proveedor del servicio de ensayo']]) {
  const id = await bien(admin, 'ia_guardar_conexion', { p_workspace, p_id: null, p: { tipo: 'compatible', gestion, nombre, url: 'http://172.17.0.1:9911/v1' } });
  assert.equal((await ia(tecnico, 'clave', { conexion: id, clave: secreto })).estado, 403, 'un técnico no pone claves');
  assert.equal((await iaBien(admin, 'clave', { conexion: id, clave: 'clave-equivocada' })).correcta, false);
  const r = await iaBien(admin, 'clave', { conexion: id, clave: secreto });
  assert.deepEqual([r.correcta, r.modelos], [true, 3], JSON.stringify(r));
  await bien(admin, 'ia_cambiar_conexion', { p_id: id, p_activa: true, p_autorizada: true });
  for (const m of await bien(admin, 'ia_buscar_modelos', { p_conexion: id, p_texto: '', p_gratuitos: false })) {
    const pago = m.modelo.endsWith('pago'), vectores = m.modelo.endsWith('vectores');
    await bien(admin, 'ia_cambiar_modelo', { p_id: m.id, p_habilitado: true, p_datos: { entrada: pago ? 1 : 0, salida: pago ? 2 : 0, contexto: 32000, capacidades: vectores ? ['vectores'] : ['texto', 'json', 'imagen'] } });
    modelos[`${gestion}:${m.modelo}`] = m.id;
  }
}
const privada = await pide(admin, '/rest/v1/rpc/ia_panel', { p_workspace });
assert.ok(!JSON.stringify(privada.datos).includes(secreto) && !JSON.stringify(privada.datos).includes('cifrada'), 'la clave no vuelve al navegador');
assert.ok((await pide(tecnico, '/rest/v1/rpc/ia_panel', { p_workspace })).estado >= 400, 'un técnico no ve el panel');

const funcion = (p_funcion, modelo, mas = {}) => bien(admin, 'ia_guardar_funcion', { p_workspace, p_funcion, p: { activa: true, gratuitos_primero: true, permite_pago: false, capacidades: [], max_entrada: 8000, max_salida: 500, max_segundos: 30, modelos: [modelos[modelo]], ...mas } });
await bien(admin, 'ia_guardar_presupuesto', { p_workspace, p_limite: 5, p_avisos: [50, 80, 100] });
for (const f of ['consulta', 'clasificacion', 'informes', 'documental', 'vision', 'asistente']) await funcion(f, 'propia:ensayo-gratuito');
await funcion('diagnostico', 'operador:ensayo-pago', { permite_pago: true });
await funcion('busqueda', 'propia:ensayo-vectores', { capacidades: ['vectores'], similitud: 0.5 });

// La tarea del servidor trae el cambio de moneda y calcula el índice de búsqueda por significado.
const tarea = execFileSync('sudo', ['../../ia.sh']).toString();
assert.match(tarea, /"cambio":"20/); assert.match(tarea, /"vectores":[1-9]/);

// Consulta con cita; la cita inventada se quita y repetir no vuelve a llamar.
const pregunta = 'reflectometría de enlaces troncales';
const q = await iaBien(tecnico, 'buscar', { pregunta });
assert.ok(q.fuentes.length, JSON.stringify(q));
const r1 = await iaBien(tecnico, 'responder', { consulta: q.id, funcion: 'consulta' });
assert.deepEqual(r1.citas, [1]); assert.ok(!r1.respuesta.includes('[99]'), r1.respuesta);
const antes = await pedidas();
assert.deepEqual(await iaBien(tecnico, 'responder', { consulta: q.id, funcion: 'consulta' }), r1);
assert.equal(await pedidas(), antes, 'repetir no gasta');
assert.equal((await ia(admin, 'responder', { consulta: q.id, funcion: 'consulta' })).estado, 404, 'nadie redacta la consulta de otro');

// Modelo de pago del servicio: sin coste comunicado queda pendiente; al anotarlo se factura con la tarifa.
const d = await iaBien(admin, 'buscar', { pregunta });
await iaBien(admin, 'responder', { consulta: d.id, funcion: 'diagnostico' });
const hoy = new Date().toISOString().slice(0, 10), periodo = { p_workspace, p_desde: '2020-01-01', p_hasta: '2099-12-31' };
let ops = await bien(admin, 'ia_detalle', { ...periodo, p_economia: true });
const pendiente = ops.find((o) => o.funcion === 'diagnostico');
assert.deepEqual([pendiente.coste_estado, pendiente.importe, pendiente.multiplicador], ['pendiente', null, 3], JSON.stringify(pendiente));
await bien(admin, 'ia_conciliar_a_mano', { p_id: pendiente.id, p_coste: 0.01, p_moneda: 'EUR' });
const informe = await bien(admin, 'ia_informe', { p_workspace, p_mes: hoy });
assert.deepEqual([Number(informe.total), informe.pendientes, informe.definitivo], [0.03, 0, false], JSON.stringify(informe));
assert.ok(!JSON.stringify(await bien(admin, 'ia_detalle', periodo)).includes('multiplicador'), 'la vista de administración no lleva la tarifa');

const c = await iaBien(admin, 'clasificar', { peticion: randomUUID(), texto: 'Corte de fibra en la troncal' });
assert.equal(c.prioridad, 'high'); assert.ok(c.tipo_id);
assert.match((await iaBien(admin, 'informe', { peticion: randomUUID(), incidencia: 'dddddddd-0000-4000-8000-000000000011' })).texto, /Resumen/);

// Asistente de uso: responde con artículos del manual que puede ver quien pregunta y no cita los que no se le enviaron.
const duda = (sesion, articulos, mas = {}) => ia(sesion, 'asistente', { peticion: randomUUID(), pregunta: '¿Cómo creo una incidencia?', articulos, pantalla: 'incidencias', ...mas });
const ayuda = await duda(admin, ['crear-incidencia', 'gestionar-incidencia']);
assert.deepEqual([ayuda.estado, ayuda.datos.articulos], [200, ['crear-incidencia']], JSON.stringify(ayuda));
const sinGasto = await pedidas();
assert.equal((await duda(tecnico, ['conectar-proveedor-ia'])).estado, 409, 'no explica lo que su perfil no puede hacer');
assert.equal((await duda(admin, ['no-existe'])).estado, 409, 'sin artículos no hay respuesta');
assert.equal((await duda(admin, ['crear-incidencia'], { pregunta: 'x'.repeat(301) })).estado, 400);
assert.equal(await pedidas(), sinGasto, 'y no gasta');

// Una dirección interna no sirve como proveedor.
const interna = await bien(admin, 'ia_guardar_conexion', { p_workspace, p_id: null, p: { tipo: 'compatible', gestion: 'propia', nombre: 'Interna', url: 'http://kong:8000' } });
assert.equal((await iaBien(admin, 'clave', { conexion: interna, clave: secreto })).correcta, false);
await bien(admin, 'ia_borrar_conexion', { p_id: interna });
console.log('Inteligencia artificial: correcto');
