// Solo CI: el circuito completo con datos sintéticos y sesiones reales (aviso, incidencia, órdenes, campo sin cobertura, parte, material,
// revisión y cierre), con errores, choques entre dos sesiones, rectificaciones, caída de la base y reinicio de los servicios.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";

if (process.env.CI !== "true") throw new Error("Solo para CI");
const sb = "/opt/mantenimientored/supabase", api = "http://127.0.0.1:8000";
const val = (k) => readFileSync(sb + "/.env", "utf8").match(new RegExp(`^${k}=(.*)$`, "m"))[1];
const docker = (...a) => execFileSync("docker", ["compose", ...a], { cwd: sb, encoding: "utf8", stdio: ["pipe", "pipe", "inherit"] });
const psql = ["compose", "exec", "-T", "db", "psql", "-X", "-Atq", "-v", "ON_ERROR_STOP=1", "-U", "supabase_admin", "-d", "postgres"];
const sql = (q) => execFileSync("docker", psql, { cwd: sb, input: q, encoding: "utf8" }).trim();
const hasta = async (que, f, segundos = 30) => {
  const fin = Date.now() + segundos * 1000;
  while (Date.now() < fin) { try { if (await f()) return; } catch { /* aún no */ } await new Promise((s) => setTimeout(s, 200)); }
  throw new Error("No llega: " + que);
};

const anon = val("ANON_KEY"), servicio = val("SERVICE_ROLE_KEY"), clave = randomBytes(16).toString("hex");
const pide = async (sesion, ruta, { metodo = "POST", cuerpo, cabeceras = {} } = {}) => {
  const r = await fetch(api + ruta, {
    method: metodo, signal: AbortSignal.timeout(30000),
    headers: { apikey: sesion === servicio ? servicio : anon, authorization: `Bearer ${sesion}`, "content-type": "application/json", ...cabeceras },
    body: cuerpo === undefined ? undefined : Buffer.isBuffer(cuerpo) ? cuerpo : JSON.stringify(cuerpo),
  });
  const t = await r.text();
  let datos = t; try { datos = t ? JSON.parse(t) : null; } catch { /* respuesta de la pasarela */ }
  return { estado: r.status, datos };
};
const rpc = (s, f, cuerpo) => pide(s, `/rest/v1/rpc/${f}`, { cuerpo });
const bien = (r, que) => { assert.ok(r.estado < 300, `${que}: ${r.estado} ${JSON.stringify(r.datos)}`); return r.datos; };
const mal = (r, estado, texto, que) => { assert.equal(r.estado, estado, `${que}: ${JSON.stringify(r.datos)}`); if (texto) assert.match(r.datos?.message ?? "", texto, que); };
const lee = async (s, ruta) => bien(await pide(s, `/rest/v1/${ruta}`, { metodo: "GET" }), ruta);
const alta = async (s, tabla, fila) => pide(s, `/rest/v1/${tabla}`, { cuerpo: fila, cabeceras: { Prefer: "return=representation" } });

// Personas: administración, dos de oficina y dos técnicos de la misma cuadrilla, cada una con su sesión.
const E = "abababab-0000-4000-8000-000000000001", PROY = "abababab-0000-4000-8000-000000000002", CUAD = "abababab-0000-4000-8000-000000000003", ART = "abababab-0000-4000-8000-000000000004";
const persona = async (nombre) => {
  const email = `integral-${nombre}@example.com`;
  const id = bien(await pide(servicio, "/auth/v1/admin/users", { cuerpo: { email, password: clave, email_confirm: true } }), "cuenta").id;
  const sesion = async () => bien(await pide(anon, "/auth/v1/token?grant_type=password", { cuerpo: { email, password: clave } }), "entrar").access_token;
  return { id, sesion };
};
const nombres = ["admin", "coordina", "oficina", "tecnico1", "tecnico2"];
const P = Object.fromEntries(await Promise.all(nombres.map(async (n) => [n, await persona(n)])));
sql(`insert into users(id, email) values ${nombres.map((n) => `('${P[n].id}', 'integral-${n}@example.com')`)} on conflict do nothing;
insert into workspaces(id, name, owner_id) values ('${E}', 'Circuito sintético', '${P.admin.id}');
insert into workspace_members(workspace_id, user_id, role, role_template_id) select '${E}', v.u::uuid, v.r::workspace_member_role, t.id from (values
  ('${P.admin.id}', 'admin', 'Administrador'), ('${P.coordina.id}', 'project_manager', 'Coordinación'), ('${P.oficina.id}', 'project_manager', 'Oficina'),
  ('${P.tecnico1.id}', 'field_technician', 'Técnico'), ('${P.tecnico2.id}', 'field_technician', 'Técnico')) v(u, r, p)
  join workspace_role_templates t on t.workspace_id = '${E}' and t.name = v.p
  on conflict (workspace_id, user_id) do update set role = excluded.role, role_template_id = excluded.role_template_id;
insert into projects(id, workspace_id, name) values ('${PROY}', '${E}', 'Anillo sintético');
insert into cuadrillas(id, workspace_id, nombre) values ('${CUAD}', '${E}', 'Cuadrilla sintética');
insert into cuadrilla_miembros(workspace_id, cuadrilla_id, user_id) values ('${E}', '${CUAD}', '${P.tecnico1.id}'), ('${E}', '${CUAD}', '${P.tecnico2.id}');
insert into fichas_tecnicas(workspace_id, nombre, uso, campos) values ('${E}', 'Parte sintético', 'parte',
  '[{"clave":"h","texto":"Trabajo hecho","clase":"texto","obligatorio":true},{"clave":"foto","texto":"Etiqueta","clase":"foto","obligatorio":false}]');
insert into inventory_items(id, workspace_id, name) values ('${ART}', '${E}', 'Cable sintético');
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity) values ('${E}', '${ART}', 'receive', 100);
insert into inventory_stock_movements(workspace_id, inventory_item_id, movement_type, quantity, cuadrilla_id, clave) values ('${E}', '${ART}', 'entrega', 100, '${CUAD}', gen_random_uuid());`);
const [, coordina, oficina, t1, t2] = await Promise.all(nombres.map((n) => P[n].sesion()));

/** Dos sesiones de verdad: retiene un cerrojo (o una operación sin confirmar), espera a que las peticiones queden detenidas en él y lo suelta. */
async function aLaVez(retiene, ...peticiones) {
  const p = spawn("docker", ["compose", "exec", "-T", "-e", "PGAPPNAME=traba", ...psql.slice(3)], { cwd: sb, stdio: ["pipe", "ignore", "inherit"] });
  const fin = new Promise((ok, no) => p.on("close", (c) => (c ? no(new Error("La sesión que retiene ha fallado")) : ok())));
  p.stdin.write(`begin;\n${retiene};\n`);
  await hasta("el cerrojo", () => sql("select count(*) from pg_stat_activity where application_name = 'traba' and state = 'idle in transaction'") === "1");
  const r = peticiones.map((f) => f());
  try {
    await hasta("las peticiones detenidas a la vez", () => Number(sql("select count(*) from pg_stat_activity where datname = 'postgres' and wait_event_type = 'Lock'")) >= peticiones.length, 6);
  } finally { p.stdin.end("commit;\n"); }
  await fin;
  return Promise.all(r);
}
const como = (quien, llamada) => `set local role authenticated;\nselect set_config('request.jwt.claims', '{"sub":"${P[quien].id}","role":"authenticated"}', true);\n${llamada}`;
const cerrojo = (texto) => `select pg_advisory_xact_lock(hashtextextended('${texto}', 0))`;
const filaDe = (tabla, id) => `select 1 from ${tabla} where id = '${id}' for update`;
const estados = (r) => r.map((x) => x.estado).sort((a, b) => a - b);

// 1. Aviso: el mismo correo registrado por dos personas a la vez.
const aviso = { p_workspace: E, p_origen: "Operador sintético", p_id_externo: "SINT-1", p_asunto: "Corte de fibra", p_contenido: "Aviso inventado.", p_canal: "correo", p_cabeceras: { message_id: "<sint-1@example.com>" } };
let r = await aLaVez(cerrojo(`avisos${E}<sint-1@example.com>`), () => rpc(coordina, "aviso_registrar", aviso), () => rpc(oficina, "aviso_registrar", aviso));
assert.deepEqual(r.map((x) => bien(x, "aviso")[0].resultado).sort(), ["nuevo", "repetido"]);
const ticket = r[0].datos[0].ticket_id;
assert.equal(bien(await rpc(oficina, "aviso_registrar", { ...aviso, p_cabeceras: {}, p_contenido: "Corrección del operador." }), "reenvío")[0].resultado, "reenvio");
mal(await rpc(t1, "aviso_registrar", aviso), 403, /permiso/, "un técnico no registra avisos");

// 2. Incidencia: dos personas la crean del mismo ticket; queda una.
const nueva = { workspace_id: E, ticket_id: ticket, project_id: PROY, titulo: "Corte sintético", prioridad: "high" };
r = await aLaVez(cerrojo(`incidencias${E}`), () => alta(coordina, "incidencias", nueva), () => alta(oficina, "incidencias", nueva));
assert.deepEqual(estados(r), [201, 409], JSON.stringify(r.map((x) => x.datos)));
const inc = r.find((x) => x.estado === 201).datos[0].id;

// 3. Órdenes: dos altas simultáneas, numeración sin repetir.
const orden = (titulo) => ({ workspace_id: E, project_id: PROY, incidencia_id: inc, title: titulo, status: "issued", cuadrilla_id: CUAD });
r = await aLaVez(cerrojo(`ordenes${E}`), () => alta(coordina, "work_orders", orden("Fusionar")), () => alta(oficina, "work_orders", orden("Medir")));
const [A, B] = r.map((x) => bien(x, "orden")[0]).sort((x, y) => x.number.localeCompare(y.number));
assert.notEqual(A.number, B.number);
const ficha = async (o, s = t1) => (await lee(s, `orden_fichas?work_order_id=eq.${o.id}&select=*`))[0];
const fa = await ficha(A), fb = await ficha(B);

// 4. Campo sin cobertura: lo hecho se envía después, con su clave y la hora del teléfono.
const antes = (min) => new Date(Date.now() - min * 60000).toISOString();
const op = (o, tipo, datos, min = 30) => ({ p_clave: randomUUID(), p_orden: o.id, p_tipo: tipo, p_datos: datos, p_momento: antes(min) });
const envia = (s, o) => rpc(s, "campo_aplicar", o);
const paso = (o, desde, hasta_, min) => op(o, "estado", { desde, hasta: hasta_ }, min);
const parte = (o, f, texto, mas = {}) => op(o, "ficha", { ficha: f.id, respuestas: { h: texto, ...mas }, entregar: true, visto: f.guardada_en });
const empezar = paso(A, "issued", "in_progress", 90);
r = await aLaVez(cerrojo(`campo${empezar.p_clave}`), () => envia(t1, empezar), () => envia(t1, empezar));
assert.deepEqual(r.map((x) => bien(x, "empezar")).sort(), ["hecha", "repetida"], "el mismo envío a la vez no se duplica");
const nota = op(A, "nota", { texto: "Medida sintética -18 dBm" }, 80);
assert.equal(bien(await envia(t1, nota), "nota"), "hecha");
mal(await envia(t1, paso(A, "in_progress", "completed")), 400, /Falta entregar/, "no se termina sin el parte");
const foto = randomUUID(), ruta = `/storage/v1/object/ordenes/${E}/${A.id}/${foto}.jpg`;
const sube = () => pide(t1, ruta, { cuerpo: Buffer.from("ffd8ffe000104a464946ffd9", "hex"), cabeceras: { "content-type": "image/jpeg" } });
const conFoto = parte(A, fa, "Empalme sintético", { foto: [foto] });
mal(await envia(t1, conFoto), 400, /foto/, "el parte espera a su foto");
bien(await sube(), "foto");
assert.ok((await sube()).estado >= 400, "repetir la subida no la duplica");
assert.equal(bien(await envia(t1, conFoto), "parte con la foto ya subida"), "hecha");
// Coordinación pausa mientras el técnico está sin cobertura: se avisa y no se pisa.
bien(await pide(coordina, `/rest/v1/work_orders?id=eq.${A.id}`, { metodo: "PATCH", cuerpo: { status: "on_hold" } }), "pausa");
mal(await envia(t1, paso(A, "in_progress", "completed")), 400, /ha cambiado mientras tanto/, "conflicto");
mal(await envia(t1, paso(A, "on_hold", "completed", 12)), 400, /transition/, "en pausa no se termina");
bien(await envia(t1, paso(A, "on_hold", "in_progress", 11)), "reanudar tras revisar");
assert.equal(bien(await envia(t1, paso(A, "in_progress", "completed", 10)), "terminar"), "hecha");

// Dos técnicos de la cuadrilla entregan el mismo parte a la vez.
bien(await envia(t2, paso(B, "issued", "in_progress", 60)), "empezar B");
r = await aLaVez(filaDe("work_orders", B.id), () => envia(t1, parte(B, fb, "Medición uno")), () => envia(t2, parte(B, fb, "Medición dos")));
assert.deepEqual(estados(r), [200, 400], JSON.stringify(r.map((x) => x.datos)));
assert.match(r.find((x) => x.estado === 400).datos.message, /ya está entregada/);
bien(await envia(t2, paso(B, "in_progress", "completed", 20)), "terminar B");

// 5. Material: los dos gastan a la vez más de lo que hay; se rectifica sin borrar.
const consumo = (s, cantidad, clave_ = randomUUID()) => rpc(s, "material_consumir", { p_workspace: E, p_clave: clave_, p_orden: A.id, p_origen: "fibraport", p_articulo: ART, p_cantidad: cantidad, p_cuadrilla: CUAD });
const saldo = () => Number(sql(`select cantidad from material_saldos where workspace_id = '${E}' and inventory_item_id = '${ART}'`));
r = await aLaVez(filaDe("inventory_items", ART), () => consumo(t1, 60), () => consumo(t2, 60));
assert.deepEqual(estados(r), [200, 400], JSON.stringify(r.map((x) => x.datos)));
const gastado = r.find((x) => x.estado === 200).datos;
assert.equal(saldo(), 40);
const anula = { p_clave: randomUUID(), p_movimiento: gastado, p_motivo: "Eran 40, no 60" };
const anulado = bien(await rpc(coordina, "material_anular_consumo", anula), "anular");
assert.equal(bien(await rpc(coordina, "material_anular_consumo", anula), "anular otra vez"), anulado);
const clave40 = randomUUID(), bueno = bien(await consumo(t1, 40, clave40), "consumo bueno");
assert.equal(bien(await consumo(t1, 40, clave40), "reenvío del consumo"), bueno);
mal(await consumo(t1, 41, clave40), 400, /otro movimiento/, "la misma clave con otra cantidad");
assert.equal(saldo(), 60);

// 6. Revisión de oficina.
const cambia = (s, p_estado, p_motivo) => rpc(s, "incidencia_cambiar_estado", { p_incidencia: inc, p_estado, p_motivo });
const marca = async (o) => (await lee(oficina, `orden_revisiones?work_order_id=eq.${o.id}&select=estado,actualizada_en`))[0];
const aprueba = async (s, o) => rpc(s, "revision_aprobar", { p_orden: o.id, p_visto: (await marca(o)).actualizada_en });
bien(await cambia(coordina, "restablecida"), "restablecida");
mal(await cambia(coordina, "cerrada"), 400, /sin aprobar/, "no se cierra sin partes aprobados");
mal(await aprueba(t1, A), 403, null, "quien ejecuta sin ser de oficina no aprueba");
bien(await rpc(oficina, "revision_devolver", { p_orden: A.id, p_fichas: [fa.id], p_motivo: "Falta la medida" }), "devolver");
const corregido = parte(A, await ficha(A), "Empalme sintético con medida", { foto: [foto] });
assert.equal(bien(await envia(t1, corregido), "el técnico corrige"), "hecha");
const visto = (await marca(A)).actualizada_en;
bien(await rpc(coordina, "revision_corregir", { p_ficha: fa.id, p_respuestas: { h: "Empalme sintético, medida -18 dBm", foto: [foto] }, p_motivo: "Redacción", p_visto: (await ficha(A, oficina)).guardada_en }), "oficina corrige");
mal(await rpc(oficina, "revision_aprobar", { p_orden: A.id, p_visto: visto }), 400, /ha cambiado/, "no se aprueba lo que no se ha leído");
const leido = { p_orden: A.id, p_visto: (await marca(A)).actualizada_en };
r = await aLaVez(filaDe("work_orders", A.id), () => rpc(coordina, "revision_aprobar", leido), () => rpc(oficina, "revision_aprobar", leido));
assert.deepEqual(estados(r), [204, 400], "dos aprobaciones a la vez: una");
bien(await aprueba(oficina, B), "aprobar B");
const historial = (await lee(oficina, `orden_revision_historial?work_order_id=eq.${A.id}&select=accion&order=id`)).map((x) => x.accion);
assert.deepEqual(historial, ["recibida", "devuelta", "entregada", "corregida", "aprobada"]);

// 7. Cierre frente a otra sesión que deshace lo que exige. La primera operación queda sin confirmar mientras llega la segunda.
const reabrir = () => rpc(oficina, "revision_reabrir", { p_orden: A.id, p_motivo: "Revisar la medida" });
const cerrar = `select incidencia_cambiar_estado('${inc}', 'cerrada')`;
[r] = await aLaVez(como("oficina", `select revision_reabrir('${A.id}', 'Revisar la medida')`), () => cambia(coordina, "cerrada"));
mal(r, 400, /sin aprobar/, "cerrar mientras se reabre");
bien(await aprueba(oficina, A), "volver a aprobar");
[r] = await aLaVez(como("coordina", cerrar), reabrir);
mal(r, 400, /cerrada/, "reabrir mientras se cierra");
bien(await cambia(oficina, "en_curso", "El operador vuelve a avisar"), "reabrir la incidencia");
bien(await cambia(oficina, "restablecida"), "restablecida otra vez");
[r] = await aLaVez(como("coordina", cerrar), () => alta(oficina, "work_orders", orden("Orden que llega tarde")));
mal(r, 400, /terminada/, "añadir una orden mientras se cierra");
assert.equal(sql(`select i.estado || ' ' || count(*) filter (where v.estado = 'aprobada') || '/' || count(*) from incidencias i join work_orders o on o.incidencia_id = i.id
  left join orden_revisiones v on v.work_order_id = o.id where i.id = '${inc}' group by i.estado`), "cerrada 2/2");

// 8. La base cae a mitad de una operación: no queda nada a medias y reenviar la completa una sola vez.
const cortado = randomUUID(), sinRed = op(A, "nota", { texto: "Nota escrita durante la caída" }, 1);
const colgada = spawn("docker", ["compose", "exec", "-T", "-e", "PGAPPNAME=cortada", ...psql.slice(3)], { cwd: sb, stdio: ["pipe", "ignore", "ignore"] });
colgada.stdin.on("error", () => {});
colgada.stdin.write(`begin;\n${como("tecnico1", `select material_consumir('${E}', '${cortado}', '${A.id}', 'fibraport', '${ART}', 5, null, '${CUAD}')`)};\n`);
await hasta("la operación sin confirmar", () => sql("select count(*) from pg_stat_activity where application_name = 'cortada' and state = 'idle in transaction'") === "1");
docker("kill", "db");
colgada.kill();
console.log("DIAG 0", JSON.stringify(await envia(t1, sinRed)));
async function levantado() {
  await hasta("la API", async () => (await pide(coordina, "/rest/v1/workspaces?select=id", { metodo: "GET" })).estado === 200, 120);
  await hasta("el inicio de sesión", async () => Boolean(await P.oficina.sesion()), 60);
  // Compose abandona en cuanto ve un servicio aún marcado como enfermo: se repite hasta que todos se recuperan.
  await hasta("todos los servicios sanos", () => Boolean(docker("up", "-d", "--wait", "--wait-timeout", "60") || true), 180);
}
docker("up", "-d", "--wait", "db");
await levantado();
for (let i = 1; i <= 6; i++) {
  docker("kill", "db");
  for (let j = 0; j < 4; j++) { console.log("DIAG", i, j, JSON.stringify(await envia(t1, op(A, "nota", { texto: "sonda " + i + " " + j }, 1)))); await new Promise((r) => setTimeout(r, j * 500)); }
  docker("up", "-d", "--wait", "db");
  await levantado();
}
console.log("DIAG notas", sql(`select count(*) from orden_notas where texto like 'sonda%' or texto = 'Nota escrita durante la caída'`));
process.exit(1);
assert.equal(saldo(), 60, "lo no confirmado no se ha gastado");
assert.equal(sql(`select count(*) from inventory_stock_movements where clave = '${cortado}'`), "0");
assert.equal(bien(await envia(t1, sinRed), "reenvío tras la caída"), "hecha");
const tras = bien(await consumo(t1, 5, cortado), "reenvío del consumo cortado");
assert.equal(bien(await consumo(t1, 5, cortado), "y otra vez"), tras);
assert.equal(saldo(), 55, "una orden aprobada sigue admitiendo consumos");

// 9. Reinicio de los servicios: el estado es el mismo y repetir envíos antiguos no cambia nada.
const huella = () => sql(["incidencias", "incidencia_eventos", "work_orders", "orden_fichas", "orden_ficha_historial", "orden_revisiones", "orden_revision_historial", "orden_notas", "campo_operaciones", "inventory_stock_movements", "ticket_versiones"]
  .map((t) => `select '${t} ' || count(*) || ' ' || md5(coalesce(string_agg(x::text, '|' order by x::text), '')) from ${t} x where workspace_id = '${E}';`).join("\n"));
const estado = huella();
docker("restart");
await levantado();
for (const x of [empezar, nota, conFoto, sinRed]) assert.equal(bien(await envia(t1, x), "reenvío tras reiniciar"), "repetida");
assert.equal(bien(await consumo(t1, 40, clave40), "consumo repetido tras reiniciar"), bueno);
assert.equal(huella(), estado, "reiniciar y reenviar no cambia nada");
assert.equal((await pide(t1, ruta, { metodo: "GET" })).estado, 200, "la foto sigue ahí");
console.log("Circuito completo, choques, caída y reinicio: correcto");
