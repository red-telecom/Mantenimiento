import 'package:flutter/material.dart';

import '../../services/campo/cola_campo.dart';

/// Antes de cerrar sesión con cambios sin enviar, se avisa. Devuelve si se sigue adelante.
Future<bool> confirmarSalida(BuildContext context, {ColaCampo? cola}) async {
  final n = (cola ?? ColaCampo.instance).pendientes;
  if (n == 0) return true;
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Hay cambios sin enviar'),
          content: Text(
              'Cambios por enviar: $n. Se quedan guardados en este dispositivo y se envían cuando vuelvas a entrar con tu cuenta.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Cerrar sesión')),
          ],
        ),
      ) ??
      false;
}
