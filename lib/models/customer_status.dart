import 'package:flutter/material.dart';
import '../theme/theme.dart';

enum CustomerStatus {
  active,
  dormant,
  internal;

  String get displayName {
    switch (this) {
      case CustomerStatus.active:
        return 'Activo';
      case CustomerStatus.dormant:
        return 'Inactivo';
      case CustomerStatus.internal:
        return 'Interno';
    }
  }

  String get description {
    switch (this) {
      case CustomerStatus.active:
        return 'Cliente activo con proyectos recientes';
      case CustomerStatus.dormant:
        return 'Sin actividad en más de 90 días';
      case CustomerStatus.internal:
        return 'Cliente interno o de pruebas';
    }
  }

  Color get color {
    switch (this) {
      case CustomerStatus.active:
        return AppColors.success;
      case CustomerStatus.dormant:
        return AppColors.warning;
      case CustomerStatus.internal:
        return AppColors.textTertiary;
    }
  }

  IconData get icon {
    switch (this) {
      case CustomerStatus.active:
        return Icons.check_circle;
      case CustomerStatus.dormant:
        return Icons.schedule;
      case CustomerStatus.internal:
        return Icons.settings;
    }
  }

  static CustomerStatus fromString(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return CustomerStatus.active;
      case 'dormant':
      case 'lost': // valor heredado
        return CustomerStatus.dormant;
      case 'internal':
        return CustomerStatus.internal;
      default:
        return CustomerStatus.active; // Default to active for unknown statuses
    }
  }
}
