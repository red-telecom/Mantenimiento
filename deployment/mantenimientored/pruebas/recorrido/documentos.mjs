// Documentos sintéticos mínimos de cada formato admitido.
import { strToU8, zipSync } from 'fflate';

const ensambla = (objetos) => {
  let r = '%PDF-1.4\n'; const pos = objetos.map((o, i) => { const p = r.length; r += `${i + 1} 0 obj${o}\nendobj\n`; return p; });
  const x = r.length; r += `xref\n0 ${objetos.length + 1}\n0000000000 65535 f \n${pos.map((p) => `${String(p).padStart(10, '0')} 00000 n \n`).join('')}trailer<</Size ${objetos.length + 1}/Root 1 0 R>>\nstartxref\n${x}\n%%EOF`;
  return Uint8Array.from(r, (c) => c.charCodeAt(0));
};
export const pdf = (paginas) => {
  const objetos = ['<</Type/Catalog/Pages 2 0 R>>', `<</Type/Pages/Kids[${paginas.map((_, i) => `${4 + i * 2} 0 R`).join(' ')}]/Count ${paginas.length}>>`, '<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>'];
  paginas.forEach((t, i) => { const s = t ? `BT /F1 12 Tf 50 700 Td (${t}) Tj ET` : '0 0 100 100 re f';
    objetos.push(`<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Resources<</Font<</F1 3 0 R>>>>/Contents ${5 + i * 2} 0 R>>`, `<</Length ${s.length}>>stream\n${s}\nendstream`); });
  return ensambla(objetos);
};
// Una página que solo es una foto, como la que deja un escáner.
export const escaneada = (jpg, ancho, alto, canales) => ensambla(['<</Type/Catalog/Pages 2 0 R>>', '<</Type/Pages/Kids[3 0 R]/Count 1>>', '<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Resources<</XObject<</I 4 0 R>>>>/Contents 5 0 R>>',
  `<</Type/XObject/Subtype/Image/Width ${ancho}/Height ${alto}/ColorSpace/${canales === 1 ? "DeviceGray" : "DeviceRGB"}/BitsPerComponent 8/Filter/DCTDecode/Length ${jpg.length}>>stream\n${jpg.toString('latin1')}\nendstream`,
  '<</Length 27>>stream\n595 0 0 842 0 0 cm /I Do   \nendstream']);
const zip = (f) => zipSync(Object.fromEntries(Object.entries(f).map(([n, t]) => [n, strToU8(t)])));
const parrafo = (t, estilo) => `<w:p>${estilo ? `<w:pPr><w:pStyle w:val="${estilo}"/></w:pPr>` : ''}<w:r><w:t>${t}</w:t></w:r></w:p>`;

export const documentos = {
  pdf: pdf(['Portada del manual sintetico', 'Reflectometria de enlaces troncales']),
  escaneado: pdf(['']),
  docx: zip({ 'word/document.xml': `<w:document><w:body>${parrafo('Presentación')}${parrafo('Limpieza de conectores', 'Ttulo1')}${parrafo('Usa toallitas &amp; alcohol isopropílico.')}</w:body></w:document>` }),
  xlsx: zip({
    'xl/workbook.xml': '<workbook><sheets><sheet name="Umbrales" sheetId="1" r:id="rId7"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<Relationships><Relationship Id="rId7" Target="worksheets/hoja9.xml"/></Relationships>',
    'xl/sharedStrings.xml': '<sst><si><t>Potencia recibida</t></si></sst>',
    'xl/worksheets/hoja9.xml': '<worksheet><sheetData><row r="1"/><row r="4"><c r="A4" t="s"><v>0</v></c><c r="B4"/><c r="C4"><v>-18.5</v></c></row></sheetData></worksheet>',
  }),
  md: strToU8('# Arquetas\n\nRevisar el nivel de agua.\n\n## Cierre\n\nComprobar la tapa.'),
  falso: strToU8('esto no es un PDF'),
};
