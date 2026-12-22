import 'package:flutter/material.dart';
import '../theme/theme.dart';

enum PlanDiscipline {
  architectural,
  structural,
  electrical,
  plumbing,
  hvac,
  siteCivil,
  other;

  String get displayName {
    switch (this) {
      case PlanDiscipline.architectural:
        return 'Arquitectura';
      case PlanDiscipline.structural:
        return 'Estructura';
      case PlanDiscipline.electrical:
        return 'Electricidad';
      case PlanDiscipline.plumbing:
        return 'Fontanería';
      case PlanDiscipline.hvac:
        return 'Climatización';
      case PlanDiscipline.siteCivil:
        return 'Site/Civil';
      case PlanDiscipline.other:
        return 'Otros';
    }
  }

  String get description {
    switch (this) {
      case PlanDiscipline.architectural:
        return 'Plantas, alzados, secciones, detalles';
      case PlanDiscipline.structural:
        return 'Planos de cimentación, de estructura y detalles estructurales';
      case PlanDiscipline.electrical:
        return 'Planos de electricidad, iluminación y distribución de energía';
      case PlanDiscipline.plumbing:
        return 'Planos de fontanería, saneamiento y suministro de agua';
      case PlanDiscipline.hvac:
        return 'Planos de instalaciones mecánicas, conductos y climatización';
      case PlanDiscipline.siteCivil:
        return 'Planos de emplazamiento, explanación, redes de servicios y paisajismo';
      case PlanDiscipline.other:
        return 'Especificaciones, detalles y otros documentos';
    }
  }

  Color get color {
    switch (this) {
      case PlanDiscipline.architectural:
        return AppColors.info;
      case PlanDiscipline.structural:
        return AppColors.textTertiary;
      case PlanDiscipline.electrical:
        return AppColors.warning;
      case PlanDiscipline.plumbing:
        return AppColors.financialAccent;
      case PlanDiscipline.hvac:
        return AppColors.secondary;
      case PlanDiscipline.siteCivil:
        return AppColors.success;
      case PlanDiscipline.other:
        return AppColors.messageAccent;
    }
  }

  IconData get icon {
    switch (this) {
      case PlanDiscipline.architectural:
        return Icons.architecture;
      case PlanDiscipline.structural:
        return Icons.foundation;
      case PlanDiscipline.electrical:
        return Icons.electrical_services;
      case PlanDiscipline.plumbing:
        return Icons.plumbing;
      case PlanDiscipline.hvac:
        return Icons.hvac;
      case PlanDiscipline.siteCivil:
        return Icons.landscape;
      case PlanDiscipline.other:
        return Icons.description;
    }
  }

  /// Convert to database value (snake_case)
  String toDbValue() {
    switch (this) {
      case PlanDiscipline.siteCivil:
        return 'site_civil';
      default:
        return name;
    }
  }

  static PlanDiscipline fromString(String value) {
    switch (value.toLowerCase()) {
      case 'architectural':
        return PlanDiscipline.architectural;
      case 'structural':
        return PlanDiscipline.structural;
      case 'electrical':
        return PlanDiscipline.electrical;
      case 'plumbing':
        return PlanDiscipline.plumbing;
      case 'hvac':
        return PlanDiscipline.hvac;
      case 'sitecivil':
      case 'site_civil':
        return PlanDiscipline.siteCivil;
      case 'other':
        return PlanDiscipline.other;
      default:
        return PlanDiscipline.other;
    }
  }

  @override
  String toString() {
    return name;
  }
}
