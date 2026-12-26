import 'package:csv/csv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'incidencia_service.dart';
import 'red_service.dart' show sinFormula;
import 'zona_service.dart';

const motivosExcepcion = {
  'codigo_desconocido': 'El código no está en el catálogo de origen',
  'cantidad_no_valida': 'La cantidad no es válida',
  'unidad_distinta': 'La unidad no es la del catálogo',
  'destino_desconocido': 'El código de destino no está en su catálogo',
  'sin_regla': 'Ninguna regla la cubre',
};

/// Un número escrito con coma o con punto decimal, sin separador de miles.
num? numero(String texto) => RegExp(r'^-?\d+([.,]\d+)?$').hasMatch(texto.trim())
    ? num.parse(texto.trim().replaceFirst(',', '.'))
    : null;

/// Lee una tabla con cabecera. [columnas] son las admitidas; las de [obligatorias] deben estar.
List<Map<String, String>> leerTabla(
    String texto, List<String> columnas, List<String> obligatorias) {
  final limpio =
      texto.replaceFirst('\uFEFF', '').replaceAll('\r\n', '\n').trim();
  final primera = limpio.split('\n').first;
  final tabla = CsvToListConverter(
          fieldDelimiter: primera.contains('\t')
              ? '\t'
              : primera.contains(';')
                  ? ';'
                  : ',',
          eol: '\n',
          shouldParseNumbers: false)
      .convert(limpio);
  if (tabla.length < 2) throw const FormatException('No hay filas.');
  final cabecera = [for (final c in tabla.first) '$c'.trim().toLowerCase()];
  final raras = cabecera.where((c) => !columnas.contains(c));
  final faltan = obligatorias.where((c) => !cabecera.contains(c));
  if (raras.isNotEmpty) {
    throw FormatException('Hay columnas que no son de la plantilla: ${raras.join(', ')}.');
  }
  if (faltan.isNotEmpty) {
    throw FormatException('Faltan columnas: ${faltan.join(', ')}.');
  }
  if (cabecera.toSet().length != cabecera.length) {
    throw const FormatException('Hay columnas repetidas.');
  }
  return [
    for (final fila in tabla.skip(1))
      if (fila.any((c) => '$c'.trim().isNotEmpty))
        {
          for (final (i, c) in cabecera.indexed)
            c: i < fila.length
                ? '${fila[i]}'.trim().replaceFirst(RegExp(r"^'(?=[=+\-@])"), '')
                : '',
        }
  ];
}

const columnasCatalogo = ['codigo', 'descripcion', 'unidad', 'precio'];

List<Fila> leerCatalogo(String texto) => [
      for (final f in leerTabla(texto, columnasCatalogo,
          const ['codigo', 'descripcion', 'unidad']))
        {
          ...f,
          // Un precio que no se entiende llega tal cual y el servidor lo señala en su fila.
          'precio': numero(f['precio'] ?? '')?.toString() ?? f['precio'] ?? '',
        }
    ];

String escribirCatalogo(List<Fila> partidas) =>
    '\uFEFF${const ListToCsvConverter(fieldDelimiter: ';').convert([
          columnasCatalogo,
          for (final p in partidas)
            [
              for (final c in columnasCatalogo)
                p[c] is num ? numeroTexto(p[c] as num) : sinFormula(p[c]),
            ],
        ])}';

/// Líneas para probar una equivalencia.
List<Fila> leerLineas(String texto) => [
      for (final (i, f) in leerTabla(texto, const ['codigo', 'unidad', 'cantidad'],
          const ['codigo', 'unidad', 'cantidad']).indexed)
        {
          'linea': i + 1,
          'codigo': f['codigo'],
          'unidad': f['unidad'],
          'cantidad': numero(f['cantidad']!),
        }
    ];

/// «A 2 + B» ↔ [{codigo: A, cantidad: 2}, {codigo: B, cantidad: 1}]. Una partida por línea: código y cantidad separados por punto y coma.
List<Fila> leerLado(String texto) => [
      for (final linea in texto.split('\n').map((l) => l.trim()))
        if (linea.isNotEmpty)
          () {
            final partes = linea.split(';');
            final n = partes.length == 1 ? 1 : numero(partes[1]);
            if (partes.length > 2 || partes[0].trim().isEmpty || n == null || n <= 0) {
              throw FormatException(
                  'No se entiende «$linea». Escribe el código y la cantidad: ABC;1,5');
            }
            return <String, dynamic>{'codigo': partes[0].trim(), 'cantidad': n};
          }()
    ];

String escribirLado(Object? lado, {String entre = '\n'}) => [
      for (final x in (lado as List).cast<Map>())
        entre == '\n'
            ? '${x['codigo']};${numeroTexto(x['cantidad'] as num)}'
            : '${numeroTexto(x['cantidad'] as num)} × ${x['codigo']}'
    ].join(entre);

/// Número tal como se teclea, sin separador de miles.
String numeroTexto(num n) => (n == n.roundToDouble() ? '${n.round()}' : '$n')
    .replaceFirst('.', ',');

/// «A · Uno: 2,5 m». De una excepción dice además por qué no tiene correspondencia.
String lineaPartida(Map l) => [
      [l['codigo'], l['descripcion']].nonNulls.join(' · '),
      ': ',
      if (l['cantidad'] is num) numeroTexto(l['cantidad'] as num) else 'sin cantidad',
      if (l['unidad'] != null) ' ${l['unidad']}',
      if (l['motivo'] != null) ' — ${motivosExcepcion[l['motivo']] ?? l['motivo']}',
    ].join();

/// Lo que cambia entre dos versiones, sumando por código. Vacío si las cantidades son las mismas.
List<String> cambiosDePartidas(Object? antes, Object? despues) {
  Map<String, num> suma(Object? lineas) {
    final r = <String, num>{};
    for (final l in (lineas as List).cast<Map>()) {
      r.update('${l['codigo']}', (v) => v + (l['cantidad'] as num? ?? 0),
          ifAbsent: () => l['cantidad'] as num? ?? 0);
    }
    return r;
  }

  final a = suma(antes), d = suma(despues);
  String texto(num? n) => n == null
      ? 'nada'
      : numeroTexto(num.parse(n.toStringAsFixed(6)));
  return [
    for (final c in {...a.keys, ...d.keys}.toList()..sort())
      if (((a[c] ?? 0) - (d[c] ?? 0)).abs() > 0.000001 ||
          a.containsKey(c) != d.containsKey(c))
        '$c: ${texto(a[c])} → ${texto(d[c])}',
  ];
}

/// El resultado de `equivalencia_aplicar` en texto, para la vista previa.
String resumenDePropuesta(Map r) => [
      'Propuesta:',
      for (final l in r['lineas'] as List) lineaPartida(l as Map),
      if ((r['lineas'] as List).isEmpty) 'Nada',
      'Sin correspondencia:',
      for (final l in r['excepciones'] as List) lineaPartida(l as Map),
      if ((r['excepciones'] as List).isEmpty) 'Nada',
    ].join('\n');

/// Catálogos de partidas y equivalencias entre ellos (MR-032 y MR-033).
class PartidaService {
  PartidaService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  Future<List<Fila>> catalogos() async {
    final r = await _bd
        .from('partida_catalogos')
        .select('*, partida_versiones(*, partidas(count))')
        .eq('workspace_id', empresa)
        .order('nombre');
    for (final c in r) {
      hijas(c, 'partida_versiones')
          .sort((a, b) => (b['numero'] as int).compareTo(a['numero'] as int));
    }
    return r;
  }

  Future<void> crearCatalogo(String nombre, String lado, String? contrata) =>
      _bd.from('partida_catalogos').insert({
        'workspace_id': empresa,
        'nombre': nombre,
        'lado': lado,
        'vendor_id': contrata,
      });

  Future<void> nuevaVersion(String catalogo, String desde) =>
      _bd.rpc('catalogo_nueva_version',
          params: {'p_catalogo': catalogo, 'p_desde': desde});

  Future<void> publicar(String version) =>
      _bd.rpc('catalogo_publicar', params: {'p_version': version});

  Future<void> descartar(String tabla, String id) =>
      _bd.from(tabla).delete().eq('id', id);

  Future<List<Fila>> partidas(String version) async {
    final r = <Fila>[];
    while (true) {
      final pagina = await _bd
          .from('partidas')
          .select()
          .eq('version_id', version)
          .order('codigo')
          .range(r.length, r.length + 999);
      r.addAll(pagina);
      if (pagina.length < 1000) return r;
    }
  }

  Future<Fila> importar(String version, List<Fila> filas,
          {required bool aplicar}) async =>
      await _bd.rpc('partidas_importar', params: {
        'p_version': version,
        'p_filas': filas,
        'p_aplicar': aplicar,
      }) as Fila;

  Future<List<Fila>> equivalencias() => _bd
      .from('equivalencias')
      .select('*, equivalencia_reglas(*)')
      .eq('workspace_id', empresa)
      .order('numero', ascending: false);

  Future<void> nuevaEquivalencia(String origen, String destino, String desde) =>
      _bd.rpc('equivalencia_nueva', params: {
        'p_origen': origen,
        'p_destino': destino,
        'p_desde': desde,
      });

  Future<void> publicarEquivalencia(String id) =>
      _bd.rpc('equivalencia_publicar', params: {'p_id': id});

  Future<void> guardarRegla(String? id, Fila regla) => id == null
      ? _bd
          .from('equivalencia_reglas')
          .insert({...regla, 'workspace_id': empresa})
      : _bd.from('equivalencia_reglas').update(regla).eq('id', id);

  Future<Fila> aplicar(String id, List<Fila> lineas, String fecha,
          String? tipo, String? zona) async =>
      await _bd.rpc('equivalencia_aplicar', params: {
        'p_id': id,
        'p_lineas': lineas,
        'p_fecha': fecha,
        'p_tipo': tipo,
        'p_zona': zona,
      }) as Fila;

  /// Versiones de las partidas ejecutadas de una orden, la última primero.
  Future<List<Fila>> ejecutadas(String orden) => _bd
      .from('orden_partidas')
      .select()
      .eq('work_order_id', orden)
      .order('numero', ascending: false);

  /// [vista] es la última versión que se ha leído. Con [guardar] falso solo devuelve la propuesta.
  Future<Fila> anotarEjecutadas(
          String orden, String equivalencia, List<Fila> lineas, int vista,
          {String? motivo, required bool guardar}) async =>
      await _bd.rpc('orden_partidas_guardar', params: {
        'p_orden': orden,
        'p_equivalencia': equivalencia,
        'p_lineas': lineas,
        'p_vista': vista,
        'p_motivo': motivo,
        'p_guardar': guardar,
      }) as Fila;
}
