import 'package:flutter/material.dart';
import '../theme/theme.dart';
import 'project.dart';

/// Centralized color and icon mapping for [ProjectStatus].
///
/// Every widget that needs to render a status color/icon should use this
/// instead of maintaining its own switch statement.
class ProjectStatusTheme {
  ProjectStatusTheme._();

  /// Primary color for the status (used for dots, text, icons).
  static Color color(ProjectStatus status) {
    switch (status) {
      case ProjectStatus.planned:
        return AppColors.messageAccent;
      case ProjectStatus.active:
        return AppColors.success;
      case ProjectStatus.onHold:
        return AppColors.warningDark;
      case ProjectStatus.complete:
        return AppColors.financialAccent;
      case ProjectStatus.canceled:
        return AppColors.error;
    }
  }

  /// Darker shade for filled badges.
  static Color colorDark(ProjectStatus status) {
    switch (status) {
      case ProjectStatus.planned:
        return AppColors.messageAccentDark;
      case ProjectStatus.active:
        return AppColors.successDark;
      case ProjectStatus.onHold:
        return const Color(0xFF92400E);
      case ProjectStatus.complete:
        return const Color(0xFF0E7490);
      case ProjectStatus.canceled:
        return AppColors.errorDark;
    }
  }

  /// Light background tint for badge backgrounds.
  static Color colorLight(ProjectStatus status) {
    switch (status) {
      case ProjectStatus.planned:
        return AppColors.messageAccentLight;
      case ProjectStatus.active:
        return AppColors.successLight;
      case ProjectStatus.onHold:
        return AppColors.warningLight;
      case ProjectStatus.complete:
        return AppColors.financialAccentLight;
      case ProjectStatus.canceled:
        return AppColors.errorLight;
    }
  }

  /// Icon for the status.
  static IconData icon(ProjectStatus status) {
    switch (status) {
      case ProjectStatus.planned:
        return Icons.event_available_outlined;
      case ProjectStatus.active:
        return Icons.play_circle_outline;
      case ProjectStatus.onHold:
        return Icons.pause_circle_outline;
      case ProjectStatus.complete:
        return Icons.check_circle_outline;
      case ProjectStatus.canceled:
        return Icons.cancel_outlined;
    }
  }
}
