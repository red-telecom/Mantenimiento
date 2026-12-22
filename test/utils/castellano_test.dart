import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/utils/currency_utils.dart';
import 'package:taskfleet_ops/utils/etiquetas.dart';
import 'package:taskfleet_ops/utils/project_terminology.dart';

void main() {
  test('los valores internos se muestran en castellano', () {
    expect(etiqueta('in_progress'), 'En curso');
    expect(etiqueta('purchaseOrder'), 'Pedido de compra');
    expect(etiqueta('valor_nuevo'), 'Valor nuevo');
    expect(etiqueta(''), '');
  });

  test('los importes usan euros y formato español', () {
    expect(importe(1234567.5).replaceAll('\u00a0', ' '), '1.234.567,50 €');
    expect(importe(20, 0).replaceAll('\u00a0', ' '), '20 €');
  });

  test('la terminología de proyectos se pasa a singular', () {
    expect(singularProjectTerminology('Proyectos'), 'Proyecto');
    expect(singularProjectTerminology('Actuaciones'), 'Actuación');
    expect(substituteProjectTerminology('Resumen de proyectos', 'Obras'), 'Resumen de obras');
  });
}
