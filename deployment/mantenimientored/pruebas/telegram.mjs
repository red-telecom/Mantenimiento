// Solo CI: conecta un Telegram simulado y comprueba vincular, preguntar, fuentes, permiso retirado y apagado, con el servicio real en marcha.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { appendFileSync } from "node:fs";
import { createServer } from "node:http";

if (process.env.CI !== "true") throw new Error("Solo para CI");
const sb = "/opt/mantenimientored/supabase", clave = "123456:" + "x".repeat(35);
const sql = (q) => execFileSync("docker", ["compose", "exec", "-T", "db", "psql", "-X", "-Atq", "-v", "ON_ERROR_STOP=1", "-U", "postgres", "-d", "postgres"], { cwd: sb, input: q, encoding: "utf8" }).trim();
const cola = [], dichos = [];
let n = 0;
createServer((q, r) => {
  let cuerpo = "";
  q.on("data", (d) => (cuerpo += d)).on("end", async () => {
    const metodo = q.url.split("/").at(-1), d = cuerpo ? JSON.parse(cuerpo) : {};
    let result = {};
    if (!q.url.startsWith(`/bot${clave}/`)) return r.end('{"ok":false,"error_code":401}');
    if (metodo === "getMe") result = { username: "ensayo_bot" };
    if (metodo === "getUpdates") { for (let i = 0; i < 20 && !cola.some((u) => u.update_id >= d.offset); i++) await new Promise((s) => setTimeout(s, 100)); result = cola.filter((u) => u.update_id >= d.offset); }
    if (metodo === "sendMessage") dichos.push(d.text);
    r.end(JSON.stringify({ ok: true, result }));
  });
}).listen(9912, "0.0.0.0");
async function dice(text) {
  dichos.length = 0;
  cola.push({ update_id: ++n, message: { chat: { id: 5, type: "private" }, from: { is_bot: false }, text } });
  for (let i = 0; i < 300 && !dichos.length; i++) await new Promise((s) => setTimeout(s, 100));
  return dichos.join("|");
}
// Sin bloquear: el Telegram simulado contesta desde este mismo proceso.
const guion = (a, entrada) => new Promise((si, no) => {
  const p = spawn(new URL("../telegram.sh", import.meta.url).pathname, a, { stdio: ["pipe", "inherit", "inherit"] });
  p.on("exit", (c) => (c ? no(new Error("telegram.sh " + c)) : si())); p.stdin.end(entrada);
});

appendFileSync(sb + "/.env", "TELEGRAM_ORIGEN_ENSAYO=http://172.17.0.1:9912\n");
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
sql(`update telegram_ajustes set autorizado = false where workspace_id = '${e}'`);
assert.match(await dice("¿Y ahora?"), /no está vinculado/);
await guion(["--quitar"], "");
assert.equal(sql("select count(*) from telegram_bot"), "0");
sql(`delete from workspaces where id = '${e}'; delete from auth.users where id = '${u}'`);
console.log("telegram: correcto");
process.exit(0);
