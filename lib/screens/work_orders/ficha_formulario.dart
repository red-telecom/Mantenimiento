import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

String etiquetaDe(Map c) =>
    [c['texto'], if (c['obligatorio'] == true) 'obligatorio'].join(' · ');

/// Un controlador por cada dato que se escribe a mano.
Map<String, TextEditingController> controladoresDe(
        List<Map> campos, Map respuestas) =>
    {
      for (final c in campos)
        if (c['clase'] == 'numero' || c['clase'] == 'texto')
          c['clave'] as String: TextEditingController(
              text: switch (respuestas[c['clave']]) {
            final num n => '$n'.replaceAll('.', ','),
            final Object? x => '${x ?? ''}',
          }),
    };

/// Lo escrito, o lo elegido si el dato no se escribe. Un número mal escrito da nulo.
Object? valorEscrito(Map c, TextEditingController? texto, Object? elegido) {
  final t = texto?.text.trim();
  if (t == null) return elegido;
  if (t.isEmpty) return null;
  return c['clase'] == 'numero' ? num.tryParse(t.replaceAll(',', '.')) : t;
}

/// Lee todos los datos. Devuelve el nombre del número mal escrito, si lo hay.
(Fila, String?) leerDatos(List<Map> campos,
    Map<String, TextEditingController> textos, Map respuestas) {
  final datos = <String, dynamic>{};
  for (final c in campos) {
    final clave = c['clave'] as String;
    final v = valorEscrito(c, textos[clave], respuestas[clave]);
    if (v == null && (textos[clave]?.text.trim() ?? '').isNotEmpty) {
      return (datos, c['texto'] as String);
    }
    if (v != null) datos[clave] = v;
  }
  return (datos, null);
}

/// Campo para un número, un texto, una opción o un sí o no.
Widget campoDato(Map c, TextEditingController? texto, Object? valor,
    ValueChanged<Object?> cambiar, VoidCallback alEscribir) {
  final etiqueta = etiquetaDe(c);
  return switch (c['clase']) {
    'numero' => StackedField(
        label: [etiqueta, if (limitesDe(c) case final String l) l].join(' · '),
        child: TextField(
          controller: texto,
          keyboardType: const TextInputType.numberWithOptions(
              decimal: true, signed: true),
          decoration: InputDecoration(
            suffixText: c['unidad'] as String?,
            helperText: fueraDeLimites(c, valorEscrito(c, texto, valor))
                ? 'Fuera de límites. Se guardará y quedará señalada.'
                : null,
            helperStyle: const TextStyle(color: AppColors.error),
          ),
          onChanged: (_) => alEscribir(),
        )),
    'opcion' => desplegable(etiqueta, valor as String?, {
        null: 'Sin elegir',
        for (final o in (c['opciones'] as List).cast<String>()) o: o,
      }, cambiar),
    'si_no' => StackedField(
        label: etiqueta,
        child: Wrap(spacing: 8, children: [
          for (final (v, t) in const [(true, 'Sí'), (false, 'No')])
            ChoiceChip(
                label: Text(t),
                selected: valor == v,
                onSelected: (_) => cambiar(v)),
        ])),
    _ => StackedField(
        label: etiqueta,
        child: TextField(controller: texto, maxLines: 3, minLines: 1)),
  };
}

/// Formulario para rellenar la ficha [f] de una orden. [foto] guarda una imagen y devuelve su clave.
Future<void> rellenarFicha(
  BuildContext context,
  Fila f, {
  required Future<void> Function(Fila datos) guardar,
  required Future<String> Function(Uint8List) foto,
  required Future<void> Function() luego,
  // En campo, para rescatar la foto si Android cierra la aplicación con la cámara abierta.
  Future<XFile?> Function(Future<XFile?> Function())? camara,
  // Corrección de oficina (MR-034): se entrega siempre y pide el motivo.
  bool corrige = false,
}) async {
  final campos = (f['campos'] as List).cast<Map>();
  final respuestas = Map<String, dynamic>.of((f['respuestas'] as Map).cast());
  final textos = controladoresDe(campos, respuestas);
  var entregar = corrige;
  final motivo = TextEditingController();
  String? avisoFoto;

  Object? valor(Map c) =>
      valorEscrito(c, textos[c['clave']], respuestas[c['clave']]);

  Future<void> anadirFoto(
      String clave, ImageSource origen, StateSetter refrescar) async {
    avisoFoto = null;
    try {
      Future<XFile?> tomar() => ImagePicker()
          .pickImage(source: origen, maxWidth: 2048, imageQuality: 75);
      final x = await (camara == null ? tomar() : camara(tomar));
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
    final etiqueta = etiquetaDe(c);
    final fotos = respuestas[clave] is List ? respuestas[clave] as List : const [];
    return switch (c['clase']) {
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
      _ => campoDato(c, textos[clave], respuestas[clave],
          (v) => refrescar(() => respuestas[clave] = v),
          () => refrescar(() {})),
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
      if (corrige)
        StackedField(
            label: 'Motivo de la corrección',
            child: TextField(controller: motivo, maxLines: 2))
      else
        SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Entregar'),
        subtitle: const Text('Una vez entregada ya no se puede cambiar.'),
        value: entregar,
        onChanged: (v) => refrescar(() => entregar = v),
      ),
    ],
    enviar: () async {
      final (datos, mal) = leerDatos(campos, textos, respuestas);
      if (mal != null) return '«$mal» tiene que ser un número.';
      final falta = entregar ? datoQueFalta(campos, datos) : null;
      if (falta != null) return 'Falta «$falta».';
      if (corrige && oNulo(motivo) == null) return 'Indica el motivo.';
      await guardar({
        'ficha': f['id'],
        'respuestas': datos,
        'entregar': entregar,
        'visto': f['guardada_en'],
        if (corrige) 'motivo': motivo.text.trim(),
      });
      return null;
    },
    luego: luego,
  );
}
