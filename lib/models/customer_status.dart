import 'package:flutter/material.dart';
import '../theme/theme.dart';

enum CustomerStatus {
  lead,
  active,
  dormant,
  lost,
  internal;

  String get displayName {
    switch (this) {
      case CustomerStatus.lead:
        return 'Cliente potencial';
      case CustomerStatus.active:
        return 'Activo';
      case CustomerStatus.dormant:
        return 'Inactivo';
      case CustomerStatus.lost:
        return 'Perdido';
      case CustomerStatus.internal:
        return 'Interno';
    }
  }

  String get description {
    switch (this) {
      case CustomerStatus.lead:
        return 'Posible cliente, aún sin oferta';
      case CustomerStatus.active:
        return 'Cliente activo con proyectos recientes';
      case CustomerStatus.dormant:
        return 'Sin actividad en más de 90 días';
      case CustomerStatus.lost:
        return 'Se fue a la competencia o rechazó los servicios';
      case CustomerStatus.internal:
        return 'Cliente interno o de pruebas';
    }
  }

  Color get color {
    switch (this) {
      case CustomerStatus.lead:
        return AppColors.info;
      case CustomerStatus.active:
        return AppColors.success;
      case CustomerStatus.dormant:
        return AppColors.warning;
      case CustomerStatus.lost:
        return AppColors.error;
      case CustomerStatus.internal:
        return AppColors.textTertiary;
    }
  }

  IconData get icon {
    switch (this) {
      case CustomerStatus.lead:
        return Icons.person_add;
      case CustomerStatus.active:
        return Icons.check_circle;
      case CustomerStatus.dormant:
        return Icons.schedule;
      case CustomerStatus.lost:
        return Icons.cancel;
      case CustomerStatus.internal:
        return Icons.settings;
    }
  }

  static CustomerStatus fromString(String status) {
    switch (status.toLowerCase()) {
      case 'lead':
        return CustomerStatus.lead;
      case 'active':
        return CustomerStatus.active;
      case 'dormant':
        return CustomerStatus.dormant;
      case 'lost':
        return CustomerStatus.lost;
      case 'internal':
        return CustomerStatus.internal;
      default:
        return CustomerStatus.active; // Default to active for unknown statuses
    }
  }
}
