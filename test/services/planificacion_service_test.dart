import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/planificacion_service.dart';

void main() {
  test('la semana empieza en lunes también en domingo', () {
    expect(lunesDe(DateTime(2027, 1, 3, 15)), DateTime(2026, 12, 28));
    expect(lunesDe(DateTime(2026, 12, 28)), DateTime(2026, 12, 28));
  });

  test('las órdenes se colocan una detrás de otra según lo que duran', () {
    final cambios = encadenar([
      {'id': '1', 'estimated_hours': 1.5},
      {'id': '2', 'scheduled_start': '2027-01-01T08:00:00Z', 'scheduled_end': '2027-01-01T11:00:00Z'},
      {'id': '3'},
    ], 'c', DateTime(2027, 1, 11, 8));
    expect([for (final c in cambios) (c.inicio.hour, c.inicio.minute)], [(8, 0), (9, 30), (12, 30)]);
    expect(cambios.last.fin, DateTime(2027, 1, 11, 14, 30));
  });
}
