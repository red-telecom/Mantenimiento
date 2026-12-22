import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/zona_service.dart';

void main() {
  test('las zonas se listan en árbol y conservan el orden de entrada', () {
    final arbol = enArbol([
      {'id': 'l', 'superior_id': 'p', 'nombre': 'Localidad'},
      {'id': 'o', 'superior_id': null, 'nombre': 'Operativa'},
      {'id': 'p', 'superior_id': 'c', 'nombre': 'Provincia'},
      {'id': 'c', 'superior_id': null, 'nombre': 'Comunidad'},
    ]);
    expect([for (final n in arbol) (n.fila['id'], n.profundidad)],
        [('o', 0), ('c', 0), ('p', 1), ('l', 2)]);
  });
}
