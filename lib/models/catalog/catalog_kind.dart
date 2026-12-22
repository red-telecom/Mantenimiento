/// Type of a catalog item. Drives where it is suggested in the UI and what
/// default document wiring is applied when it is added to a document.
enum CatalogKind {
  product('product', 'Producto'),
  service('service', 'Servicio'),
  bundle('bundle', 'Paquete'),
  labor('labor', 'Mano de obra'),
  expense('expense', 'Gasto'),
  fee('fee', 'Tarifa'),
  nonInventory('non_inventory', 'Sin inventario');

  final String wire;
  final String label;
  const CatalogKind(this.wire, this.label);

  static CatalogKind fromWire(String? v) {
    if (v == null) return CatalogKind.service;
    for (final k in CatalogKind.values) {
      if (k.wire == v) return k;
    }
    return CatalogKind.service;
  }
}
