import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/operaciones_service.dart';

void main() {
  test('el cumplimiento no se redondea a favor ni inventa un porcentaje', () {
    expect(textoCumplimiento(999, 1000), '99 % (999 de 1000)');
    expect(textoCumplimiento(0, 0), 'Sin plazos medidos');
    expect(textoMinutos(125), '2 h 5 min');
    expect(textoMinutos(null), 'Sin datos');
  });
}
