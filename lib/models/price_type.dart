enum PriceType {
  fixedPrice,
  timeAndMaterial,
  costPlus,
  unitPrice;

  String get displayName {
    switch (this) {
      case PriceType.fixedPrice:
        return 'Precio cerrado';
      case PriceType.timeAndMaterial:
        return 'Tiempo y materiales';
      case PriceType.costPlus:
        return 'Coste más margen';
      case PriceType.unitPrice:
        return 'Precio unitario';
    }
  }

  String get description {
    switch (this) {
      case PriceType.fixedPrice:
        return 'Precio total del proyecto acordado de antemano. Beneficio = importe del contrato - costes reales.';
      case PriceType.timeAndMaterial:
        return 'Se factura al cliente las horas reales + materiales + margen. Habitual cuando el alcance es incierto.';
      case PriceType.costPlus:
        return 'Se factura al cliente todos los costes + un porcentaje o cuota fija acordados. Precios transparentes.';
      case PriceType.unitPrice:
        return 'Precio según unidades de obra (p. ej., por metro cuadrado o por estancia).';
    }
  }

  static PriceType fromString(String value) {
    switch (value.toLowerCase()) {
      case 'fixedprice':
      case 'fixed_price':
        return PriceType.fixedPrice;
      case 'timeandmaterial':
      case 'time_and_material':
      case 'time&material':
        return PriceType.timeAndMaterial;
      case 'costplus':
      case 'cost_plus':
        return PriceType.costPlus;
      case 'unitprice':
      case 'unit_price':
        return PriceType.unitPrice;
      default:
        return PriceType.timeAndMaterial; // Default fallback
    }
  }

  @override
  String toString() {
    return name;
  }
}
