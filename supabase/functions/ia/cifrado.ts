// Las claves de los proveedores se guardan cifradas con IA_CLAVE, que solo está en el entorno del servidor. La conexión va ligada al cifrado: copiarlo a otra fila no sirve.
const b64 = (b: Uint8Array) => btoa(String.fromCharCode(...b));
const de64 = (t: string) => Uint8Array.from(atob(t), (c) => c.charCodeAt(0));

async function clave(maestra: string): Promise<CryptoKey> {
  if (!/^[0-9a-f]{64}$/i.test(maestra)) throw new Error("Falta IA_CLAVE en el servidor");
  return await crypto.subtle.importKey("raw", Uint8Array.from(maestra.match(/../g)!, (x) => parseInt(x, 16)), "AES-GCM", false, ["encrypt", "decrypt"]);
}
export async function cifrar(maestra: string, conexion: string, texto: string): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12)), t = new TextEncoder();
  const c = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: t.encode(conexion) }, await clave(maestra), t.encode(texto));
  return `v1.${b64(iv)}.${b64(new Uint8Array(c))}`;
}
export async function descifrar(maestra: string, conexion: string, cifrado: string): Promise<string> {
  const [v, iv, c] = cifrado.split(".");
  if (v !== "v1") throw new Error("Cifrado desconocido");
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: "AES-GCM", iv: de64(iv), additionalData: new TextEncoder().encode(conexion) }, await clave(maestra), de64(c)));
}
