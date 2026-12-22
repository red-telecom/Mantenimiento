// Sirve pdf.js desde el propio dominio (tool/web_vendor.sh).
import './vendor/pdfjs/build/pdf.min.mjs';

globalThis.pdfjsLib.GlobalWorkerOptions.workerSrc =
  new URL('./vendor/pdfjs/build/pdf.worker.min.mjs', import.meta.url).href;
globalThis.pdfRenderOptions = {
  cMapUrl: new URL('./vendor/pdfjs/cmaps/', import.meta.url).href,
  cMapPacked: true,
};
