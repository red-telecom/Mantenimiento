import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/ia_service.dart';
import 'package:taskfleet_ops/services/supabase/red_service.dart';

void main() {
  test('un importe pequeño no se muestra como cero', () {
    expect(euros(0), '0,00 €');
    expect(euros(1234.5), '1.234,50 €');
    expect(euros(0.0123), '0,0123 €');
    expect(euros(0.000042), '0,000042 €');
    expect(euros(null), '—');
  });

  test('el CSV de administración no lleva coste ni multiplicador', () {
    final o = {
      'id': '1',
      'funcion': 'consulta',
      'gestion': 'operador',
      'tipo': 'openrouter',
      'modelo': '=FORMULA()',
      'coste_estado': 'definitivo',
      'importe': 0.03,
      'coste': 0.01,
      'multiplicador': 3,
    };
    final sin = filasConsumo([o], economia: false, seguro: sinFormula);
    expect(sin.first, isNot(contains('Multiplicador')));
    expect(sin.last, isNot(contains('0,01')));
    expect(sin.last, contains('0,03'));
    expect(sin.last, contains("'=FORMULA()"));
    expect(sin.first.length, sin.last.length);
    final con = filasConsumo([o], economia: true, seguro: sinFormula);
    expect(con.first, contains('Multiplicador'));
    expect(con.last, contains('0,01'));
    expect(con.first.length, con.last.length);
  });

  test('la imagen se reconoce por su contenido', () {
    Uint8List b(List<int> x) => Uint8List.fromList([...x, ...List.filled(12, 0)]);
    expect(tipoDeImagen(b([0xFF, 0xD8, 0xFF])), 'image/jpeg');
    expect(tipoDeImagen(b([0x89, 0x50, 0x4E, 0x47])), 'image/png');
    expect(tipoDeImagen(b('%PDF-1.7'.codeUnits)), isNull);
    expect(tipoDeImagen(Uint8List(3)), isNull);
  });
}
