import 'package:supabase_flutter/supabase_flutter.dart';

import 'zona_service.dart';

const objetivosSla = {
  'respuesta': 'Respuesta',
  'en_sitio': 'Llegada al lugar',
  'restablecimiento': 'Restablecimiento del servicio',
  'definitivo': 'Reparación definitiva',
};

typedef Tramo = ({int desde, int hasta});

int? _minutosDelDia(String texto) {
  final m = RegExp(r'^(\d{1,2})(?::(\d{2}))?$').firstMatch(texto.trim());
  if (m == null) return null;
  final minuto = int.parse(m[2] ?? '0');
  final total = int.parse(m[1]!) * 60 + minuto;
  return minuto > 59 || total > 24 * 60 ? null : total;
}

String horaDeMinutos(int minutos) =>
    '${(minutos ~/ 60).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';

/// Lee «08:00-14:00, 16:00-18:00». Vacío es un día sin servicio; nulo, un texto no válido o con solapes.
List<Tramo>? leerTramos(String texto) {
  if (texto.trim().isEmpty) return const [];
  final tramos = <Tramo>[];
  for (final parte in texto.split(',')) {
    final horas = parte.split('-');
    if (horas.length != 2) return null;
    final desde = _minutosDelDia(horas[0]), hasta = _minutosDelDia(horas[1]);
    if (desde == null || hasta == null || hasta <= desde) return null;
    tramos.add((desde: desde, hasta: hasta));
  }
  tramos.sort((a, b) => a.desde.compareTo(b.desde));
  for (var i = 1; i < tramos.length; i++) {
    if (tramos[i].desde < tramos[i - 1].hasta) return null;
  }
  return tramos;
}

/// Lee un plazo en horas: «4» o «4:30». Nulo si no es válido o es cero.
int? leerPlazo(String texto) {
  final m = RegExp(r'^(\d{1,5})(?::([0-5]\d))?$').firstMatch(texto.trim());
  if (m == null) return null;
  final minutos = int.parse(m[1]!) * 60 + int.parse(m[2] ?? '0');
  return minutos == 0 ? null : minutos;
}

String textoPlazo(int minutos) {
  final horas = minutos ~/ 60, resto = minutos % 60;
  return [if (horas > 0) '$horas h', if (resto > 0) '$resto min'].join(' ');
}

/// «30 min antes de vencer», «Al vencer», «2 h después de vencer».
String textoAviso(int minutos) => minutos == 0
    ? 'Al vencer'
    : '${textoPlazo(minutos.abs())} ${minutos > 0 ? 'antes' : 'después'} de vencer';

/// Calendarios, políticas con versiones y reglas de asignación (MR-019, MR-020).
class SlaService {
  SlaService(this._empresa);

  final String _empresa;
  final _bd = Supabase.instance.client;

  Future<List<Fila>> politicas() => _bd
      .from('sla_politicas')
      .select('*, sla_versiones(*, sla_objetivos(*))')
      .eq('workspace_id', _empresa)
      .order('nombre');

  Future<List<Fila>> calendarios() => _bd
      .from('calendarios')
      .select('*, calendario_tramos(*), calendario_festivos(*)')
      .eq('workspace_id', _empresa)
      .order('nombre');

  Future<List<Fila>> reglas() => _bd
      .from('sla_asignaciones')
      .select()
      .eq('workspace_id', _empresa)
      .order('vigente_desde', ascending: false);

  /// Con [tramos] nulo se conserva el horario que tuviera.
  Future<void> guardarCalendario(Fila datos, List<Fila>? tramos,
          {String? id}) =>
      _bd.rpc('calendario_guardar', params: {
        'p_workspace': _empresa,
        'p_id': id,
        'p_datos': datos,
        'p_tramos': tramos,
      });

  Future<void> guardarBorrador({
    required String politica,
    required String calendario,
    required DateTime desde,
    required Map<String, int> objetivos,
    String? version,
  }) =>
      _bd.rpc('sla_guardar_borrador', params: {
        'p_workspace': _empresa,
        'p_politica': politica,
        'p_version': version,
        'p_calendario': calendario,
        'p_desde': desde.toUtc().toIso8601String(),
        'p_objetivos': objetivos,
      });

  Future<void> publicar(String version) => _bd
      .from('sla_versiones')
      .update({'publicada_en': DateTime.now().toUtc().toIso8601String()}).eq(
          'id', version);

  Future<Fila> resolver({String? zona, String? tipo, String? prioridad}) async {
    final filas = await _bd.rpc('sla_resolver', params: {
      'p_workspace': _empresa,
      'p_zona': zona,
      'p_tipo': tipo,
      'p_prioridad': prioridad,
    }) as List;
    return Fila.from(filas.single as Map);
  }

  Future<List<Fila>> avisos() => _bd
      .from('sla_avisos')
      .select()
      .eq('workspace_id', _empresa)
      .order('minutos', ascending: false);

  Future<Map<String?, String>> roles() async => {
        for (final r in await _bd
            .from('workspace_role_templates')
            .select('id, name')
            .eq('workspace_id', _empresa)
            .order('name'))
          r['id'] as String: r['name'] as String,
      };

  /// Zonas con infraestructura cuyo plazo no está claro, con las prioridades afectadas.
  Future<List<Fila>> cobertura() async =>
      (await _bd.rpc('sla_cobertura', params: {'p_workspace': _empresa})
              as List)
          .cast<Fila>();

  Future<DateTime?> vencimiento(
      String calendario, DateTime inicio, int minutos) async {
    final fecha = await _bd.rpc('sla_vencimiento', params: {
      'p_calendario': calendario,
      'p_inicio': inicio.toUtc().toIso8601String(),
      'p_minutos': minutos,
    }) as String?;
    return fecha == null ? null : DateTime.parse(fecha).toLocal();
  }
}
