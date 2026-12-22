import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/conocimiento_service.dart';

void main() {
  test('la cita señala versión y sitio', () {
    expect(cita({'titulo': 'Manual', 'numero': 2, 'ubicacion': 'página 4'}),
        'Manual, versión 2, página 4');
    expect(cita({'titulo': '¿Qué?', 'numero': 1, 'ubicacion': null}),
        '¿Qué?, versión 1');
  });

  test('solo se suben los formatos y tamaños admitidos', () {
    expect(rechazoFichero('Manual.PDF', 10), isNull);
    expect(rechazoFichero('macro.xlsm', 10), isNotNull);
    expect(rechazoFichero('pdf', 10), isNotNull);
    expect(rechazoFichero('a.md', 0), isNotNull);
    expect(rechazoFichero('a.pdf', maximoFichero + 1), isNotNull);
  });

  test('las diferencias marcan lo quitado y lo añadido', () {
    expect(diferencias('a\nb\nc', 'a\nx\nc'),
        [(0, 'a'), (-1, 'b'), (1, 'x'), (0, 'c')]);
    expect(diferencias('a', 'a\nb'), [(0, 'a'), (1, 'b')]);
  });

  test('cada serie se representa por su versión más reciente', () {
    final s = porSeries([
      {'serie': 1, 'numero': 1, 'titulo': 'Zanja'},
      {'serie': 2, 'numero': 1, 'titulo': 'arqueta'},
      {'serie': 1, 'numero': 2, 'titulo': 'Zanja nueva'},
    ]);
    expect([for (final x in s) x.first['titulo']], ['arqueta', 'Zanja nueva']);
  });
}
