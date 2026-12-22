import 'package:flutter/material.dart';

import '../../utils/user_facing_error.dart';

class EntityArchiveActions {
  const EntityArchiveActions._();

  static Future<void> toggle({
    required BuildContext context,
    required String entityLabel,
    required bool isActive,
    required Future<void> Function() archive,
    required Future<void> Function() restore,
    Future<void> Function()? afterToggle,
    bool confirm = false,
    String? errorAction,
  }) async {
    if (confirm) {
      final confirmed = await _confirmToggle(
        context: context,
        entityLabel: entityLabel,
        isActive: isActive,
      );
      if (confirmed != true) return;
    }

    try {
      if (isActive) {
        await archive();
      } else {
        await restore();
      }

      if (afterToggle != null) {
        await afterToggle();
      }

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage(entityLabel, isActive))),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            UserFacingError.uiMessage(
              error,
              action: errorAction ?? 'actualizar $entityLabel',
            ),
          ),
        ),
      );
    }
  }

  static String successMessage(String entityLabel, bool isActive) {
    final title = _capitalize(entityLabel);
    return isActive ? '$title archivado' : '$title restaurado';
  }

  static Future<bool?> _confirmToggle({
    required BuildContext context,
    required String entityLabel,
    required bool isActive,
  }) {
    final title = _capitalize(entityLabel);
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isActive ? 'Archivar $title' : 'Restaurar $title'),
        content: Text(
          isActive
              ? '¿Archivar este $entityLabel? Podrás restaurarlo más adelante.'
              : '¿Restaurar este $entityLabel para que vuelva a estar activo?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: isActive
                  ? Theme.of(dialogContext).colorScheme.error
                  : Theme.of(dialogContext).colorScheme.primary,
            ),
            child: Text(isActive ? 'Archivar' : 'Restaurar'),
          ),
        ],
      ),
    );
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}
