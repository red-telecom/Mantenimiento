import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart';

/// Lista editable de datos por rellenar: la usan las fichas técnicas y los tipos de infraestructura.
List<Widget> editorDatos(BuildContext context, List<Fila> datos, StateSetter refrescar,
        {bool fotos = true}) =>
    [
    for (final (i, c) in datos.indexed)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(c['texto'] as String),
        subtitle: Text([
          clasesDato[c['clase']]!,
          if (limitesDe(c) case final String l) l,
          if (c['obligatorio'] != true) 'opcional',
        ].join(' · ')),
        onTap: () => _editarDato(context, c, (n) => refrescar(() => datos[i] = n),
            fotos: fotos),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (i > 0)
            IconButton(
                tooltip: 'Subir',
                icon: const Icon(Icons.arrow_upward),
                onPressed: () => refrescar(
                    () => datos.insert(i - 1, datos.removeAt(i)))),
          IconButton(
              tooltip: 'Quitar',
              icon: const Icon(Icons.close),
              onPressed: () => refrescar(() => datos.removeAt(i))),
        ]),
      ),
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Añadir dato'),
          onPressed: () =>
              _editarDato(context, null, (n) => refrescar(() => datos.add(n)),
                fotos: fotos)),
    ),
    ];

Future<void> _editarDato(BuildContext context, Map? c, ValueChanged<Fila> guardar,
    {required bool fotos}) async {
  String numero(String clave) =>
      '${c?[clave] ?? ''}'.replaceAll('.', ',');
  final texto = TextEditingController(text: c?['texto'] as String?);
  final unidad = TextEditingController(text: c?['unidad'] as String?);
  final minimo = TextEditingController(text: numero('minimo'));
  final maximo = TextEditingController(text: numero('maximo'));
  final opciones = TextEditingController(
      text: (c?['opciones'] as List?)?.join('\n') ?? '');
  var clase = c?['clase'] as String? ?? 'numero';
  var obligatorio = c?['obligatorio'] as bool? ?? true;
  Widget campo(String etiqueta, TextEditingController x, {int lineas = 1}) =>
      StackedField(
          label: etiqueta, child: TextField(controller: x, maxLines: lineas));
  await mostrarFormulario(
    context,
    icono: Icons.straighten_outlined,
    titulo: c == null ? 'Añadir dato' : 'Editar dato',
    boton: 'Aceptar',
    campos: (_, refrescar) => [
      campo('Qué hay que anotar', texto),
      desplegable('Tipo de dato', clase, {
        for (final x in clasesDato.entries)
          if (fotos || x.key != 'foto') x.key: x.value,
      },
          (v) => refrescar(() => clase = v!)),
      if (clase == 'numero') ...[
        campo('Unidad (dBm, m, ohmios…)', unidad),
        campo('Mínimo admisible', minimo),
        campo('Máximo admisible', maximo),
      ],
      if (clase == 'opcion')
        campo('Opciones, una por línea', opciones, lineas: 5),
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Obligatorio'),
          value: obligatorio,
          onChanged: (v) => refrescar(() => obligatorio = v)),
    ],
    enviar: () async {
      if (oNulo(texto) == null) return 'Escribe qué hay que anotar.';
      final lista = {
        for (final o in opciones.text.split('\n'))
          if (o.trim().isNotEmpty) o.trim()
      }.toList();
      if (clase == 'opcion' && lista.length < 2) {
        return 'Escribe al menos dos opciones.';
      }
      final limites = <num?>[];
      for (final x in [minimo, maximo]) {
        final t = oNulo(x)?.replaceAll(',', '.');
        final n = t == null ? null : num.tryParse(t);
        if (t != null && n == null) return 'Los límites tienen que ser números.';
        limites.add(n);
      }
      final [bajo, alto] = limites;
      if (bajo != null && alto != null && bajo > alto) {
        return 'El mínimo es mayor que el máximo.';
      }
      guardar({
        'clave': c?['clave'] ?? const Uuid().v4(),
        'texto': texto.text.trim(),
        'clase': clase,
        'obligatorio': obligatorio,
        if (clase == 'numero') ...{
          'unidad': oNulo(unidad),
          'minimo': bajo,
          'maximo': alto,
        },
        if (clase == 'opcion') 'opciones': lista,
      });
      return null;
    },
    luego: () async {},
  );
}
