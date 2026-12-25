import 'package:supabase_flutter/supabase_flutter.dart';

import '../../screens/work_orders/material_orden.dart';
import 'ficha_service.dart';
import 'incidencia_service.dart';
import 'zona_service.dart';

const estadosRevision = {
  'pendiente': 'Pendiente de revisión',
  'devuelta': 'Devuelta para corregir',
  'aprobada': 'Aprobada',
};

const accionesRevision = {
  'recibida': 'Recibida al terminar la orden',
  'devuelta': 'Devuelta',
  'entregada': 'Entregada de nuevo',
  'corregida': 'Corregida por la oficina',
  'aprobada': 'Aprobada',
  'reabierta': 'Reabierta',
};

/// La revisión de una orden, o nulo. La base de datos la devuelve sola o dentro de una lista.
Fila? revisionDe(Fila orden) => switch (orden['orden_revisiones']) {
      final Map<String, dynamic> m => m,
      final List<Object?> l => l.firstOrNull as Fila?,
      _ => null,
    };

/// Lo que la oficina debe mirar antes de aprobar: solo hechos que ya constan, sin reglas del operador.
List<String> diferenciasDeRevision(Fila orden) {
  final incidencia = orden['incidencias'] as Map?;
  final fichas = hijas(orden, 'orden_fichas');
  final versiones =
      ((incidencia?['tickets'] as Map?)?['ticket_versiones'] as List?)?.length;
  return [
    if (!fichas.any((f) => f['uso'] == 'parte'))
      'La orden no tiene parte de ejecución.',
    if ((versiones ?? 0) > 1)
      'El operador ha enviado $versiones versiones del aviso.',
    if (incidencia?['realidad_observada'] case final String r)
      'Lo encontrado no coincide con lo avisado: $r',
    if (orden['tipo_id'] != null &&
        incidencia?['tipo_id'] != null &&
        orden['tipo_id'] != incidencia!['tipo_id'])
      'La infraestructura de la orden no es la de la incidencia.',
    if (orden['zona_id'] != null &&
        incidencia?['zona_id'] != null &&
        orden['zona_id'] != incidencia!['zona_id'])
      'La zona de la orden no es la de la incidencia.',
    for (final f in fichas) ...[
      if (f['estado'] != 'entregada') '«${f['nombre']}» está sin entregar.',
      for (final c in (f['campos'] as List).cast<Map>())
        if (fueraDeLimites(c, (f['respuestas'] as Map)[c['clave']]))
          '«${f['nombre']}»: «${c['texto']}» fuera de límites (${textoRespuesta(c, (f['respuestas'] as Map)[c['clave']])}).',
    ],
  ];
}

/// Revisión de oficina (MR-034). Las reglas, los permisos y el historial los aplica la base de datos.
class RevisionService {
  RevisionService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  /// shortcut: las 200 primeras de cada estado; paginar cuando se queden cortas.
  Future<List<Fila>> cola(String estado) => _bd
      .from('orden_revisiones')
      .select('*, work_orders(number, title, completed_at)')
      .eq('workspace_id', empresa)
      .eq('estado', estado)
      .order('actualizada_en', ascending: estado != 'aprobada')
      .limit(200);

  Future<Fila?> orden(String id) => _bd
      .from('work_orders')
      .select('*, orden_revisiones(*), orden_revision_historial(*), '
          'orden_fichas(*, orden_ficha_historial(*)), orden_notas(*), '
          'incidencias(*, tickets(*, ticket_versiones(*))), '
          '$camposMaterialOrden')
      .eq('id', id)
      .maybeSingle();

  /// [visto] es el `actualizada_en` de la revisión que se ha leído.
  Future<void> aprobar(String orden, String visto) =>
      _bd.rpc('revision_aprobar', params: {'p_orden': orden, 'p_visto': visto});

  Future<void> devolver(String orden, Set<String> fichas, String motivo) =>
      _bd.rpc('revision_devolver', params: {
        'p_orden': orden,
        'p_fichas': fichas.toList(),
        'p_motivo': motivo,
      });

  Future<void> corregir(String ficha, Fila datos) =>
      _bd.rpc('revision_corregir', params: {
        'p_ficha': ficha,
        'p_respuestas': datos['respuestas'],
        'p_motivo': datos['motivo'],
        'p_visto': datos['visto'],
      });

  Future<void> reabrir(String orden, String motivo) => _bd.rpc(
      'revision_reabrir',
      params: {'p_orden': orden, 'p_motivo': motivo});
}
