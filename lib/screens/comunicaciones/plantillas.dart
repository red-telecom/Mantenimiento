import 'package:flutter/material.dart';

import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

/// Respuestas preparadas. Devuelve el texto elegido, que siempre se puede cambiar antes de enviarlo.
Future<String?> elegirPlantilla(
    BuildContext context, ComunicacionService servicio) async {
  var filas = const <Fila>[];
  Future<void> leer() async => filas = await servicio.plantillas();
  if (!await aplicarCambio(context, leer, 'cargar las plantillas',
          luego: () async {}) ||
      !context.mounted) {
    return null;
  }
  return showDialog<String>(
    context: context,
    builder: (dialogo) => StatefulBuilder(builder: (dialogo, refrescar) {
      Future<void> alGuardar() async {
        await leer();
        if (dialogo.mounted) refrescar(() {});
      }

      return AlertDialog(
        title: const Text('Plantillas'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (filas.isEmpty)
                const Text('Todavía no hay plantillas. Crea la primera.'),
              for (final p in filas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(p['nombre'] as String),
                  subtitle: Text(p['texto'] as String,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(dialogo, p['texto'] as String),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        tooltip: 'Editar la plantilla',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () =>
                            _editar(dialogo, servicio, p, alGuardar)),
                    IconButton(
                        tooltip: 'Eliminar la plantilla',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final nombre = p['nombre'] as String;
                          if (await confirmarBorrado(dialogo, nombre) &&
                              dialogo.mounted) {
                            await aplicarCambio(
                                dialogo,
                                () => servicio.guardarPlantilla(
                                    p['id'] as String, nombre, null),
                                'eliminar la plantilla',
                                luego: alGuardar);
                          }
                        }),
                  ]),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => _editar(dialogo, servicio, null, alGuardar),
              child: const Text('Nueva plantilla')),
          TextButton(
              onPressed: () => Navigator.pop(dialogo),
              child: const Text('Cerrar')),
        ],
      );
    }),
  );
}

Future<void> _editar(BuildContext context, ComunicacionService servicio,
    Fila? plantilla, Future<void> Function() luego) {
  final nombre = TextEditingController(text: plantilla?['nombre'] as String?);
  final texto = TextEditingController(text: plantilla?['texto'] as String?);
  return mostrarFormulario(
    context,
    icono: Icons.short_text,
    titulo: plantilla == null ? 'Nueva plantilla' : 'Editar plantilla',
    boton: 'Guardar',
    campos: (_, __) => [
      StackedField(
          label: 'Nombre',
          child: TextField(controller: nombre, maxLength: 80)),
      StackedField(
          label: 'Texto',
          child: TextField(
              controller: texto, minLines: 3, maxLines: 8, maxLength: 2000)),
    ],
    enviar: () async {
      if (oNulo(nombre) == null || oNulo(texto) == null) {
        return 'Indica el nombre y el texto.';
      }
      await servicio.guardarPlantilla(
          plantilla?['id'] as String?, nombre.text, texto.text);
      return null;
    },
    luego: luego,
  );
}
