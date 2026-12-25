import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'incidencia_service.dart';
import 'zona_service.dart';

const clasesDato = {
  'numero': 'Número o medida',
  'texto': 'Texto',
  'opcion': 'Una opción de una lista',
  'si_no': 'Sí o no',
  'foto': 'Fotos',
};

final _numero = NumberFormat('#,##0.######', 'es_ES');

bool _vacio(Object? v) =>
    v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);

/// «de −27 a −8 dBm», o nulo si el dato no tiene límites.
String? limitesDe(Map dato) {
  final minimo = dato['minimo'] as num?, maximo = dato['maximo'] as num?;
  if (minimo == null && maximo == null) return null;
  return [
    if (minimo != null && maximo != null)
      'de ${_numero.format(minimo)} a ${_numero.format(maximo)}'
    else if (minimo != null)
      'mínimo ${_numero.format(minimo)}'
    else
      'máximo ${_numero.format(maximo)}',
    if (dato['unidad'] != null) dato['unidad'],
  ].join(' ');
}

/// La medida se admite igualmente: es lo que hay. Solo se señala.
bool fueraDeLimites(Map dato, Object? valor) =>
    valor is num &&
    (valor < (dato['minimo'] as num? ?? valor) ||
        valor > (dato['maximo'] as num? ?? valor));

String textoRespuesta(Map dato, Object? valor) => switch (valor) {
      _ when _vacio(valor) => 'Sin rellenar',
      final num n => [
          _numero.format(n),
          if (dato['unidad'] != null) dato['unidad'],
          if (fueraDeLimites(dato, n)) '(fuera de límites: ${limitesDe(dato)})',
        ].join(' '),
      final bool b => b ? 'Sí' : 'No',
      final List<Object?> l => l.length == 1 ? '1 foto' : '${l.length} fotos',
      _ => '$valor',
    };

/// El primer dato obligatorio que falta, o nulo.
String? datoQueFalta(List<Object?> campos, Map respuestas) {
  for (final c in campos.cast<Map>()) {
    if (c['obligatorio'] == true && _vacio(respuestas[c['clave']])) {
      return c['texto'] as String;
    }
  }
  return null;
}

/// Los datos que lleva un activo de ese tipo: los del tipo del que depende y los suyos.
List<Map> atributosDe(List<Fila> tipos, Object? tipo) {
  final t = tipos.where((x) => x['id'] == tipo).firstOrNull;
  if (t == null) return const [];
  return [
    if (t['superior_id'] != null) ...atributosDe(tipos, t['superior_id']),
    ...?(t['atributos'] as List?)?.cast<Map>(),
  ];
}

int fichasPorEntregar(Fila orden) => hijas(orden, 'orden_fichas')
    .where((f) => f['obligatoria'] == true && f['estado'] != 'entregada')
    .length;

/// Fichas técnicas de una orden desde la oficina, con conexión (MR-030). En campo se usa la cola.
class FichaService {
  final _bd = Supabase.instance.client;

  Future<void> guardar(String orden, Fila datos) =>
      _bd.rpc('campo_aplicar', params: {
        'p_clave': const Uuid().v4(),
        'p_orden': orden,
        'p_tipo': 'ficha',
        'p_datos': datos,
        'p_momento': DateTime.now().toUtc().toIso8601String(),
      });

  Future<String> subirFoto(String empresa, String orden, Uint8List foto) async {
    final clave = const Uuid().v4();
    await _bd.storage.from('ordenes').uploadBinary(
        '$empresa/$orden/$clave.jpg', foto,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return clave;
  }

  Future<void> devolver(String ficha, String motivo) => _bd.rpc(
      'ficha_devolver',
      params: {'p_ficha': ficha, 'p_motivo': motivo});

  Future<List<Fila>> versiones(String ficha) => _bd
      .from('ficha_versiones')
      .select()
      .eq('ficha_id', ficha)
      .order('version', ascending: false);

  Future<List<Fila>> definiciones(String empresa) => _bd
      .from('fichas_tecnicas')
      .select()
      .eq('workspace_id', empresa)
      .order('nombre');
}
