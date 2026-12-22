import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'incidencia_service.dart';
import 'zona_service.dart';

/// Columnas de la plantilla propia, en el orden en que se exportan.
const columnasRed = [
  'codigo', 'nombre', 'clase', 'tipo', 'zona', 'estado', 'ubicacion', 'latitud',
  'longitud', 'precision_m', 'cabecera', 'situado_en', 'origen', 'destino',
  'trazado', 'notas', //
];

/// Lista de [latitud, longitud] a partir de «40.1 -3.7; 40.2 -3.8» o de una línea por punto.
List<List<double>> leerTrazado(String texto) => [
      for (final punto in texto.split(RegExp(r'[;\n]')))
        if (punto.trim().isNotEmpty)
          () {
            final n = [
              for (final x in punto.trim().split(RegExp(r'[,\s]+')))
                double.tryParse(x)
            ];
            if (n.length != 2 || n.contains(null)) {
              throw FormatException(
                  'No se entiende el punto «${punto.trim()}». Escribe latitud y longitud con punto decimal: 40.4168 -3.7038');
            }
            return n.cast<double>();
          }()
    ];

String escribirTrazado(Object? trazado, {String entre = '; '}) => [
      for (final p in (trazado ?? const []) as List) '${p[0]} ${p[1]}'
    ].join(entre);

bool _siNo(String texto) => switch (texto.trim().toLowerCase()) {
      'si' || 'sí' || 'true' || '1' || 'x' => true,
      'no' || 'false' || '0' => false,
      _ => throw FormatException('En «cabecera» se escribe sí o no, no «$texto».'),
    };

Fila _celda(String columna, String texto) => switch (columna) {
      'cabecera' => {columna: _siNo(texto)},
      'trazado' => {columna: leerTrazado(texto)},
      'latitud' || 'longitud' => {columna: texto.trim().replaceFirst(',', '.')},
      // Al exportar, un apóstrofo desactiva lo que parece una fórmula.
      _ => {
          columna: texto.trim().replaceFirst(RegExp(r"^'(?=[=+\-@])"), '')
        },
    };

/// Lee la plantilla CSV. Admite coma o punto y coma como separador y la marca de Excel.
List<Fila> leerCsvRed(String texto) {
  final limpio = texto.replaceFirst('\uFEFF', '').replaceAll('\r\n', '\n').trim();
  final primera = limpio.split('\n').first;
  final tabla = CsvToListConverter(
          fieldDelimiter: primera.contains(';') ? ';' : ',',
          eol: '\n',
          shouldParseNumbers: false)
      .convert(limpio);
  if (tabla.length < 2) throw const FormatException('El fichero no tiene filas.');
  final columnas = [for (final c in tabla.first) '$c'.trim().toLowerCase()];
  final raras = columnas.where((c) => !columnasRed.contains(c));
  if (raras.isNotEmpty) {
    throw FormatException(
        'Hay columnas que no son de la plantilla: ${raras.join(', ')}.');
  }
  if (!columnas.contains('codigo')) {
    throw const FormatException('Falta la columna «codigo».');
  }
  return [
    for (final (n, fila) in tabla.skip(1).indexed)
      () {
        try {
          return {
            for (final (i, valor) in fila.take(columnas.length).indexed)
              if ('$valor'.trim().isNotEmpty) ..._celda(columnas[i], '$valor'),
          };
        } on FormatException catch (e) {
          throw FormatException('Fila ${n + 1}: ${e.message}');
        }
      }()
  ];
}

/// Lee una colección GeoJSON: los puntos son nodos o elementos y las líneas, tramos. GeoJSON va en longitud, latitud.
List<Fila> leerGeoJsonRed(String texto) {
  final Object? raiz;
  try {
    raiz = jsonDecode(texto.replaceFirst('\uFEFF', ''));
  } on FormatException {
    throw const FormatException('El fichero no es un GeoJSON válido.');
  }
  if (raiz is! Map || raiz['features'] is! List) {
    throw const FormatException('Se esperaba una colección «FeatureCollection».');
  }
  return [
    for (final (n, e) in (raiz['features'] as List).indexed)
      () {
        final datos = (e is Map ? e['properties'] : null);
        final forma = e is Map ? e['geometry'] : null;
        try {
          final fila = <String, dynamic>{
            if (datos is Map)
              for (final c in columnasRed)
                if (datos[c] != null && '${datos[c]}'.trim().isNotEmpty)
                  ...datos[c] is String
                      ? _celda(c, datos[c] as String)
                      : {c: datos[c]},
          };
          if (forma is Map) {
            final puntos = forma['coordinates'] as List;
            switch (forma['type']) {
              case 'Point':
                fila.addAll({'latitud': puntos[1], 'longitud': puntos[0]});
              case 'LineString':
                fila['trazado'] = [
                  for (final p in puntos) [p[1], p[0]]
                ];
                fila.putIfAbsent('clase', () => 'tramo');
              default:
                throw FormatException(
                    'la geometría «${forma['type']}» no se admite: usa puntos y líneas.');
            }
          }
          return fila;
        } on FormatException catch (x) {
          throw FormatException('Elemento ${n + 1}: ${x.message}');
        } on Object {
          throw FormatException('Elemento ${n + 1}: las coordenadas no son válidas.');
        }
      }()
  ];
}

/// Ruta de cada zona, como «Comunidad/Provincia/Localidad».
Map<String, String> rutasDeZonas(List<Fila> zonas) {
  final rutas = <String, String>{};
  final pila = <String>[];
  for (final n in enArbol(zonas)) {
    pila.length = n.profundidad;
    pila.add(n.fila['nombre'] as String);
    rutas[n.fila['id'] as String] = pila.join('/');
  }
  return rutas;
}

/// Una fila de la plantilla por activo, con códigos y nombres en lugar de identificadores.
List<Fila> filasDeRed(List<Fila> activos, List<Fila> todos, List<Fila> zonas,
    List<Fila> tipos) {
  final rutas = rutasDeZonas(zonas);
  final codigos = {for (final a in todos) a['id']: a['codigo']};
  final nombres = {for (final t in tipos) t['id']: t['nombre']};
  return [
    for (final a in activos)
      {
        for (final c in columnasRed) c: a[c],
        'tipo': nombres[a['tipo_id']],
        'zona': rutas[a['zona_id']],
        'situado_en': codigos[a['superior_id']],
        'origen': codigos[a['origen_id']],
        'destino': codigos[a['destino_id']],
      }
  ];
}

/// Un texto que empieza como una fórmula se ejecutaría al abrir el CSV en una hoja de cálculo.
String sinFormula(Object? v) =>
    v is String && RegExp(r'^[=+\-@\t\r]').hasMatch(v) ? "'$v" : '${v ?? ''}';

String escribirCsvRed(List<Fila> filas) =>
    '\uFEFF${const ListToCsvConverter(fieldDelimiter: ';').convert([
          columnasRed,
          for (final f in filas)
            [
              for (final c in columnasRed)
                switch (c) {
                  'trazado' => escribirTrazado(f[c]),
                  'cabecera' => f[c] == true ? 'sí' : '',
                  _ => sinFormula(f[c]),
                }
            ]
        ])}';

String escribirGeoJsonRed(List<Fila> filas) =>
    const JsonEncoder.withIndent(' ').convert({
      'type': 'FeatureCollection',
      'features': [
        for (final f in filas)
          {
            'type': 'Feature',
            'geometry': f['trazado'] != null
                ? {
                    'type': 'LineString',
                    'coordinates': [
                      for (final p in f['trazado'] as List) [p[1], p[0]]
                    ]
                  }
                : f['latitud'] != null
                    ? {
                        'type': 'Point',
                        'coordinates': [f['longitud'], f['latitud']]
                      }
                    : null,
            'properties': {
              for (final c in columnasRed)
                if (f[c] != null &&
                    !const {'trazado', 'latitud', 'longitud'}.contains(c))
                  c: f[c],
            },
          }
      ],
    });

/// Puntos por los que se dibuja un activo: su trazado, la recta entre sus extremos o su posición.
List<List<double>> puntosDe(Fila a, Map<Object?, Fila> porId) {
  List<double>? sitio(Fila? f) => f?['latitud'] == null
      ? null
      : [(f!['latitud'] as num).toDouble(), (f['longitud'] as num).toDouble()];
  if (a['trazado'] != null) {
    return [
      for (final p in a['trazado'] as List)
        [(p[0] as num).toDouble(), (p[1] as num).toDouble()]
    ];
  }
  if (a['clase'] == 'tramo') {
    final x = sitio(porId[a['origen_id']]), y = sitio(porId[a['destino_id']]);
    return x == null || y == null ? const [] : [x, y];
  }
  final s = sitio(a) ?? sitio(porId[a['superior_id']]);
  return s == null ? const [] : [s];
}

/// La zona, las que agrupa si es operativa y todas las que contienen.
Set<Object?> zonaYDentro(List<Fila> zonas, String zona) {
  final dentro = <Object?>{
    zona,
    for (final z in zonas)
      if (z['id'] == zona) ...?z['agrupa'] as List?,
  };
  for (final n in enArbol(zonas)) {
    if (dentro.contains(n.fila['superior_id'])) dentro.add(n.fila['id']);
  }
  return dentro;
}

/// Inventario de red sobre el mapa (MR-038).
class RedService {
  RedService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  /// Incidencias sin terminar de cada activo.
  Future<Map<String, List<Fila>>> incidenciasAbiertas() async {
    final salida = <String, List<Fila>>{};
    for (final f in await _bd
        .from('incidencia_activos')
        .select('activo_id, incidencias!inner(id, numero, titulo, estado)')
        .eq('workspace_id', empresa)
        .inFilter('incidencias.estado',
            const ['abierta', 'en_curso', 'en_pausa', 'restablecida'])) {
      salida
          .putIfAbsent(f['activo_id'] as String, () => [])
          .add(f['incidencias'] as Fila);
    }
    return salida;
  }

  /// Activos que se quedan sin camino hasta una cabecera si falla este.
  Future<Set<String>> afectacion(String activo) async => {
        for (final f in await _bd.rpc('activo_afectacion',
            params: {'p_activo': activo}) as List)
          f is Map ? f['activo_id'] as String : f as String
      };

  /// Resultado por fila. Si alguna tiene un error no se guarda ninguna.
  Future<List<Fila>> importar(List<Fila> filas, {required bool aplicar}) async =>
      ((await _bd.rpc('activos_importar', params: {
        'p_workspace': empresa,
        'p_filas': filas,
        'p_aplicar': aplicar,
      })) as List)
          .cast<Fila>();
}
