// Solo CI: conecta un Telegram simulado y comprueba vincular, preguntar, fuentes, permiso retirado y apagado, con el servicio real en marcha.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { appendFileSync, readFileSync } from "node:fs";
import { createServer } from "node:http";
import { cifrar } from "../../../supabase/functions/ia/cifrado.ts";

if (process.env.CI !== "true") throw new Error("Solo para CI");
const sb = "/opt/mantenimientored/supabase", clave = "123456:" + "x".repeat(35);
const sql = (q) => execFileSync("docker", ["compose", "exec", "-T", "db", "psql", "-X", "-Atq", "-v", "ON_ERROR_STOP=1", "-U", "postgres", "-d", "postgres"], { cwd: sb, input: q, encoding: "utf8" }).trim();
const cola = [], dichos = [], modelo = [];
let n = 0;
createServer((q, r) => {
  let cuerpo = "";
  q.on("data", (d) => (cuerpo += d)).on("end", async () => {
    const metodo = q.url.split("/").at(-1), d = cuerpo && !q.url.startsWith("/file") ? JSON.parse(cuerpo) : {};
    let result = {};
    if (q.url === "/v1/chat/completions") { modelo.push(d); return r.end(JSON.stringify({ choices: [{ message: { content: "Limpieza en seco [1]." } }], usage: { prompt_tokens: 9, completion_tokens: 3 } })); }
    if (q.url === `/file/bot${clave}/foto.png`) return r.end(Buffer.from("89504e470d0a1a0a", "hex"));
    if (!q.url.startsWith(`/bot${clave}/`)) return r.end('{"ok":false,"error_code":401}');
    if (metodo === "getMe") result = { username: "ensayo_bot" };
    if (metodo === "getUpdates") { for (let i = 0; i < 20 && !cola.some((u) => u.update_id >= d.offset); i++) await new Promise((s) => setTimeout(s, 100)); result = cola.filter((u) => u.update_id >= d.offset); }
    if (metodo === "getFile") result = { file_path: "foto.png" };
    if (metodo === "sendMessage") dichos.push(d.text);
    r.end(JSON.stringify({ ok: true, result }));
  });
}).listen(9912, "0.0.0.0");
async function dice(text, mas) {
  dichos.length = 0;
  cola.push({ update_id: ++n, message: { chat: { id: 5, type: "private" }, from: { is_bot: false }, text, ...mas } });
  for (let i = 0; i < 900 && !dichos.length; i++) await new Promise((s) => setTimeout(s, 100));
  return dichos.join("|");
}
// Sin bloquear: el Telegram simulado contesta desde este mismo proceso.
const guion = (a, entrada) => new Promise((si, no) => {
  const p = spawn(new URL("../telegram.sh", import.meta.url).pathname, a, { stdio: ["pipe", "inherit", "inherit"] });
  p.on("exit", (c) => (c ? no(new Error("telegram.sh " + c)) : si())); p.stdin.end(entrada);
});

appendFileSync(sb + "/.env", "TELEGRAM_ORIGEN_ENSAYO=http://172.17.0.1:9912\nIA_ORIGEN_ENSAYO=http://172.17.0.1:9912\n");
const u = "eeeeeeee-0000-4000-8000-000000000001", e = "eeeeeeee-0000-4000-8000-000000000002";
sql(`insert into auth.users(id, email, aud, role) values ('${u}', 'telegram@example.com', 'authenticated', 'authenticated');
  insert into public.users(id, email) values ('${u}', 'telegram@example.com') on conflict do nothing;
  insert into workspaces(id, name, owner_id) values ('${e}', 'Telegram', '${u}');
  insert into workspace_members(workspace_id, user_id, role, role_template_id) select '${e}', '${u}', 'admin', id from workspace_role_templates where workspace_id = '${e}' and name = 'Administrador' on conflict do nothing;`);
await guion(["--configurar"], clave + "\n");
assert.match(await dice("¿Hay alguien?"), /no está vinculado/);
const codigo = sql(`select set_config('request.jwt.claims', '{"sub":"${u}","role":"authenticated"}', false) \\gset x\nselect telegram_autorizar('${e}', true) \\gset y\nselect telegram_codigo('${e}');`);
assert.match(await dice("/start " + codigo), /Chat vinculado/);
assert.match(await dice("/start " + codigo), /caducado/);
assert.match(await dice("¿Cuál es la potencia óptica mínima?"), /apuntada para ingeniería/);
assert.equal(sql(`select canal || ' ' || (autor_id = '${u}') from agente_consultas where workspace_id = '${e}'`), "telegram true");

// Con IA: el mismo camino que la aplicación, hasta el proveedor simulado y de vuelta al chat.
const [cx, md, doc] = [3, 4, 5].map((x) => u.slice(0, -1) + x);
const maestra = readFileSync(sb + "/.env", "utf8").match(/^IA_CLAVE=(.*)$/m)[1];
sql(`insert into ia_conexiones(id, workspace_id, tipo, gestion, nombre, url, clave_cifrada, estado, activa, autorizada) values ('${cx}', '${e}', 'compatible', 'propia', 'Ensayo', 'http://172.17.0.1:9912/v1', '${await cifrar(maestra, cx, "clave-de-ensayo")}', 'correcta', true, true);
  insert into ia_modelos(id, conexion_id, modelo, nombre, habilitado, capacidades, precio_entrada, precio_salida) values ('${md}', '${cx}', 'm', 'm', true, '{texto,imagen}', 0, 0);
  insert into ia_funciones(workspace_id, funcion, activa, capacidades, max_entrada, max_salida, max_segundos) values ('${e}', 'consulta', true, '{texto}', 30000, 500, 30), ('${e}', 'vision', true, '{texto,imagen}', 60000, 500, 30);
  insert into ia_candidatos select '${e}', f, '${md}', 1 from unnest(array['consulta', 'vision']) f;
  insert into conocimientos(id, workspace_id, clase, titulo, respuesta, global, autor_id) values ('${doc}', '${e}', 'pregunta', 'Limpieza de conectores', 'Limpiar en seco.', true, '${u}');
  select set_config('request.jwt.claims', '{"sub":"${u}","role":"authenticated"}', false); select conocimiento_pasar('${doc}', 'revision'); select conocimiento_pasar('${doc}', 'publicada');`);
assert.match(await dice("limpieza de conectores"), /Limpieza en seco \[1\][^]*Fuentes:\n\[1\] Limpieza de conectores/);
assert.match(await dice(undefined, { caption: "limpieza de conectores", photo: [{ file_id: "f", file_size: 8 }] }), /Limpieza en seco/);
assert.match(JSON.stringify(modelo[1].messages), /data:image\/png;base64,iVBORw0KGgo=/);
assert.equal(sql(`select string_agg(funcion || ' ' || estado, ', ' order by funcion) from ia_operaciones where workspace_id = '${e}'`), "consulta correcta, vision correcta");
assert.equal(sql(`select count(*) from agente_consultas where workspace_id = '${e}' and respuesta like 'Limpieza%'`), "2");
sql(`update telegram_ajustes set autorizado = false where workspace_id = '${e}'`);
assert.match(await dice("¿Y ahora?"), /no está vinculado/);
await guion(["--quitar"], "");
assert.equal(sql("select count(*) from telegram_bot"), "0");
sql(`delete from workspaces where id = '${e}'; delete from auth.users where id = '${u}'`);
console.log("telegram: correcto");
process.exit(0);
