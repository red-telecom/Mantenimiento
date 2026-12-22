/// Alcance funcional de MantenimientoRed (MR-014).
///
/// Los módulos ajenos al mantenimiento de infraestructuras se han retirado. Los
/// enlaces antiguos que apuntaban a ellos vuelven al inicio.
library;

const _prefijosOcultos = [
  '/ai-assistant',
  '/bid-packages',
  '/budget',
  '/change-orders',
  '/documents', // documentos comerciales
  '/financials',
  '/opportunities',
  '/portal', // sin acceso externo
  '/settings/api-keys',
  '/settings/document-numbering',
  '/sign', // firma pública de documentos comerciales
  '/subcontracts',
  '/time',
  '/time-tracking',
  '/vehicles',
  '/vendor-portal',
];

final _seccionesDeProyectoOcultas = RegExp(
  r'^/projects/[^/]+/(ai-plan|budget|costs|holdback-releases|pay-applications|plans)(/|$)',
);

/// Si [ruta] (sin parámetros) pertenece a un módulo fuera de alcance.
bool rutaOculta(String ruta) =>
    _prefijosOcultos.any((p) => ruta == p || ruta.startsWith('$p/')) ||
    _seccionesDeProyectoOcultas.hasMatch(ruta);

