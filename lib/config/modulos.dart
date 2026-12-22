/// Alcance funcional de MantenimientoRed (MR-014).
///
/// Los módulos ajenos al mantenimiento de infraestructuras se conservan en el
/// código heredado, pero ninguna ruta llega a ellos: el enrutador consulta
/// [rutaOculta] antes de resolver cualquier dirección. Ocultar no sustituye a
/// los permisos: los datos siguen protegidos por RLS.
library;

/// Los documentos comerciales, la facturación y la contabilidad quedan fuera de alcance: sus apartados no
/// se muestran dentro de las pantallas que sí se usan.
const finanzasVisibles = false;

const _prefijosOcultos = [
  '/ai-assistant',
  '/bid-packages',
  '/budget',
  '/change-orders',
  '/documents', // pedidos, ofertas y facturas
  '/financials',
  '/opportunities',
  '/portal/invoices',
  '/portal/property',
  '/settings/api-keys',
  '/settings/document-numbering',
  '/subcontracts',
  '/time',
  '/time-tracking',
  '/vehicles',
  '/vendor-portal/bids',
  '/vendor-portal/bills',
  '/vendor-portal/selections',
];

final _seccionesDeProyectoOcultas = RegExp(
  r'^/projects/[^/]+/(ai-plan|budget|costs|holdback-releases|pay-applications|plans)(/|$)',
);

/// Si [ruta] (sin parámetros) pertenece a un módulo fuera de alcance.
bool rutaOculta(String ruta) =>
    _prefijosOcultos.any((p) => ruta == p || ruta.startsWith('$p/')) ||
    _seccionesDeProyectoOcultas.hasMatch(ruta);

