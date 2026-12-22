import 'package:flutter/material.dart';
import '../theme/theme.dart';

enum JobType {
  smallRepairs,
  majorRepairs,
  newConstruction,
  renovation,
  maintenance,
  emergency;

  String get displayName {
    switch (this) {
      case JobType.smallRepairs:
        return 'Reparación';
      case JobType.majorRepairs:
        return 'Reparación mayor';
      case JobType.newConstruction:
        return 'Despliegue';
      case JobType.renovation:
        return 'Modificación de red';
      case JobType.maintenance:
        return 'Mantenimiento';
      case JobType.emergency:
        return 'Urgencia';
    }
  }

  Color get color {
    switch (this) {
      case JobType.smallRepairs:
        return AppColors.info;
      case JobType.majorRepairs:
        return AppColors.warning;
      case JobType.newConstruction:
        return AppColors.success;
      case JobType.renovation:
        return AppColors.messageAccent;
      case JobType.maintenance:
        return AppColors.financialAccent;
      case JobType.emergency:
        return AppColors.error;
    }
  }

  IconData get icon {
    switch (this) {
      case JobType.smallRepairs:
        return Icons.build;
      case JobType.majorRepairs:
        return Icons.construction;
      case JobType.newConstruction:
        return Icons.cable;
      case JobType.renovation:
        return Icons.alt_route;
      case JobType.maintenance:
        return Icons.settings;
      case JobType.emergency:
        return Icons.warning;
    }
  }

  static JobType fromString(String value) {
    switch (value.toLowerCase()) {
      case 'smallrepairs':
      case 'small_repairs':
        return JobType.smallRepairs;
      case 'majorrepairs':
      case 'major_repairs':
        return JobType.majorRepairs;
      case 'newconstruction':
      case 'new_construction':
        return JobType.newConstruction;
      case 'renovation':
        return JobType.renovation;
      case 'maintenance':
        return JobType.maintenance;
      case 'emergency':
        return JobType.emergency;
      default:
        throw ArgumentError('Tipo de trabajo no válido: $value');
    }
  }

  String toJson() {
    return name;
  }
}
