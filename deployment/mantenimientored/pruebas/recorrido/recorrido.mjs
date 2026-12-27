// Solo CI: recorre la aplicación con sesión iniciada, guarda una captura por pantalla y revisa fallos e idioma.
import { chromium } from 'playwright-core';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const APP = 'https://app.localhost', P = 'dddddddd-0000-4000-8000-0000000000';
const { CORREO, CORREO_TECNICO, CLAVE } = process.env;
const visibles = {
  inicio: '/', proyectos: '/projects', proyecto: `/projects/${P}03`, 'proyecto-tareas': `/projects/${P}03?tab=tasks`,
  'proyecto-inventario': `/projects/${P}03?tab=inventory`, 'proyecto-archivos': `/projects/${P}03?tab=files`, 'proyecto-notas': `/projects/${P}03?tab=notes`,
  'proyecto-nuevo': '/projects/new', tareas: '/tasks', 'tarea-editar': `/projects/${P}03/tasks/${P}04/edit`, calendario: '/calendar', incidencias: '/incidents', incidencia: `/incidents/${P}11`, ordenes: '/work-orders', cuadrillas: '/work-orders/crews', preventivo: '/preventive', 'orden-preventiva': `/work-orders/${P}16`, orden: `/work-orders/${P}07`, revision: '/work-orders/review', 'revision-orden': `/work-orders/review/${P}71`,
  campo: '/field', 'campo-orden': `/field/${P}16`, operaciones: '/operations', comunicaciones: '/communications', conversacion: `/communications?c=${P}52`, ingenieria: '/knowledge', partidas: '/items', red: '/network', planificacion: '/planning',
  clientes: '/customers', cliente: `/customers/${P}02`, 'cliente-nuevo': '/customers/new', contratas: '/vendors', contrata: `/vendors/${P}06`, 'contrata-nueva': '/vendors/new',
  equipo: '/team', inventario: '/inventory', almacenes: '/inventory?tab=warehouses', 'material-entregado': '/inventory?tab=delivered', equipos: '/equipment', 'equipo-nuevo': '/equipment/new', catalogo: '/catalog', 'catalogo-nuevo': '/catalog/item/new',
  plantillas: '/templates', formularios: '/field-forms', 'formulario-nuevo': '/field-forms/new', archivos: '/files',
  informes: '/reports', mensajes: '/messages', avisos: '/notifications', perfil: '/profile', ayuda: '/help', 'ayuda-articulo': '/help?a=crear-incidencia', 'ayuda-modulo': '/help?m=ordenes', 'ayuda-novedades': '/help?v=novedades', 'ayuda-version': '/help?v=version', 'ayuda-formacion': '/help?v=formacion', ajustes: '/workspaces/settings', 'puesta-en-marcha': '/settings/setup',
  invitar: '/settings/invite', auditoria: '/settings/audit', roles: '/settings/role-templates', permisos: '/settings/permission-matrix',
  automatizaciones: '/settings/automations', 'campos-propios': '/settings/custom-fields', zonas: '/settings/zones', sla: '/settings/sla', fichas: '/settings/sheets', ia: '/settings/ai', canales: '/settings/channels',
};
const ocultas = ['/financials', '/vehicles', '/time-tracking', '/opportunities', '/ai-assistant', `/projects/${P}03/budget`, `/projects/${P}03/plans`, '/settings/api-keys', '/documents/create', '/settings/document-numbering'];
const ingles = /\b(the|and|with|your|you|this|for|from|not|are|has|add|new|update|insert|create|edit|delete|save|cancel|search|loading|settings|team|tasks?|projects?|customers?|vendors?|files?|status|due|details|overview|unknown|failed|select|view|all|none|no \w+ yet)\b/i;

const navegador = await chromium.launch({ channel: 'chrome', args: ['--ignore-certificate-errors'] });
const fallos = [], enIngles = {};
mkdirSync('salida', { recursive: true });

async function sesion(tipo, viewport, correo) {
  const ctx = await navegador.newContext({ ignoreHTTPSErrors: true, viewport, locale: 'es-ES', timezoneId: 'Europe/Madrid' });
  const pagina = await ctx.newPage();
  let donde = 'acceso', sinRed = false;
  const anota = (t) => fallos.push(`${tipo} · ${donde} · ${t}`.slice(0, 400));
  pagina.on('pageerror', (e) => anota(`excepción: ${e.message}`));
  pagina.on('console', (m) => { if (sinRed && /net::ERR|Failed to load resource/.test(m.text())) return; if (m.type() === 'error' || /exception|overflowed/i.test(m.text())) anota(`consola: ${m.text()}`); });
  pagina.on('response', (r) => { if (r.status() >= 400) anota(`HTTP ${r.status()} ${r.request().method()} ${r.url().replace(/\?.*/, '')}`); });
  pagina.on('request', (r) => { const h = new URL(r.url()).hostname; if (h && !h.endsWith('localhost')) anota(`petición a terceros: ${h}`); });
  const semantica = async () => { await pagina.locator('flt-semantics-placeholder').dispatchEvent('click', {}, { timeout: 30000 }); };
  const texto = () => pagina.evaluate(() => [...document.querySelectorAll('flt-semantics, flt-semantics *')]
    .flatMap((e) => [e.getAttribute('aria-label'), e.value /* texto seleccionable */, ...[...e.childNodes].filter((n) => n.nodeType === 3).map((n) => n.data)]).filter(Boolean));
  const abre = async (ruta) => { // sin recargar: la sesión y la aplicación siguen vivas
    await pagina.evaluate((r) => { history.pushState(null, '', r); dispatchEvent(new PopStateEvent('popstate', { state: null })); }, ruta);
    await pagina.waitForLoadState('networkidle', { timeout: 8000 }).catch(() => {});
    await pagina.waitForTimeout(900);
  };

  const escribe = async (campo, valor) => { await pagina.getByLabel(campo).click(); await pagina.waitForTimeout(300); await pagina.keyboard.type(valor, { delay: 20 }); };
  try {
  await pagina.goto(APP); await semantica();
  await escribe(/Correo electrónico/i, correo);
  await escribe(/^Contraseña/i, CLAVE);
  await pagina.screenshot({ path: `salida/${tipo}-acceso.png` });
  await pagina.getByRole('button', { name: 'Entrar' }).click();
  await pagina.waitForURL((u) => !u.pathname.startsWith('/login'), { timeout: 30000, waitUntil: 'commit' });
  await pagina.waitForTimeout(3000);
  } catch (e) { await pagina.screenshot({ path: `salida/${tipo}-fallo.png` }); throw e; }
  const red = async (hay) => { sinRed ||= !hay; await ctx.setOffline(!hay); };
  const entraPor = async (ruta) => { await pagina.goto(APP + ruta); await semantica(); await pagina.waitForTimeout(3000); }; // recarga completa
  return { ctx, pagina, abre, entraPor, texto, escribe, red, en: (d) => { donde = d; } };
}

// Una nota escrita sin cobertura se guarda, se ve como pendiente y llega una sola vez al recuperar la red.
async function sinCobertura(s) {
  const nota = 'Medida sintética -18 dBm';
  const hay = async (t) => (await s.texto()).filter((x) => x.includes(t)).length;
  const comprueba = async (bien, que) => { await s.pagina.screenshot({ path: `salida/sin-cobertura-${que.replace(/\W+/g, '-')}.png` }); if (!bien) fallos.push(`sin cobertura · ${que}`); };
  s.en('sin cobertura'); await s.abre(visibles['campo-orden']);
  await s.red(false);
  await s.pagina.getByRole('button', { name: 'Nota o medida' }).click(); await s.pagina.waitForTimeout(800);
  await s.pagina.getByRole('textbox').last().click(); await s.pagina.waitForTimeout(300);
  await s.pagina.keyboard.type(nota, { delay: 20 });
  await s.pagina.getByRole('button', { name: 'Guardar' }).click(); await s.pagina.waitForTimeout(1500);
  await comprueba(await hay(nota) && await hay('Por enviar'), 'la nota queda pendiente');
  await s.pagina.getByRole('button', { name: /Comprobación sintética/ }).click(); await s.pagina.waitForTimeout(800);
  await s.pagina.getByRole('textbox').first().click(); await s.pagina.waitForTimeout(300);
  await s.pagina.keyboard.type('-18,5', { delay: 20 });
  await s.pagina.screenshot({ path: 'salida/tecnico-ficha.png' });
  await s.pagina.getByRole('button', { name: 'Guardar' }).click(); await s.pagina.waitForTimeout(1500);
  await comprueba(await hay('Sin entregar · Por enviar'), 'la ficha queda pendiente');
  await s.abre('/field');
  await comprueba(await hay('Guardados en el teléfono: 2'), 'la lista avisa');
  await s.red(true);
  for (let i = 0; i < 15 && !await hay('Todo enviado'); i++) await s.pagina.waitForTimeout(1000); // se envía sin tocar nada
  await comprueba(await hay('Todo enviado'), 'se envía al volver la red');
  await s.abre(visibles['campo-orden'].replace('/field', '/work-orders'));
  await comprueba(await hay(nota), 'la nota llega a coordinación');
  await s.pagina.getByRole('button', { name: /Comprobación sintética/ }).click(); await s.pagina.waitForTimeout(800);
  await comprueba(await hay('-18,5 dBm'), 'la ficha llega a coordinación');
}

// Pregunta en Ingeniería y pide a la IA simulada que redacte la respuesta con las fuentes.
async function redactaIa(s, tipo) {
  s.en('respuesta de IA'); await s.abre('/knowledge');
  try {
    await s.pagina.getByRole('textbox').first().click(); await s.pagina.waitForTimeout(300);
    await s.pagina.keyboard.type('reflectometría de enlaces troncales', { delay: 20 });
    await s.pagina.getByRole('button', { name: 'Buscar en las fuentes' }).click();
    await s.pagina.getByRole('button', { name: 'Redactar respuesta' }).click({ timeout: 15000 });
    await s.pagina.waitForTimeout(3000);
  } catch (e) { fallos.push(`${tipo} · no se puede pedir la respuesta de IA: ${e.message.split('\n')[0]}`); }
  await s.pagina.screenshot({ path: `salida/${tipo}-ia-respuesta.png` });
  if (!(await s.texto()).some((t) => t.includes('los dos sentidos'))) fallos.push(`${tipo} · la respuesta de IA no se muestra`);
}

// Responde por el canal y deja una nota: se ven las dos y la nota no lleva canal.
async function conversa(s, tipo) {
  s.en('responder'); await s.abre(visibles.conversacion);
  const escribe = async (t, boton) => {
    await s.pagina.getByRole('textbox', { name: /^(Mensaje por|Nota para)/ }).click({ timeout: 8000 }); await s.pagina.waitForTimeout(300);
    await s.pagina.keyboard.type(t, { delay: 20 });
    await s.pagina.getByRole('button', { name: boton }).click(); await s.pagina.waitForTimeout(2000);
  };
  const cuenta = async () => { const t = await s.texto(); return [/ · En cola/, /Nota interna · /].map((r) => t.filter((x) => r.test(x)).length); };
  const antes = await cuenta();
  const respuesta = `Respuesta sintética desde ${tipo}`, nota = `Nota sintética desde ${tipo}`;
  try {
    await escribe(respuesta, 'Enviar por Telegram');
    const chip = ['button', 'radio', 'checkbox', 'option'].reduce((l, papel) => l.or(s.pagina.getByRole(papel, { name: 'Nota interna', exact: true })), s.pagina.getByText('Nota interna', { exact: true })).last();
    await chip.click({ timeout: 8000 }).catch(async (e) => { throw new Error(`${await chip.evaluate((x) => x.outerHTML.slice(0, 300)).catch(() => 'sin chip')} · ${e.message.split('\n').slice(0, 12).join(' ')}`); }); await s.pagina.waitForTimeout(500);
    await escribe(nota, 'Guardar nota');
  } catch (e) { fallos.push(`comunicaciones · ${tipo} · no se puede responder: ${e.message.split('\n')[0]}`); }
  await s.pagina.screenshot({ path: `salida/${tipo}-conversacion-respondida.png` });
  // El texto de los mensajes es seleccionable y no está en el árbol accesible: se cuentan sus pies.
  const despues = await cuenta();
  for (const [i, que] of ['la respuesta en cola', 'la nota interna'].entries()) if (despues[i] <= antes[i]) fallos.push(`comunicaciones · ${tipo} · no aparece ${que}`);
}

// Panel de ayuda de una pantalla: buscar, preguntar al asistente y abrir el artículo que cita.
async function pideAyuda(s, tipo) {
  s.en('ayuda flotante'); await s.abre('/incidents');
  try {
    await s.pagina.getByRole('button', { name: 'Ayuda de esta pantalla' }).click({ timeout: 8000 }); await s.pagina.waitForTimeout(2000);
    await s.pagina.screenshot({ path: `salida/${tipo}-ayuda-panel.png` });
    if ((await s.texto()).some((t) => t.includes('Crear una incidencia')) === (tipo === 'tecnico')) fallos.push(`ayuda · ${tipo} · el panel de ayuda no propone los artículos de la pantalla`);
    // El panel lleva el foco a su buscador; donde el teclado estorba (móvil), se pulsa.
    await s.pagina.getByRole('textbox', { name: /Qué quieres hacer/ }).click({ timeout: 3000 }).catch(() => {}); await s.pagina.waitForTimeout(300);
    await s.pagina.keyboard.type(tipo === 'tecnico' ? 'atender mi orden' : 'crear una incidencia', { delay: 20 }); await s.pagina.waitForTimeout(500);
    await s.pagina.getByRole('button', { name: 'Preguntar al asistente' }).click({ timeout: 8000 }); await s.pagina.waitForTimeout(3000);
    await s.pagina.screenshot({ path: `salida/${tipo}-ayuda-respuesta.png` });
    if (!(await s.texto()).some((t) => t.includes('Redactado por una inteligencia artificial'))) fallos.push(`ayuda · ${tipo} · el asistente no responde`);
    // El asistente sintético cita «Crear una incidencia», que no es función del técnico: no se le ofrece.
    if (tipo === 'tecnico') {
      if (await s.pagina.getByRole('button', { name: 'Guíame' }).count()) fallos.push('ayuda · tecnico · el asistente ofrece un artículo de otro perfil');
      await s.pagina.getByRole('button', { name: 'Cerrar la ayuda' }).click({ timeout: 8000 });
    } else {
    await s.pagina.getByRole('button', { name: 'Guíame' }).first().click({ timeout: 8000 }); await s.pagina.waitForTimeout(2500);
    await s.pagina.screenshot({ path: `salida/${tipo}-ayuda-guia.png` });
    if (!(await s.texto()).some((t) => t.includes('Llévame al control'))) fallos.push(`ayuda · ${tipo} · la guía no señala el control`);
    await s.pagina.getByRole('button', { name: 'Salir de la guía' }).click({ timeout: 8000 });
    }
  } catch (e) { fallos.push(`ayuda · ${tipo} · ayuda flotante: ${e.message.split('\n')[0]}`); await s.pagina.screenshot({ path: `salida/${tipo}-ayuda-fallo.png` }); }
  if (tipo === 'tecnico') {
    await s.abre('/help?a=conectar-proveedor-ia'); await s.pagina.waitForTimeout(1000);
    if (!(await s.texto()).some((t) => t.includes('tu perfil no usa esa función'))) fallos.push('ayuda · tecnico · la ayuda enseña un artículo de otro perfil');
  }
}

// «Guíame» de cada artículo: los controles que señala tienen que estar en la pantalla. Pulsa los que abren algo, nunca los que guardan.
// Un paso que depende de los datos (abrir una ficha concreta) no se puede dar aquí: ahí termina la comprobación de ese artículo.
const manual = JSON.parse(readFileSync('../../../../supabase/functions/_shared/manual.json', 'utf8'));
async function guias(parte, partes) {
  const s = await sesion(`guias ${parte}`, { width: 1440, height: 900 }, CORREO);
  const boton = (name) => s.pagina.getByRole('button', { name, exact: true });
  // Un solo envío por pulsación. Con el equipo cargado, `click()` vence después de haber entregado el clic; repetirlo
  // hacía avanzar la guía dos pasos y «no se veía» el control del paso que se creía estar.
  const pulsa = (l) => l.dispatchEvent('click', {}, { timeout: 30000 });
  // Se espera a ver el resultado, no un tiempo fijo.
  const hasta = async (hay) => { for (const fin = Date.now() + 20000; Date.now() < fin; await s.pagina.waitForTimeout(300)) if (await hay()) return true; return false; };
  const guarda = /^(Crear|Añadir contacto|Crear contrata|Crear cliente|Guardar.*|Registrar|Enviar.*|Publicar|Cargar|Entregar|Dar entrada|Descargar|Exportar CSV|Ejecutar|Actualizar|Activa|Autorizada.*)$/;
  let vistos = 0; const sinVer = [];
  for (const a of manual.articulos.filter((_, i) => i % partes === parte)) {
    s.en(`guía ${a.id}`);
    try {
      await s.abre(`/help?a=${a.id}`);
      // Si la guía anterior ha dejado una ventana abierta, se empieza de cero.
      await boton('Guíame').first().click({ timeout: 4000 }).catch(async () => { await s.entraPor(`/help?a=${a.id}`); await boton('Guíame').first().click({ timeout: 8000 }); });
      const enPaso = (n) => hasta(async () => (await s.texto()).some((t) => t.endsWith(`· ${n} de ${a.pasos.length}`)));
      if (!await enPaso(1)) fallos.push(`guía ${a.id} · no se abre`);
      for (const [i, p] of a.pasos.entries()) {
        const antes = a.pasos[i - 1];
        // Lo que sigue a guardar, a elegir un fichero o a un paso sin control depende de datos que aquí no se crean.
        if (i && (!p.control || !antes.control && antes.ruta !== '/profile' || guarda.test(antes.control) || /fichero|guarda\b/.test(antes.texto))) {
          sinVer.push(...a.pasos.slice(i).filter((x) => x.control).map((x) => `${a.id}: ${x.control}`)); break;
        }
        const ir = s.pagina.getByRole('button', { name: /^Ir a / }).last();
        if (await ir.count()) { await pulsa(ir); await s.pagina.waitForTimeout(1800); }
        if (p.control) {
          if (!await hasta(async () => await boton('Llévame al control').count() > 0)) {
            fallos.push(`guía ${a.id} · paso ${i + 1}: no se ve «${p.control}»`);
            await s.pagina.screenshot({ path: `salida/guia-${a.id}-${i + 1}.png` });
            break;
          }
          vistos++;
          if (i === 0) await s.pagina.screenshot({ path: `salida/guia-${a.id}.png` });
          if (i < a.pasos.length - 1 && !guarda.test(p.control)) {
            const nombre = p.control.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
            // Primero el nombre exacto (o con su recuento); después, el de una tarjeta que además lleva subtítulo.
            for (const [papel, resto] of [['tab', '( \\(\\d+\\))?'], ['button', '( \\(\\d+\\))?'], ['menuitem', ''], ['button', '\\s[^]*']]) {
              const c = s.pagina.getByRole(papel, { name: new RegExp(`^${nombre}${resto}$`) }).last();
              if (await c.count()) { await pulsa(c); await s.pagina.waitForTimeout(900); break; }
            }
          }
        }
        if (i < a.pasos.length - 1) {
          await pulsa(boton('Paso siguiente'));
          if (!await enPaso(i + 2)) { fallos.push(`guía ${a.id} · paso ${i + 1}: la guía no avanza`); break; }
        }
      }
    } catch (e) { fallos.push(`guía ${a.id} · ${e.message.split('\n')[0]}`); await s.pagina.screenshot({ path: `salida/guia-${a.id}-fallo.png` }).catch(() => {}); }
    const salir = boton('Salir de la guía');
    if (await salir.count()) await pulsa(salir).catch(() => {});
    for (const _ of [1, 2, 3]) { await s.pagina.keyboard.press('Escape'); await s.pagina.waitForTimeout(200); }
  }
  console.log(`Guías ${parte}: ${vistos} controles señalados. Sin comprobar porque dependen de datos: ${sinVer.join(' · ') || 'ninguno'}`);
  await s.ctx.close();
}

async function recorre(tipo, viewport, correo) {
  const s = await sesion(tipo, viewport, correo);
  for (const [nombre, ruta] of Object.entries(visibles)) {
    s.en(nombre); await s.abre(ruta);
    await s.pagina.screenshot({ path: `salida/${tipo}-${nombre}.png` });
    for (const t of await s.texto()) if (ingles.test(t)) (enIngles[t.slice(0, 160)] ??= new Set()).add(nombre);
    if (nombre === 'orden' && !(await s.texto()).some((t) => t.includes('OT-1'))) fallos.push(`${tipo} · al pasar de una orden a otra sigue la anterior`);
    const ver = s.pagina.getByRole('button', { name: 'Ver', exact: true });
    const pestanas = { ingenieria: ['Biblioteca', 'Historial', 'Mis consultas', 'Instrucciones'], partidas: ['Equivalencias'], ia: ['Funciones y límites', 'Consumo', 'Informe mensual', 'Servicio'] }[nombre];
    if (pestanas) {
      for (const p of pestanas) {
        const pestana = s.pagina.getByRole('tab', { name: p });
        if (!await pestana.count()) continue;
        await pestana.click(); await s.pagina.waitForTimeout(1500);
        await s.pagina.screenshot({ path: `salida/${tipo}-${nombre}-${p.toLowerCase()}.png` });
        for (const t of await s.texto()) if (ingles.test(t)) (enIngles[t.slice(0, 160)] ??= new Set()).add(nombre);
      }
    }
    if (nombre === 'sla' && await ver.count()) {
      await ver.click(); await s.pagina.waitForTimeout(1000);
      await s.pagina.screenshot({ path: `salida/${tipo}-sla-avisos.png` });
      await s.pagina.keyboard.press('Escape');
    }
  }
  if (tipo !== 'tecnico') await conversa(s, tipo);
  if (tipo !== 'movil') await redactaIa(s, tipo);
  await pideAyuda(s, tipo);
  s.en('entrada directa'); await s.entraPor('/settings/ai');
  await s.pagina.screenshot({ path: `salida/${tipo}-entrada-directa.png` });
  const directa = await s.texto();
  if (!directa.some((t) => t.includes('Conexiones')) || directa.some((t) => t.includes('ningún espacio de trabajo'))) fallos.push(`${tipo} · una pantalla abierta por su enlace no carga la empresa`);
  for (const ruta of ocultas) {
    s.en(ruta); await s.abre(ruta);
    const final = new URL(s.pagina.url()).pathname;
    if (final !== '/') fallos.push(`${tipo} · módulo oculto accesible: ${ruta} → ${final}`);
  }
  if (tipo === 'tecnico') {
    try { await sinCobertura(s); } catch (e) { await s.pagina.screenshot({ path: 'salida/sin-cobertura-fallo.png' }); throw e; }
  }
  await s.ctx.close();
}

// Abre las ventanas, menús y formularios de cada pantalla sin guardar nada, y revisa fallos e idioma.
async function ventanas() {
  const s = await sesion('ventanas', { width: 1440, height: 900 }, CORREO);
  const abren = /^(Nuev|Añadir|Crear|Entrada$|Traslado$|Recuento$|Entregar material|Editar|Filtr|Devolver|Aplazar|Importar|Exportar|Invitar|Más|Opciones|Personalizar|Rellenar)/;
  const nombres = () => s.pagina.locator('flt-semantics[role="button"]').evaluateAll((l) => l.map((e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim()));
  const vistas = new Set(); let n = 0;
  for (const [pantalla, ruta] of Object.entries(visibles)) {
    s.en(pantalla); await s.abre(ruta);
    for (const nombre of new Set((await nombres()).filter((x) => abren.test(x)))) {
      const boton = `${pantalla} · ${nombre.split('\n')[0].slice(0, 40)}`;
      if (nombre === 'Nueva' ? vistas.has(nombre) : vistas.has(boton)) continue; // el botón de la cabecera, una sola vez
      vistas.add(nombre === 'Nueva' ? nombre : boton); s.en(boton);
      const antes = new Set(await s.texto());
      try { await s.pagina.getByRole('button', { name: nombre, exact: true }).first().click({ timeout: 4000 }); } catch { continue; }
      await s.pagina.waitForTimeout(700);
      const nuevos = (await s.texto()).filter((t) => !antes.has(t));
      for (const t of nuevos) if (ingles.test(t)) (enIngles[t.slice(0, 160)] ??= new Set()).add(boton);
      if (nuevos.length) await s.pagina.screenshot({ path: `salida/ventana-${String(++n).padStart(3, '0')}-${boton.normalize('NFD').replace(/[^\w]+/g, '-')}.png` });
      await s.pagina.keyboard.press('Escape'); await s.pagina.waitForTimeout(300);
      const ahora = await s.texto(); // recarga solo si la ventana sigue abierta o se ha cambiado de pantalla
      if (ahora.length !== antes.size && ahora.some((t) => !antes.has(t)) || [...antes].some((t) => !ahora.includes(t))) { await s.abre('/help'); await s.abre(ruta); }
    }
  }
  console.log(`Ventanas revisadas: ${n}`);
  await s.ctx.close();
}

// Revisión de acceso sin credenciales ni envío: los controles deben conservar
// nombre, tamaño de objetivo y estado al cambiar de ancho.
async function compruebaAcceso() {
  const medidas = [];
  for (const width of [320, 390, 768, 1440]) {
    const ctx = await navegador.newContext({
      ignoreHTTPSErrors: true, viewport: { width, height: 900 }, locale: 'es-ES',
    });
    const pagina = await ctx.newPage();
    try {
      await pagina.goto(APP);
      await pagina.locator('flt-semantics-placeholder').dispatchEvent('click', {}, { timeout: 30000 });
      const mide = async (nombre) => {
        const control = pagina.getByRole('button', { name: nombre, exact: true });
        await control.waitFor({ state: 'visible', timeout: 15000 });
        const caja = await control.boundingBox();
        if (!caja || caja.width < 44 || caja.height < 44) {
          throw new Error(`acceso ${width}: objetivo insuficiente de ${nombre} — ${JSON.stringify(caja)}`);
        }
        medidas.push({ width, nombre, ancho: caja.width, alto: caja.height });
        return control;
      };
      const mostrar = await mide('Mostrar contraseña');
      await mide('¿Has olvidado la contraseña?');
      await mide('Entrar');
      await mostrar.click();
      const ocultar = await mide('Ocultar contraseña');
      await ocultar.click();
      await mide('Mostrar contraseña');
      await pagina.screenshot({ path: `salida/acceso-ux-${width}.png` });
      const overflow = await pagina.evaluate(() =>
        document.documentElement.scrollWidth - document.documentElement.clientWidth);
      if (overflow > 0) throw new Error(`acceso ${width}: desbordamiento de ${overflow}px`);
    } finally {
      await ctx.close();
    }
  }
  writeFileSync('salida/acceso-ux.json', JSON.stringify(medidas, null, 2));
}

// La recuperación es una pantalla de contenido claro, incluso si se conservaron
// barras oscuras. No se envía correo ni se usa una cuenta para medirla.
async function compruebaRecuperacion() {
  const medidas = [], errores = [];
  for (const width of [320, 390, 768, 1440]) {
    for (const oscuro of [false, true]) {
      const tipo = oscuro ? 'oscuro' : 'claro';
      const ctx = await navegador.newContext({
        ignoreHTTPSErrors: true, viewport: { width, height: 900 }, locale: 'es-ES',
        deviceScaleFactor: 1,
      });
      const pagina = await ctx.newPage();
      try {
        await ctx.addInitScript((valor) => {
          localStorage.setItem('flutter.dark_chrome_enabled', JSON.stringify(valor));
        }, oscuro);
        await pagina.goto(APP + '/password-reset');
        await pagina.locator('flt-semantics-placeholder').dispatchEvent('click', {}, { timeout: 30000 });
        const cabecera = pagina.getByText('Restablecer contraseña', { exact: true });
        await cabecera.waitFor({ state: 'visible', timeout: 15000 });
        await pagina.waitForTimeout(1000);
        const controles = [
          ['titulo', cabecera, true],
          ['descripcion', pagina.getByText('Escribe tu correo electrónico y te enviaremos un enlace para restablecer la contraseña.', { exact: true }), true],
          ['correo', pagina.getByRole('textbox', { name: 'Correo electrónico' }), false],
          ['enviar', pagina.getByRole('button', { name: 'Enviar enlace' }), false],
          ['volver', pagina.getByRole('button', { name: 'Volver al acceso' }), true],
        ];
        const captura = await pagina.screenshot({ path: `salida/recuperacion-${width}-${tipo}.png` });
        for (const [nombre, control, texto] of controles) {
          const caja = await control.boundingBox();
          if (!caja) throw new Error(`falta ${nombre}`);
          const medida = { width, tipo, nombre, ancho: caja.width, alto: caja.height };
          if (texto) {
            // CanvasKit no expone los colores del texto en CSS: medir los píxeles
            // reales de ambos colores dominantes dentro de su caja semántica.
            const contraste = await pagina.evaluate(async ({ png, caja }) => {
              const bytes = Uint8Array.from(atob(png), c => c.charCodeAt(0));
              const imagen = await createImageBitmap(new Blob([bytes], { type: 'image/png' }));
              const lienzo = document.createElement('canvas');
              lienzo.width = imagen.width; lienzo.height = imagen.height;
              const dibujo = lienzo.getContext('2d', { willReadFrequently: true });
              dibujo.drawImage(imagen, 0, 0);
              const x = Math.max(0, Math.ceil(caja.x)), y = Math.max(0, Math.ceil(caja.y));
              const w = Math.min(imagen.width, Math.floor(caja.x + caja.width)) - x;
              const h = Math.min(imagen.height, Math.floor(caja.y + caja.height)) - y;
              if (w <= 0 || h <= 0) return 0;
              const pixeles = dibujo.getImageData(x, y, w, h).data;
              const colores = new Map();
              for (let i = 0; i < pixeles.length; i += 4) {
                const c = pixeles[i] * 65536 + pixeles[i + 1] * 256 + pixeles[i + 2];
                colores.set(c, (colores.get(c) || 0) + 1);
              }
              imagen.close();
              const principales = [...colores.entries()].sort((a, b) => b[1] - a[1]).slice(0, 2);
              if (principales.length !== 2 || principales[1][1] < 8) return 0;
              const lineal = v => (v /= 255) <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
              const luminancia = c => 0.2126 * lineal(c >> 16) + 0.7152 * lineal((c >> 8) & 255) + 0.0722 * lineal(c & 255);
              const [a, b] = principales.map(([c]) => luminancia(c));
              return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
            }, { png: captura.toString('base64'), caja });
            medida.contraste = contraste;
            if (contraste < 4.5) errores.push(`${width} ${tipo} ${nombre}: contraste ${contraste.toFixed(2)}`);
          }
          if (['correo', 'enviar', 'volver'].includes(nombre) && (caja.width < 44 || caja.height < 44)) {
            errores.push(`${width} ${tipo} ${nombre}: objetivo inferior a 44`);
          }
          medidas.push(medida);
        }
        const overflow = await pagina.evaluate(() =>
          document.documentElement.scrollWidth - document.documentElement.clientWidth);
        if (overflow > 0) errores.push(`${width} ${tipo}: desbordamiento de ${overflow}px`);
      } catch (e) {
        errores.push(`${width} ${tipo}: ${e.message.split('\n')[0]}`);
      } finally {
        await ctx.close();
      }
    }
  }
  writeFileSync('salida/recuperacion-ux.json', JSON.stringify({ medidas, errores }, null, 2));
  if (errores.length) throw new Error(`recuperación: ${errores.join('; ')}`);
}

// Anchos que el recorrido principal no cubre: solo capturas, para revisarlas (320 y 768 px).
async function anchos(tipo, viewport, correo) {
  const s = await sesion(tipo, viewport, correo);
  for (const [nombre, ruta] of Object.entries(visibles)) {
    s.en(nombre); await s.abre(ruta);
    await s.pagina.screenshot({ path: `salida/${tipo}-${nombre}.png` });
  }
  await s.ctx.close();
}

// En el móvil, «Orden» tiene que quedar por encima de la barra inferior; lo buscado, seguir ahí al volver.
async function consolidacion() {
  const s = await sesion('ux', { width: 390, height: 844 }, CORREO);
  try {
    s.en('botón flotante'); await s.abre(visibles.ordenes);
    const caja = await s.pagina.getByRole('button', { name: 'Orden', exact: true }).boundingBox({ timeout: 8000 });
    await s.pagina.screenshot({ path: 'salida/ux-boton-orden.png' });
    if (!caja || caja.y + caja.height > 844 - 70) fallos.push(`ux · el botón «Orden» queda tapado por la barra: ${JSON.stringify(caja)}`);
    s.en('búsqueda'); await s.abre(visibles.incidencias);
    await s.escribe('Buscar', 'sin coincidencias'); await s.pagina.waitForTimeout(500);
    await s.abre(visibles.incidencia); await s.abre(visibles.incidencias);
    await s.pagina.screenshot({ path: 'salida/ux-busqueda-conservada.png' });
    if ((await s.texto()).some((t) => t.includes('Corte de fibra en el anillo'))) fallos.push('ux · la búsqueda de incidencias se pierde al volver');
    s.en('filtro de revisión'); await s.abre(visibles.revision);
    await s.pagina.getByRole('checkbox', { name: 'Aprobada' }).or(s.pagina.getByRole('button', { name: 'Aprobada' })).first().click({ timeout: 8000 }); await s.pagina.waitForTimeout(1500);
    await s.abre(visibles.ordenes); await s.abre(visibles.revision);
    if (!(await s.texto()).some((t) => t.includes('No hay órdenes en este estado'))) fallos.push('ux · el filtro de la revisión se pierde al volver');
  } catch (e) { fallos.push(`ux · ${e.message.split('\n')[0]}`); await s.pagina.screenshot({ path: 'salida/ux-fallo.png' }); }
  await s.ctx.close();
}

const pases = [['escritorio', { width: 1440, height: 900 }, CORREO], ['movil', { width: 390, height: 844 }, CORREO], ['tecnico', { width: 390, height: 844 }, CORREO_TECNICO]];
const res = await Promise.allSettled([...pases.map((p) => recorre(...p)), ventanas(), ...[0, 1, 2].map((n) => guias(n, 3)), compruebaAcceso(), compruebaRecuperacion()]);
res.forEach((r, i) => { if (r.status === 'rejected') fallos.push(`${pases[i]?.[0] ?? 'ventanas o guías'} · recorrido interrumpido: ${r.reason}`); });
const extra = await Promise.allSettled([consolidacion(), anchos('ancho320', { width: 320, height: 720 }, CORREO), anchos('ancho768', { width: 768, height: 1024 }, CORREO), anchos('tecnico320', { width: 320, height: 720 }, CORREO_TECNICO)]);
extra.forEach((r) => { if (r.status === 'rejected') fallos.push(`ux · recorrido interrumpido: ${r.reason}`); });
await navegador.close();
const cuenta = {}; for (const f of fallos) cuenta[f] = (cuenta[f] ?? 0) + 1;
const informe = ['# Fallos', ...Object.entries(cuenta).map(([f, n]) => `- ${f}${n > 1 ? ` (×${n})` : ''}`), '', '# Textos en inglés',
  ...Object.entries(enIngles).map(([t, d]) => `- ${JSON.stringify(t)} — ${[...d].join(', ')}`)].join('\n');
writeFileSync('salida/informe.md', informe); console.log(informe);
if (res.some((r) => r.status === 'rejected') || fallos.some((f) => f.includes('petición a terceros') || /^(guía|ayuda|comunicaciones|ux) /.test(f))) process.exit(1);
