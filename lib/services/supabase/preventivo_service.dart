import 'package:supabase_flutter/supabase_flutter.dart';

import 'zona_service.dart';

const unidadesPeriodo = {
  'dia': ('día', 'días'),
  'semana': ('semana', 'semanas'),
  'mes': ('mes', 'meses'),
  'anio': ('año', 'años'),
};

const resultadosPunto = {
  'bien': 'Bien',
  'anomalia': 'Anomalía',
  'no_procede': 'No procede',
};

/// «Cada mes», «Cada 3 semanas».
String textoPeriodicidad(int cada, String unidad) {
  final (uno, varios) = unidadesPeriodo[unidad]!;
  return cada == 1 ? 'Cada $uno' : 'Cada $cada $varios';
}

/// Una línea por punto. Los que empiezan por «*» son obligatorios.
List<Fila> leerPuntos(String texto) => [
      for (final linea in texto.split('\n').map((l) => l.trim()))
        if (linea.replaceFirst('*', '').trim().isNotEmpty)
          {
            'texto': linea.replaceFirst(RegExp(r'^\*'), '').trim(),
            'obligatorio': linea.startsWith('*'),
          }
    ];

String escribirPuntos(List<Object?> puntos) => [
      for (final p in puntos.cast<Map>())
        '${p['obligatorio'] == true ? '* ' : ''}${p['texto']}'
    ].join('\n');

/// Situación de una visita según su orden de trabajo y la fecha prevista.
String estadoVisita(String? estadoOrden, DateTime fecha, DateTime ahora) =>
    switch (estadoOrden) {
      'completed' => 'Hecha',
      'cancelled' => 'Anulada',
      _ when fecha.isBefore(DateTime(ahora.year, ahora.month, ahora.day)) =>
        'Vencida',
      'in_progress' => 'En curso',
      _ => 'Pendiente',
    };

/// Planes de mantenimiento preventivo y sus visitas (MR-039).
/// Las visitas las genera la base de datos: una por periodo, con su orden de trabajo.
class PreventivoService {
  PreventivoService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  Future<List<Fila>> planes() => _bd
      .from('planes_preventivos')
      .select('*, visitas_preventivas(periodo)')
      .eq('workspace_id', empresa)
      .order('nombre');

  /// shortcut: muestra las 200 últimas de las terminadas; paginar cuando se queden cortas.
  Future<List<Fila>> visitas({required bool terminadas}) => _bd
      .from('visitas_preventivas')
      .select('*, planes_preventivos(nombre), '
          'work_orders!inner(id, number, status, completed_at, zona_id, cuadrilla_id, assigned_to, vendor_id)')
      .eq('workspace_id', empresa)
      .inFilter(
          'work_orders.status',
          terminadas
              ? const ['completed', 'cancelled']
              : const ['draft', 'issued', 'in_progress', 'on_hold'])
      .order('fecha', ascending: !terminadas)
      .limit(terminadas ? 200 : 1000);

  Future<Fila?> visitaDeOrden(String orden) => _bd
      .from('visitas_preventivas')
      .select('*, planes_preventivos(nombre), visita_puntos(*, incidencias(numero)), '
          'visita_aplazamientos(*)')
      .eq('work_order_id', orden)
      .maybeSingle();

  /// Devuelve la incidencia abierta, si el resultado es una anomalía.
  Future<String?> responder(
          String punto, String resultado, String? observacion) async =>
      await _bd.rpc('preventivo_responder', params: {
        'p_punto': punto,
        'p_resultado': resultado,
        'p_observacion': observacion,
      }) as String?;

  Future<void> aplazar(String visita, String fecha, String motivo) =>
      _bd.rpc('preventivo_aplazar', params: {
        'p_visita': visita,
        'p_fecha': fecha,
        'p_motivo': motivo,
      });
}
