import 'package:flutter/material.dart';
import '../theme/theme.dart';

enum TimeEntryStatus {
  draft,
  submitted,
  approved,
  rejected;

  String get displayName {
    switch (this) {
      case TimeEntryStatus.draft:
        return 'Borrador';
      case TimeEntryStatus.submitted:
        return 'Enviado';
      case TimeEntryStatus.approved:
        return 'Aprobado';
      case TimeEntryStatus.rejected:
        return 'Rechazado';
    }
  }

  Color get color {
    switch (this) {
      case TimeEntryStatus.draft:
        return AppColors.textTertiary;
      case TimeEntryStatus.submitted:
        return AppColors.warning;
      case TimeEntryStatus.approved:
        return AppColors.success;
      case TimeEntryStatus.rejected:
        return AppColors.error;
    }
  }

  String toJson() => name;

  static TimeEntryStatus fromString(String value) {
    return TimeEntryStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => TimeEntryStatus.draft,
    );
  }
}
