// El manual de uso tiene que corresponder con la aplicación: rutas, permisos y controles que existen, módulos cubiertos y novedades fechadas.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import test from 'node:test';

const raiz = new URL('../../../', import.meta.url);
const lee = (f) => readFileSync(new URL(f, raiz), 'utf8').replace(/\r\n/g, '\n');
const manual = JSON.parse(process.env.MANUAL ? readFileSync(process.env.MANUAL, 'utf8') : lee('supabase/functions/_shared/manual.json'));
const dart = (d) => readdirSync(new URL(d, raiz), { withFileTypes: true }).flatMap((e) => e.isDirectory() ? dart(`${d}${e.name}/`) : e.name.endsWith('.dart') ? [lee(d + e.name)] : []);
const codigo = dart('lib/').join('\n');
const rutas = [...lee('lib/router.dart').matchAll(/path: '([^']+)'/g)].map((m) => m[1]).filter((r) => !r.includes(':'));
const ocultas = [...lee('lib/config/modulos.dart').matchAll(/^ {2}'(\/[^']+)'/gm)].map((m) => m[1]);
const permisos = [...lee('lib/utils/module_permissions.dart').match(/orderedModuleKeys = \[([^\]]+)/)[1].matchAll(/'(\w+)'/g)].map((m) => m[1]);
const PERFILES = ['administracion', 'coordinacion', 'ingenieria', 'tecnico'];
const articulos = manual.articulos, ids = new Set(articulos.map((a) => a.id));
const existe = (ruta) => rutas.includes(ruta.replace(/\?.*/, '')) && !ocultas.some((o) => ruta === o || ruta.startsWith(o + '/'));
const texto = (v, minimo = 1) => typeof v === 'string' && v.trim().length >= minimo && v === v.trim();

test('cada artículo está completo', () => {
  assert.equal(ids.size, articulos.length, 'hay identificadores repetidos');
  for (const a of articulos) {
    assert.match(a.id, /^[a-z0-9-]{3,60}$/, a.id);
    assert.ok(texto(a.titulo, 5) && texto(a.para, 20), `${a.id}: falta el título o la finalidad`);
    assert.ok(manual.modulos[a.modulo], `${a.id}: módulo desconocido`);
    assert.ok(a.perfiles.length && a.perfiles.every((p) => PERFILES.includes(p)), `${a.id}: perfiles`);
    assert.ok(a.pasos.length >= 2 && a.pasos.every((p) => texto(p.texto, 8)), `${a.id}: pasos`);
    assert.ok((a.relacionados ?? []).every((r) => ids.has(r) && r !== a.id), `${a.id}: relacionados`);
    for (const p of a.problemas ?? []) assert.ok(texto(p.si, 5) && texto(p.entonces, 5), `${a.id}: problemas`);
    for (const t of [...(a.avisos ?? []), ...(a.palabras ?? [])]) assert.ok(texto(t, 2), `${a.id}: texto vacío`);
    if (a.ejemplo !== undefined) assert.ok(texto(a.ejemplo, 5), `${a.id}: ejemplo`);
  }
});

test('las rutas y los permisos existen', () => {
  for (const [id, m] of Object.entries(manual.modulos)) {
    assert.ok(texto(m.nombre) && existe(m.ruta), `módulo ${id}: ruta ${m.ruta}`);
    if (m.permiso) assert.ok(permisos.includes(m.permiso), `módulo ${id}: permiso ${m.permiso}`);
  }
  for (const a of articulos) {
    assert.ok(existe(a.ruta), `${a.id}: ruta ${a.ruta}`);
    if (a.permiso) assert.ok((permisos.includes(a.permiso[0]) || a.permiso[0] === 'administracion' /* no es un módulo: solo quien administra */) && (['read', 'write'].includes(a.permiso[1]) || a.permiso.join() === 'work_orders,gestiona') && a.permiso.length === 2, `${a.id}: permiso`);
    for (const p of a.pasos) if (p.ruta) assert.ok(existe(p.ruta), `${a.id}: paso con ruta ${p.ruta}`);
  }
});

test('los controles que se señalan están en la aplicación', () => {
  const escapado = (c) => c.replace(/[\\']/g, '\\$&');
  const faltan = articulos.flatMap((a) => a.pasos.filter((p) => p.control && !codigo.includes(`'${escapado(p.control)}'`)).map((p) => `${a.id}: «${p.control}»`));
  assert.deepEqual(faltan, []);
});

test('todos los módulos del menú tienen al menos un artículo', () => {
  const menu = lee('lib/widgets/adaptive_navigation.dart');
  const visibles = [...menu.match(/const _navSections = \[([\s\S]*?)\n\];/)[1].matchAll(/\[([\d, ]+)\]/g)].flatMap((m) => m[1].split(',').map(Number));
  const destinos = Object.fromEntries([...menu.matchAll(/case (\d+):\n\s+context\.go\('([^']+)'\)/g)].map((m) => [m[1], m[2]]));
  const cubiertos = new Set(articulos.flatMap((a) => [a.ruta, ...a.pasos.map((p) => p.ruta)]).filter(Boolean).map((r) => r.replace(/\?.*/, '')));
  assert.deepEqual(visibles.map((i) => destinos[i]).filter((r) => r && r !== '/help' && !cubiertos.has(r)), []);
  for (const p of PERFILES) assert.ok(manual.inicio[p]?.length >= 3 && manual.inicio[p].every((id) => ids.has(id)), `inicio rápido de ${p}`);
  for (const p of PERFILES) assert.ok(manual.formacion[p]?.length >= 5 && new Set(manual.formacion[p]).size === manual.formacion[p].length
    && manual.formacion[p].every((id) => articulos.find((a) => a.id === id)?.perfiles.includes(p)), `formación de ${p}: artículos de ese perfil, sin repetir`);
});

test('las novedades llevan fecha, van de la más nueva a la más antigua y enlazan a artículos', () => {
  const f = manual.novedades.map((n) => n.fecha);
  assert.deepEqual(f, [...f].sort().reverse());
  for (const n of manual.novedades) {
    assert.match(n.fecha, /^20\d\d-\d\d-\d\d$/);
    assert.ok(texto(n.titulo, 5) && texto(n.texto, 15), n.titulo);
    if (n.articulo) assert.ok(ids.has(n.articulo), `${n.titulo}: artículo ${n.articulo}`);
  }
});

test('el manual es público: sin direcciones, claves ni datos personales', () => {
  const t = JSON.stringify(manual);
  assert.doesNotMatch(t, /https?:\/\/|\b\d{1,3}(\.\d{1,3}){3}\b|@(?!BotFather)\w+\.\w+|\b[679]\d{8}\b/);
});
