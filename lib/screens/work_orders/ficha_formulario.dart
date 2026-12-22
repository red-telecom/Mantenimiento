import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

/// Formulario para rellenar la ficha [f] de una orden. [foto] guarda una imagen y devuelve su clave.
Future<void> rellenarFicha(
  BuildContext context,
  Fila f, {
  required Future<void> Function(Fila datos) guardar,
  required Future<String> Function(Uint8List) foto,
  required Future<void> Function() luego,
}) async {
  final campos = (f['campos'] as List).cast<Map>();
  final respuestas = Map<String, dynamic>.of((f['respuestas'] as Map).cast());
  final textos = {
    for (final c in campos)
      if (c['clase'] == 'numero' || c['clase'] == 'texto')
        c['clave'] as String: TextEditingController(
            text: switch (respuestas[c['clave']]) {
          final num n => '$n'.replaceAll('.', ','),
          final Object? x => '${x ?? ''}',
        }),
  };
  var entregar = false;
  String? avisoFoto;

  Object? valor(Map c) {
    final t = textos[c['clave']]?.text.trim();
    if (t == null) return respuestas[c['clave']];
    if (t.isEmpty) return null;
    return c['clase'] == 'numero' ? num.tryParse(t.replaceAll(',', '.')) : t;
  }

  Future<void> anadirFoto(
      String clave, ImageSource origen, StateSetter refrescar) async {
    avisoFoto = null;
    try {
      final x = await ImagePicker()
          .pickImage(source: origen, maxWidth: 2048, imageQuality: 75);
      if (x == null) return;
      final id = await foto(await x.readAsBytes());
      respuestas[clave] = [...(respuestas[clave] as List? ?? const []), id];
    } catch (e) {
      avisoFoto = mensajeDeRechazo(e, 'guardar la foto');
    }
    refrescar(() {});
  }

  Widget dato(Map c, StateSetter refrescar) {
    final clave = c['clave'] as String;
    final etiqueta = [
      c['texto'],
      if (c['obligatorio'] == true) 'obligatorio',
    ].join(' · ');
    final fotos = respuestas[clave] is List ? respuestas[clave] as List : const [];
    return switch (c['clase']) {
      'numero' => StackedField(
          label: [etiqueta, if (limitesDe(c) case final String l) l].join(' · '),
          child: TextField(
            controller: textos[clave],
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            decoration: InputDecoration(
              suffixText: c['unidad'] as String?,
              helperText: fueraDeLimites(c, valor(c))
                  ? 'Fuera de límites. Se guardará y quedará señalada.'
                  : null,
              helperStyle: const TextStyle(color: AppColors.error),
            ),
            onChanged: (_) => refrescar(() {}),
          )),
      'opcion' => desplegable(etiqueta, respuestas[clave] as String?, {
          null: 'Sin elegir',
          for (final o in (c['opciones'] as List).cast<String>()) o: o,
        }, (v) => refrescar(() => respuestas[clave] = v)),
      'si_no' => StackedField(
          label: etiqueta,
          child: Wrap(spacing: 8, children: [
            for (final (v, t) in const [(true, 'Sí'), (false, 'No')])
              ChoiceChip(
                  label: Text(t),
                  selected: respuestas[clave] == v,
                  onSelected: (_) => refrescar(() => respuestas[clave] = v)),
          ])),
      'foto' => StackedField(
          label: etiqueta,
          child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Foto'),
                    onPressed: () =>
                        anadirFoto(clave, ImageSource.camera, refrescar)),
                OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Galería'),
                    onPressed: () =>
                        anadirFoto(clave, ImageSource.gallery, refrescar)),
                for (final (i, id) in fotos.indexed)
                  InputChip(
                      label: Text('Foto ${i + 1}'),
                      deleteButtonTooltipMessage: 'Quitar de la ficha',
                      onDeleted: () => refrescar(() => respuestas[clave] = [
                            for (final x in fotos)
                              if (x != id) x
                          ])),
              ])),
      _ => StackedField(
          label: etiqueta,
          child: TextField(controller: textos[clave], maxLines: 3, minLines: 1)),
    };
  }

  await mostrarFormulario(
    context,
    icono: Icons.fact_check_outlined,
    titulo: f['nombre'] as String,
    boton: 'Guardar',
    campos: (_, refrescar) => [
      if (f['motivo_devolucion'] != null)
        Text('Devuelta: ${f['motivo_devolucion']}',
            style: const TextStyle(color: AppColors.error)),
      for (final c in campos) dato(c, refrescar),
      if (avisoFoto != null)
        Semantics(
            liveRegion: true,
            child: Text(avisoFoto!,
                style: const TextStyle(color: AppColors.error))),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Entregar'),
        subtitle: const Text('Una vez entregada ya no se puede cambiar.'),
        value: entregar,
        onChanged: (v) => refrescar(() => entregar = v),
      ),
    ],
    enviar: () async {
      final datos = <String, dynamic>{};
      for (final c in campos) {
        final v = valor(c);
        if (v == null && (textos[c['clave']]?.text.trim() ?? '').isNotEmpty) {
          return '«${c['texto']}» tiene que ser un número.';
        }
        if (v != null) datos[c['clave'] as String] = v;
      }
      final falta = entregar ? datoQueFalta(campos, datos) : null;
      if (falta != null) return 'Falta «$falta».';
      await guardar({
        'ficha': f['id'],
        'respuestas': datos,
        'entregar': entregar,
        'visto': f['guardada_en'],
      });
      return null;
    },
    luego: luego,
  );
}
