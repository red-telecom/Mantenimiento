import 'package:flutter/material.dart';

Future<bool> showPrimaryContactPrompt(
  BuildContext context, {
  required String contactName,
  required String ownerLabel,
}) async {
  final shouldMakePrimary = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Marcar como contacto principal?'),
      content: Text(
        '$contactName se ha añadido correctamente.\n\n¿Quieres que sea el contacto principal de este $ownerLabel?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Ahora no'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Marcar como principal'),
        ),
      ],
    ),
  );

  return shouldMakePrimary ?? false;
}
