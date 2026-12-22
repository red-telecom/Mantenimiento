import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/material_service.dart';

void main() {
  test('cantidades con coma y sin ceros sobrantes', () {
    expect([100, 12.5, 0.125, 1000].map(cantidadTexto),
        ['100', '12,5', '0,125', '1000']);
  });

  test('solo se leen cantidades sin ambigüedad', () {
    expect(leerCantidad(' 12,5 '), 12.5);
    expect(leerCantidad('12.5'), 12.5);
    for (final malo in ['', '0', '-3', '1.250,5', '1,2345', 'diez']) {
      expect(leerCantidad(malo), isNull, reason: malo);
    }
  });
}
