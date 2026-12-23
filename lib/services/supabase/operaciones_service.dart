import 'package:supabase_flutter/supabase_flutter.dart';

import 'zona_service.dart';

/// Situación del plazo que antes vence de cada incidencia, de más a menos urgente.
const plazosCentro = {
  'vencida': 'Plazo vencido',
  'una_hora': 'Vence en menos de 1 h',
  'cuatro_horas': 'Vence entre 1 y 4 h',
  'un_dia': 'Vence entre 4 y 24 h',
  'mas': 'Vence después',
  'sin_plazo': 'Sin SLA aplicado',
  'en_pausa': 'En pausa',
  'al_dia': 'Plazos cumplidos',
};

/// «85 % (17 de 20)», o que no hay nada que medir. Nunca redondea a 100 % si alguno falló.
String textoCumplimiento(int aTiempo, int medidos) => medidos == 0
    ? 'Sin plazos medidos'
    : '${(100 * aTiempo / medidos).floor()} % ($aTiempo de $medidos)';

String textoMinutos(num? minutos) {
  if (minutos == null) return 'Sin datos';
  final m = minutos.round(), h = m ~/ 60;
  return h == 0 ? '$m min' : '$h h ${m % 60} min';
}

/// Centro de operaciones (MR-044). La base de datos cuenta solo lo que cada persona puede ver.
class OperacionesService {
  OperacionesService(this.empresa);

  final String empresa;

  Future<Fila> centro({String? zona, String? tipo, int dias = 30}) async =>
      await Supabase.instance.client.rpc('centro_operaciones', params: {
        'p_workspace': empresa,
        'p_zona': zona,
        'p_tipo': tipo,
        'p_dias': dias,
      }) as Fila;

  /// Evolución del periodo por días, semanas o meses, y sus cifras junto a las del anterior.
  Future<Fila> tendencia({String? zona, String? tipo, int dias = 30}) async =>
      await Supabase.instance.client.rpc('centro_tendencia', params: {
        'p_workspace': empresa,
        'p_zona': zona,
        'p_tipo': tipo,
        'p_dias': dias,
      }) as Fila;
}
