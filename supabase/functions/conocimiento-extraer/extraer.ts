// Convierte un documento en fragmentos con su ubicación. Solo lee texto: ni macros, ni enlaces, ni objetos incrustados.
export type Fragmento = { ubicacion: string; texto: string };
export type Lectores = {
  descomprimir: (datos: Uint8Array, elegir: (f: { name: string; originalSize: number }) => boolean) => Record<string, Uint8Array>;
  paginas: (datos: Uint8Array) => Promise<string[]>;
};

const MAXIMO_DESCOMPRIMIDO = 60 * 1024 * 1024, MAXIMO_FRAGMENTOS = 5000, TAMANO = 1200;
const texto = (b: Uint8Array) => new TextDecoder().decode(b);
const entidades: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'" };
const limpio = (xml: string) =>
  xml.replace(/<[^>]*>/g, "").replace(/&(?:#x([0-9a-f]+)|#(\d+)|(\w+));/gi, (t, h, d, n) => {
    const c = h ? parseInt(h, 16) : d ? +d : 0;
    return n ? entidades[n] ?? t : c > 0 && c <= 0x10ffff ? String.fromCodePoint(c) : "";
  });

/// Junta párrafos hasta el tamaño máximo; uno más largo se parte.
export function trocear(ubicacion: string, contenido: string): Fragmento[] {
  const r: Fragmento[] = [];
  let actual = "";
  const cierra = () => { if (actual.trim()) r.push({ ubicacion, texto: actual.trim() }); actual = ""; };
  for (const p of contenido.replace(/\0/g, "").split("\n")) {
    if (actual.length + p.length > TAMANO) cierra();
    for (let resto = p; ; ) {
      if (resto.length <= TAMANO) { actual += resto + "\n"; break; }
      const corte = resto.lastIndexOf(" ", TAMANO);
      const n = corte > TAMANO / 2 ? corte : TAMANO;
      r.push({ ubicacion, texto: resto.slice(0, n).trim() });
      resto = resto.slice(n);
    }
  }
  cierra();
  return r.filter((f) => f.texto);
}

function porSecciones(lineas: { titulo: boolean; texto: string }[]): Fragmento[] {
  const r: Fragmento[] = [];
  let seccion = "", cuerpo: string[] = [];
  const cierra = () => { r.push(...trocear(seccion && `sección «${seccion}»`, [seccion, ...cuerpo].join("\n"))); cuerpo = []; };
  for (const l of lineas) {
    if (l.titulo && l.texto.trim()) { cierra(); seccion = l.texto.trim().slice(0, 200); } else cuerpo.push(l.texto);
  }
  cierra();
  return r;
}

function docx(f: Record<string, Uint8Array>): Fragmento[] {
  const xml = texto(f["word/document.xml"] ?? new Uint8Array()).replace(/<w:p(?: [^>]*)?\/>/g, "");
  return porSecciones([...xml.matchAll(/<w:p[ >][\s\S]*?<\/w:p>/g)].map(([p]) => ({
    titulo: /<w:pStyle w:val="(Heading|T[ií]?tulo|Title)/i.test(p),
    texto: limpio(p.replace(/<w:(tab|br)\b[^>]*>/g, " ").replace(/<w:instrText[\s\S]*?<\/w:instrText>/g, "")),
  })));
}

/// shortcut: las fechas salen como número de serie de Excel; convertirlas cuando algún documento lo necesite.
function xlsx(f: Record<string, Uint8Array>): Fragmento[] {
  const leer = (n: string) => texto(f[n] ?? new Uint8Array());
  const visibles = (x: string) => limpio(x.replace(/<rPh[\s\S]*?<\/rPh>/g, ""));
  const comunes = [...leer("xl/sharedStrings.xml").replace(/<si\/>/g, "<si></si>").matchAll(/<si>([\s\S]*?)<\/si>/g)].map((m) => visibles(m[1]));
  const destinos = Object.fromEntries([...leer("xl/_rels/workbook.xml.rels").matchAll(/<Relationship\b[^>]*>/g)].map(([r]) =>
    [/\bId="([^"]*)"/.exec(r)?.[1], /\bTarget="\/?(?:xl\/)?([^"]*)"/.exec(r)?.[1]]));
  return [...leer("xl/workbook.xml").matchAll(/<sheet\b[^>]*>/g)].flatMap(([h]) => {
    const nombre = limpio(/\bname="([^"]*)"/.exec(h)?.[1] ?? ""), hoja = leer(`xl/${destinos[/\br:id="([^"]*)"/.exec(h)?.[1] ?? ""]}`).replace(/<(row|c)\b[^>]*\/>/g, "");
    const filas = [...hoja.matchAll(/<row\b[^>]*>([\s\S]*?)<\/row>/g)].map((m, i) => ({
      n: /\br="(\d+)"/.exec(m[0])?.[1] ?? `${i + 1}`,
      t: [...m[1].matchAll(/<c\b([^>]*?)>([\s\S]*?)<\/c>/g)].map(([, a, c]) => {
        const v = /<v>([\s\S]*?)<\/v>/.exec(c)?.[1] ?? "";
        return /\bt="s"/.test(a) ? comunes[+v] ?? "" : /\bt="inlineStr"/.test(a) ? visibles(c) : limpio(v);
      }).filter((t) => t.trim()).join(" · "),
    })).filter((x) => x.t);
    const r: Fragmento[] = [];
    for (let i = 0; i < filas.length; ) {
      let j = i, largo = 0;
      while (j < filas.length && (j === i || largo + filas[j].t.length <= TAMANO)) largo += filas[j++].t.length + 1;
      r.push(...trocear(`hoja «${nombre}», filas ${filas[i].n}-${filas[j - 1].n}`, filas.slice(i, j).map((x) => x.t).join("\n")));
      i = j;
    }
    return r;
  });
}

const empieza = (d: Uint8Array, firma: string) => [...firma].every((c, i) => d[i] === c.charCodeAt(0));

/// Lanza un error con un mensaje para la persona si el fichero no es lo que dice ser.
export async function extraer(tipo: string, datos: Uint8Array, l: Lectores): Promise<Fragmento[]> {
  let r: Fragmento[];
  if (tipo === "md") {
    let t: string;
    try { t = new TextDecoder("utf-8", { fatal: true }).decode(datos); } catch { throw new Error("El texto no está en UTF-8."); }
    if (t.includes("\0")) throw new Error("El fichero no es de texto.");
    r = porSecciones(t.split(/\r?\n/).map((x) => ({ titulo: /^#{1,6} /.test(x), texto: x.replace(/^#{1,6} /, "") })));
  } else if (tipo === "pdf") {
    if (!empieza(datos, "%PDF-")) throw new Error("El fichero no es un PDF.");
    r = (await l.paginas(datos)).flatMap((p, i) => trocear(`página ${i + 1}`, p));
  } else {
    if (!empieza(datos, "PK")) throw new Error("El fichero está dañado, tiene contraseña o no es del tipo indicado.");
    let total = 0;
    const f = l.descomprimir(datos, (x) => {
      if (!/^(word\/document\.xml|xl\/(workbook|sharedStrings)\.xml|xl\/_rels\/workbook\.xml\.rels|xl\/worksheets\/[^/]+\.xml)$/.test(x.name)) return false;
      if ((total += x.originalSize) > MAXIMO_DESCOMPRIMIDO) throw new Error("El documento es demasiado grande una vez abierto.");
      return true;
    });
    if (!f[tipo === "docx" ? "word/document.xml" : "xl/workbook.xml"]) throw new Error(`El fichero no es un ${tipo.toUpperCase()}.`);
    r = tipo === "docx" ? docx(f) : xlsx(f);
  }
  if (r.length > MAXIMO_FRAGMENTOS) throw new Error("El documento es demasiado largo. Divídelo en partes.");
  return r;
}
