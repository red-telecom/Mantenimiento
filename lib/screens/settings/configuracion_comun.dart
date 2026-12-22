import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/user_facing_error.dart';

// Piezas compartidas por las pantallas de zonas y de SLA.

String fechaIso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String fechaCorta(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

Future<DateTime?> pedirFecha(BuildContext context, DateTime inicial) =>
    showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

/// Mensaje para un rechazo de la base de datos. Los de reglas propias ya vienen redactados en castellano.
String mensajeDeRechazo(Object error, String accion) {
  if (error is! PostgrestException) {
    return UserFacingError.uiMessage(error, action: accion);
  }
  return switch (error.code) {
    '23505' => 'Ya existe uno igual.',
    '23503' => 'Está en uso y no se puede eliminar. Puedes desactivarlo.',
    '23P01' => 'Se solapa con otro que ya existe.',
    '23514' when !error.message.contains('violates') => error.message,
    '23514' => 'Algún dato no es válido. Revisa las fechas y los horarios.',
    '42501' => 'No tienes permiso para cambiar esta configuración.',
    _ => UserFacingError.uiMessage(error, action: accion),
  };
}

/// Ejecuta un cambio, recarga y explica el rechazo si lo hay. Devuelve si se ha guardado.
Future<bool> aplicarCambio(
  BuildContext context,
  Future<void> Function() cambio,
  String accion, {
  required Future<void> Function() luego,
}) async {
  final avisos = ScaffoldMessenger.of(context);
  try {
    await cambio();
    await luego();
    return true;
  } catch (e) {
    avisos.showSnackBar(SnackBar(content: Text(mensajeDeRechazo(e, accion))));
    return false;
  }
}

Future<bool> confirmarBorrado(BuildContext context, String nombre) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Eliminar'),
        content: Text('¿Eliminar «$nombre»?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Eliminar')),
        ],
      ),
    ) ??
    false;
