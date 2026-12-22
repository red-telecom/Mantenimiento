import 'package:flutter/material.dart';

import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/red_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';
import '../work_orders/ficha_formulario.dart';

/// Alta o cambio de un nodo, un tramo o un elemento de la red.
Future<void> editarActivo(
  BuildContext context, {
  required ZonaService tablas,
  required Catalogos catalogos,
  required Future<void> Function() luego,
  Fila? a,
}) async {
  final codigo = TextEditingController(text: a?['codigo'] as String?);
  final nombre = TextEditingController(text: a?['nombre'] as String?);
  final ubicacion = TextEditingController(text: a?['ubicacion'] as String?);
  final coordenadas = TextEditingController(
      text: a?['latitud'] == null ? '' : '${a!['latitud']}, ${a['longitud']}');
  final precision =
      TextEditingController(text: '${a?['precision_m'] ?? ''}');
  final trazado = TextEditingController(
      text: escribirTrazado(a?['trazado'], entre: '\n'));
  var cabecera = a?['cabecera'] as bool? ?? false;
  final notas = TextEditingController(text: a?['notas'] as String?);
  var clase = a?['clase'] as String? ?? 'nodo';
  var tipo = a?['tipo_id'] as String?;
  var zona = a?['zona_id'] as String?;
  var estado = a?['estado'] as String? ?? 'en_servicio';
  var superior = a?['superior_id'] as String?;
  var origen = a?['origen_id'] as String?;
  var destino = a?['destino_id'] as String?;
  final atributos = {...?(a?['atributos'] as Map?)};
  final textos = <String, TextEditingController>{};
  // Al cambiar de tipo aparecen sus datos y lo ya escrito se conserva.
  List<Map> definidos() {
    final campos = atributosDe(catalogos.tipos, tipo);
    controladoresDe(campos, atributos)
        .forEach((k, v) => textos.putIfAbsent(k, () => v));
    return campos;
  }

  Map<String?, String> elige(String vacio, Set<String> clases) => {
        null: vacio,
        for (final x in catalogos.activos)
          if (clases.contains(x['clase']) && x['id'] != a?['id'])
            x['id'] as String: '${x['codigo']} · ${x['nombre']}',
      };
  await mostrarFormulario(
    context,
    icono: Icons.hub_outlined,
    titulo: a == null ? 'Nueva infraestructura' : 'Editar infraestructura',
    boton: a == null ? 'Crear' : 'Guardar',
    campos: (_, refrescar) => [
      if (a == null)
        desplegable('Clase', clase, clasesActivo,
            (v) => refrescar(() => clase = v ?? clase)),
      StackedField(
          label: 'Código',
          child: TextField(controller: codigo, autofocus: true)),
      StackedField(label: 'Nombre', child: TextField(controller: nombre)),
      desplegable('Tipo', tipo,
          opcionesArbol(catalogos.tipos, 'Elige un tipo'),
          (v) => refrescar(() => tipo = v)),
      for (final c in definidos())
        KeyedSubtree(
          key: ValueKey(c['clave']),
          child: campoDato(
              c,
              textos[c['clave']],
              atributos[c['clave']],
              (v) => refrescar(() => atributos[c['clave']] = v),
              () => refrescar(() {})),
        ),
      desplegable('Zona', zona, opcionesArbol(catalogos.zonas, 'Sin indicar'),
          (v) => zona = v),
      desplegable(
          'Estado', estado, estadosActivo, (v) => estado = v ?? estado),
      if (clase == 'tramo') ...[
        desplegable('Nodo de origen', origen,
            elige('Sin indicar', {'nodo'}), (v) => origen = v),
        desplegable('Nodo de destino', destino,
            elige('Sin indicar', {'nodo'}), (v) => destino = v),
      ],
      if (clase == 'tramo')
        StackedField(
            label: 'Trazado: latitud y longitud, un punto por línea',
            child: TextField(controller: trazado, maxLines: 5)),
      if (clase == 'nodo')
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Es cabecera'),
          subtitle: const Text(
              'Por aquí entra el servicio. Sirve para saber qué se queda aislado si algo falla.'),
          value: cabecera,
          onChanged: (v) => refrescar(() => cabecera = v ?? false),
        ),
      if (clase == 'elemento')
        desplegable('Situado en', superior,
            elige('Sin indicar', {'nodo', 'tramo'}), (v) => superior = v),
      StackedField(
          label: 'Ubicación', child: TextField(controller: ubicacion)),
      StackedField(
          label: 'Coordenadas (latitud, longitud)',
          child: TextField(controller: coordenadas)),
      StackedField(
          label: 'Precisión de la posición en metros',
          child: TextField(
              controller: precision, keyboardType: TextInputType.number)),
      StackedField(
          label: 'Notas', child: TextField(controller: notas, maxLines: 3)),
    ],
    enviar: () async {
      if (codigo.text.trim().isEmpty || nombre.text.trim().isEmpty) {
        return 'Escribe el código y el nombre.';
      }
      if (tipo == null) return 'Elige un tipo.';
      final campos = definidos();
      final (datos, mal) = leerDatos(campos, textos, atributos);
      if (mal != null) return '«$mal» tiene que ser un número.';
      if (datoQueFalta(campos, datos) case final String falta) {
        return 'Falta «$falta».';
      }
      final puntos = [
        for (final x in coordenadas.text.split(',')) double.tryParse(x.trim())
      ];
      final conPunto = coordenadas.text.trim().isNotEmpty;
      if (conPunto && (puntos.length != 2 || puntos.contains(null))) {
        return 'Escribe las coordenadas así: 40.416775, -3.703790';
      }
      final metros = int.tryParse(precision.text.trim());
      if (precision.text.trim().isNotEmpty && metros == null) {
        return 'Escribe la precisión en metros, sin decimales.';
      }
      final List<List<double>> puntosTrazado;
      try {
        puntosTrazado = clase == 'tramo' ? leerTrazado(trazado.text) : const [];
      } on FormatException catch (e) {
        return e.message;
      }
      if (puntosTrazado.length == 1) return 'Un trazado necesita dos puntos.';
      await tablas.guardar(
          'activos_red',
          {
            'codigo': codigo.text.trim(),
            'nombre': nombre.text.trim(),
            'clase': clase,
            'tipo_id': tipo,
            'zona_id': zona,
            'estado': estado,
            'superior_id': clase == 'elemento' ? superior : null,
            'origen_id': clase == 'tramo' ? origen : null,
            'destino_id': clase == 'tramo' ? destino : null,
            'ubicacion': oNulo(ubicacion),
            'latitud': conPunto ? puntos[0] : null,
            'longitud': conPunto ? puntos[1] : null,
            'trazado': puntosTrazado.isEmpty ? null : puntosTrazado,
            'precision_m': metros,
            'cabecera': clase == 'nodo' && cabecera,
            'notas': oNulo(notas),
            'atributos': datos,
          },
          id: a?['id'] as String?);
      return null;
    },
    luego: luego,
  );
}
