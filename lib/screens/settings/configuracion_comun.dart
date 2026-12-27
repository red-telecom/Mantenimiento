import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/supabase/zona_service.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/common/form_popup_footer.dart';
import '../../widgets/common/form_popup_scaffold.dart';
import '../../widgets/forms/stacked_field.dart';

// Piezas compartidas por las pantallas de zonas, SLA, incidencias y órdenes.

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
    '42501' => 'No tienes permiso para hacer este cambio.',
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

/// Si se ha usado el formulario, para no cerrarlo sin preguntar. Se calcula al intentar cerrar.
class _Cambiado implements ValueListenable<bool> {
  final cuerpo = GlobalKey();
  bool tocado = false;
  String? inicial;

  String get escrito {
    final textos = <String>[];
    void mira(Element e) {
      final w = e.widget;
      if (w is EditableText) textos.add(w.controller.text);
      e.visitChildren(mira);
    }

    cuerpo.currentContext?.visitChildElements(mira);
    return textos.join('\u0000');
  }

  // shortcut: un cambio hecho solo con un lector de pantalla en una casilla o lista no cuenta; si ocurre, avisar desde cada control.
  @override
  bool get value => tocado || (inicial != null && escrito != inicial);

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// Ventana de formulario. [enviar] devuelve un aviso si algo no es válido, o nulo si se ha guardado.
Future<void> mostrarFormulario(
  BuildContext context, {
  required IconData icono,
  required String titulo,
  required String boton,
  required List<Widget> Function(BuildContext, StateSetter) campos,
  required Future<String?> Function() enviar,
  required Future<void> Function() luego,
}) {
  String? aviso;
  var ocupado = false;
  final cambiado = _Cambiado();
  Offset? pulsado;
  // La ventana ya está construida al acabar el siguiente fotograma.
  WidgetsBinding.instance
      .addPostFrameCallback((_) => cambiado.inicial = cambiado.escrito);
  return showFormPopup<void>(
    context,
    icon: icono,
    title: titulo,
    width: 520,
    dirty: cambiado,
    builder: (contexto, desplazamiento) => StatefulBuilder(
      builder: (contexto, refrescar) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, tecla) {
                if (tecla.logicalKey == LogicalKeyboardKey.enter ||
                    tecla.logicalKey == LogicalKeyboardKey.space) {
                  cambiado.tocado = true;
                }
                return KeyEventResult.ignored;
              },
              // Tocar un control cuenta; desplazar la ventana, no.
              child: Listener(
                onPointerDown: (p) => pulsado = p.position,
                onPointerUp: (p) {
                  if (pulsado != null &&
                      (p.position - pulsado!).distance < kTouchSlop) {
                    cambiado.tocado = true;
                  }
                },
                child: SingleChildScrollView(
                  key: cambiado.cuerpo,
                  controller: desplazamiento,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in campos(contexto, refrescar))
                        Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: c),
                      if (aviso != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(aviso!,
                              style: TextStyle(
                                  color:
                                      Theme.of(contexto).colorScheme.error)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          FormPopupFooter(
            submitLabel: boton,
            busy: ocupado,
            onSubmit: () async {
              refrescar(() {
                aviso = null;
                ocupado = true;
              });
              final ruta = ModalRoute.of(contexto)!;
              final navegador = Navigator.of(contexto);
              String? resultado;
              try {
                resultado = await enviar();
              } catch (e) {
                resultado = mensajeDeRechazo(e, 'guardar los cambios');
              }
              if (resultado == null) {
                // Aunque se cerrara mientras se enviaba, hay que enseñar lo guardado.
                // Puede estar encima «¿Descartar los cambios?»: se cierra hasta el formulario, no solo lo de arriba.
                if (ruta.isActive) {
                  navegador.popUntil((r) => r == ruta);
                  navegador.pop();
                }
                await luego();
              } else if (contexto.mounted) {
                refrescar(() {
                  aviso = resultado;
                  ocupado = false;
                });
              }
            },
          ),
        ],
      ),
    ),
  );
}

/// Título de pantalla: en estrecho pasa a dos líneas en vez de cortarse con puntos suspensivos.
class TituloPantalla extends StatelessWidget {
  const TituloPantalla(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width >= 600
      ? Text(texto)
      : Text(texto,
          maxLines: 2,
          softWrap: true,
          style: const TextStyle(fontSize: 17, height: 1.15));
}

Widget desplegable(String etiqueta, String? valor, Map<String?, String> opciones,
        ValueChanged<String?> alCambiar) =>
    StackedField(
      label: etiqueta,
      child: DropdownButtonFormField<String?>(
        initialValue: valor,
        isExpanded: true,
        items: [
          for (final o in opciones.entries)
            DropdownMenuItem(value: o.key, child: Text(o.value)),
          if (!opciones.containsKey(valor))
            DropdownMenuItem(value: valor, child: const Text('No disponible')),
        ],
        onChanged: alCambiar,
      ),
    );

/// Casillas para elegir varias opciones. Cambia [elegidas] directamente.
Widget elegirVarias(Map<String?, String> opciones, Set<String> elegidas,
        StateSetter refrescar) =>
    Wrap(spacing: 8, runSpacing: 4, children: [
      for (final o in opciones.entries)
        FilterChip(
          label: Text(o.value.trim()),
          selected: elegidas.contains(o.key),
          onSelected: (v) => refrescar(
              () => v ? elegidas.add(o.key!) : elegidas.remove(o.key)),
        ),
    ]);

Widget botonFecha(BuildContext contexto, String etiqueta, DateTime fecha,
        ValueChanged<DateTime> alCambiar) =>
    StackedField(
      label: etiqueta,
      child: OutlinedButton.icon(
        icon: const Icon(Icons.event_outlined),
        label: Text(fechaCorta(fecha)),
        onPressed: () async {
          final f = await pedirFecha(contexto, fecha);
          if (f != null) alCambiar(f);
        },
      ),
    );

Map<String?, String> opcionesArbol(List<Fila> filas, String vacio) => {
      null: vacio,
      for (final n in enArbol(filas))
        n.fila['id'] as String:
            '${'   ' * n.profundidad}${n.fila['nombre']}',
    };

/// Cuerpo de una pantalla que carga datos: sin empresa, con error, cargando o con su contenido.
Widget cuerpoCargado({
  required bool hayEmpresa,
  required Object? error,
  required bool cargado,
  required String accion,
  required VoidCallback reintentar,
  required Widget Function() cuerpo,
}) {
  if (!hayEmpresa) {
    return const Center(
        child: Text('No se ha encontrado ningún espacio de trabajo'));
  }
  if (error is PostgrestException && error.code == '42501') {
    return const Center(child: Text('No tienes permiso para ver esta pantalla.'));
  }
  if (error != null) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(UserFacingError.uiMessage(error, action: accion)),
        const SizedBox(height: 12),
        FilledButton(onPressed: reintentar, child: const Text('Reintentar')),
      ]),
    );
  }
  return cargado ? cuerpo() : const Center(child: CircularProgressIndicator());
}

Widget listaConAcciones(List<Fila> filas, Widget Function(Fila) fila, String vacio,
        List<Widget> acciones) =>
    ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (acciones.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(spacing: 8, runSpacing: 8, children: acciones),
          ),
        if (filas.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(vacio, textAlign: TextAlign.center),
          ),
        for (final f in filas) fila(f),
      ],
    );

String fechaHora(DateTime d) => DateFormat('dd/MM/yyyy HH:mm').format(d);

Widget botonFechaHora(BuildContext contexto, String etiqueta, DateTime? fecha,
        ValueChanged<DateTime> alCambiar) =>
    StackedField(
      label: etiqueta,
      child: OutlinedButton.icon(
        icon: const Icon(Icons.schedule_outlined),
        label: Text(fecha == null ? 'Sin fecha' : fechaHora(fecha)),
        onPressed: () async {
          final inicial = fecha ?? DateTime.now();
          final dia = await pedirFecha(contexto, inicial);
          if (dia == null || !contexto.mounted) return;
          final hora = await showTimePicker(
              context: contexto, initialTime: TimeOfDay.fromDateTime(inicial));
          if (hora == null) return;
          alCambiar(
              DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute));
        },
      ),
    );

/// Pide un texto. Nulo si se cancela.
Future<String?> pedirTexto(BuildContext context, String titulo, String etiqueta,
    {String boton = 'Aceptar'}) async {
  final texto = TextEditingController();
  String? resultado;
  await mostrarFormulario(
    context,
    icono: Icons.edit_note_outlined,
    titulo: titulo,
    boton: boton,
    campos: (_, __) => [
      StackedField(
          label: etiqueta,
          child: TextField(controller: texto, autofocus: true, maxLines: 3)),
    ],
    enviar: () async {
      if (texto.text.trim().isEmpty) return 'Escribe algo antes de seguir.';
      resultado = texto.text.trim();
      return null;
    },
    luego: () async {},
  );
  return resultado;
}

/// Texto de un campo, o nulo si está vacío.
String? oNulo(TextEditingController c) =>
    c.text.trim().isEmpty ? null : c.text.trim();

/// Búsqueda y filtros de cada lista, para encontrarlos igual al volver de una ficha. Solo en memoria.
final _memoriaDeListas = <String, Map<String, Object?>>{};

/// Lo de [lista] para esta persona y empresa; nadie ve lo que escribió otra.
Map<String, Object?> memoriaDeLista(String lista, String? usuario, String? empresa) =>
    _memoriaDeListas.putIfAbsent('$usuario|$empresa|$lista', () => {});
