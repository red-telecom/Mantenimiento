import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/sla_service.dart';

void main() {
  test('lee los tramos de un día', () {
    expect(leerTramos(' '), isEmpty);
    expect(leerTramos('16:00-24:00, 8-14:30'),
        [(desde: 480, hasta: 870), (desde: 960, hasta: 1440)]);
    for (final mal in [
      '8', '14:00-08:00', '08:00-08:00', '08:00-25:00', '24:01-24:02',
      '08:60-10:00', '08:00-12:00, 11:00-13:00', '08:00-12:00,', 'mañana',
    ]) {
      expect(leerTramos(mal), isNull, reason: mal);
    }
    expect(horaDeMinutos(1440), '24:00');
  });

  test('lee y escribe plazos', () {
    expect(leerPlazo('4'), 240);
    expect(leerPlazo('0:30'), 30);
    for (final mal in ['', '0', '0:00', '4:75', '4,5', '-1']) {
      expect(leerPlazo(mal), isNull, reason: mal);
    }
    expect(textoPlazo(270), '4 h 30 min');
    expect(textoPlazo(30), '30 min');
  });
}
