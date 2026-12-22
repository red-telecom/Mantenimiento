import 'package:flutter/material.dart';

/// Enum representing different types of companies/businesses
enum CompanyType {
  restoration,
  construction,
  roofing,
  plumbing,
  hvac,
  electrical,
  painting,
  flooring,
  remodeling,
  landscaping,
  propertyManagement,
  cleaningServices,
  pestControl,
  poolService,
  generalContractor,
  other;

  /// Display name for UI
  String get displayName {
    switch (this) {
      case CompanyType.restoration:
        return 'Restauración';
      case CompanyType.construction:
        return 'Construcción';
      case CompanyType.roofing:
        return 'Cubiertas';
      case CompanyType.plumbing:
        return 'Fontanería';
      case CompanyType.hvac:
        return 'Climatización';
      case CompanyType.electrical:
        return 'Electricidad';
      case CompanyType.painting:
        return 'Pintura';
      case CompanyType.flooring:
        return 'Suelos';
      case CompanyType.remodeling:
        return 'Reformas';
      case CompanyType.landscaping:
        return 'Paisajismo';
      case CompanyType.propertyManagement:
        return 'Administración de fincas';
      case CompanyType.cleaningServices:
        return 'Servicios de limpieza';
      case CompanyType.pestControl:
        return 'Control de plagas';
      case CompanyType.poolService:
        return 'Mantenimiento de piscinas';
      case CompanyType.generalContractor:
        return 'Contratista general';
      case CompanyType.other:
        return 'Otros';
    }
  }

  /// Category grouping for UI display
  String get category {
    switch (this) {
      case CompanyType.restoration:
      case CompanyType.construction:
      case CompanyType.roofing:
      case CompanyType.plumbing:
      case CompanyType.hvac:
      case CompanyType.electrical:
      case CompanyType.painting:
      case CompanyType.flooring:
      case CompanyType.remodeling:
      case CompanyType.landscaping:
        return 'Oficios y servicios';
      case CompanyType.propertyManagement:
      case CompanyType.cleaningServices:
      case CompanyType.pestControl:
      case CompanyType.poolService:
        return 'Servicios para inmuebles';
      case CompanyType.generalContractor:
      case CompanyType.other:
        return 'General';
    }
  }

  /// Description for each company type
  String get description {
    switch (this) {
      case CompanyType.restoration:
        return 'Restauración de daños por agua, fuego y moho';
      case CompanyType.construction:
        return 'Construcción general y edificación';
      case CompanyType.roofing:
        return 'Instalación y reparación de cubiertas';
      case CompanyType.plumbing:
        return 'Servicios y reparaciones de fontanería';
      case CompanyType.hvac:
        return 'Calefacción, ventilación y aire acondicionado';
      case CompanyType.electrical:
        return 'Instalación y reparación eléctrica';
      case CompanyType.painting:
        return 'Pintura de interiores y exteriores';
      case CompanyType.flooring:
        return 'Instalación y reparación de suelos';
      case CompanyType.remodeling:
        return 'Reformas de viviendas y locales';
      case CompanyType.landscaping:
        return 'Diseño y mantenimiento de jardines';
      case CompanyType.propertyManagement:
        return 'Servicios de administración de fincas';
      case CompanyType.cleaningServices:
        return 'Limpieza comercial y residencial';
      case CompanyType.pestControl:
        return 'Control y exterminio de plagas';
      case CompanyType.poolService:
        return 'Mantenimiento y reparación de piscinas';
      case CompanyType.generalContractor:
        return 'Servicios de contratación general';
      case CompanyType.other:
        return 'Otro tipo de negocio';
    }
  }

  /// Icon for each company type
  IconData get icon {
    switch (this) {
      case CompanyType.restoration:
        return Icons.water_damage;
      case CompanyType.construction:
        return Icons.construction;
      case CompanyType.roofing:
        return Icons.roofing;
      case CompanyType.plumbing:
        return Icons.plumbing;
      case CompanyType.hvac:
        return Icons.hvac;
      case CompanyType.electrical:
        return Icons.electrical_services;
      case CompanyType.painting:
        return Icons.format_paint;
      case CompanyType.flooring:
        return Icons.layers;
      case CompanyType.remodeling:
        return Icons.home_repair_service;
      case CompanyType.landscaping:
        return Icons.grass;
      case CompanyType.propertyManagement:
        return Icons.apartment;
      case CompanyType.cleaningServices:
        return Icons.cleaning_services;
      case CompanyType.pestControl:
        return Icons.pest_control;
      case CompanyType.poolService:
        return Icons.pool;
      case CompanyType.generalContractor:
        return Icons.engineering;
      case CompanyType.other:
        return Icons.business;
    }
  }

  /// Parse string to CompanyType, defaulting to 'other' for unknown values
  static CompanyType fromString(String value) {
    try {
      return CompanyType.values.firstWhere(
        (type) => type.name == value,
        orElse: () => CompanyType.other,
      );
    } catch (e) {
      return CompanyType.other;
    }
  }
}

/// Extension for smart defaults based on company type
extension CompanyTypeDefaults on CompanyType {
  /// Default project terminology for this company type
  String get defaultProjectTerminology {
    switch (this) {
      case CompanyType.restoration:
      case CompanyType.roofing:
      case CompanyType.plumbing:
      case CompanyType.hvac:
      case CompanyType.electrical:
      case CompanyType.painting:
      case CompanyType.flooring:
      case CompanyType.landscaping:
      case CompanyType.cleaningServices:
      case CompanyType.pestControl:
      case CompanyType.poolService:
        return 'Trabajos';
      case CompanyType.propertyManagement:
        return 'Inmuebles';
      case CompanyType.construction:
      case CompanyType.remodeling:
      case CompanyType.generalContractor:
      case CompanyType.other:
        return 'Proyectos';
    }
  }

  /// Default enabled project tabs for this company type
  List<String> get defaultEnabledTabs {
    // Most types use standard tabs (empty list = all enabled).
    // Restoration historically pinned an extra tab — that now lives under
    // 'overview', so the override is unnecessary
    // and we let the consolidated default kick in.
    return [];
  }
}
