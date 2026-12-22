enum PriceType {
  fixedPrice,
  timeAndMaterial,
  costPlus,
  unitPrice;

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
