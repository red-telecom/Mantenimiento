import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/preventivo_service.dart';
import 'package:taskfleet_ops/services/supabase/sla_service.dart';

void main() {
  test('periodicidad y lista de comprobación', () {
    expect(textoPeriodicidad(1, 'mes'), 'Cada mes');
    expect(textoPeriodicidad(3, 'semana'), 'Cada 3 semanas');
    final puntos = leerPuntos('* Medir\n\n  Foto \n*\n');
    expect(puntos, [
      {'texto': 'Medir', 'obligatorio': true},
      {'texto': 'Foto', 'obligatorio': false},
    ]);
    expect(leerPuntos(escribirPuntos(puntos)), puntos);
  });

  test('una visita de hoy no está vencida', () {
    final ahora = DateTime(2026, 5, 10, 18);
    expect(estadoVisita('issued', DateTime(2026, 5, 10), ahora), 'Pendiente');
    expect(estadoVisita('issued', DateTime(2026, 5, 9), ahora), 'Vencida');
    expect(estadoVisita('completed', DateTime(2026, 5, 9), ahora), 'Hecha');
  });

  test('describe cuándo avisa', () {
    expect(textoAviso(30), '30 min antes de vencer');
    expect(textoAviso(0), 'Al vencer');
    expect(textoAviso(-120), '2 h después de vencer');
  });
}
