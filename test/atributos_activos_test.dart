import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/screens/work_orders/ficha_formulario.dart';
import 'package:taskfleet_ops/services/supabase/ficha_service.dart';

void main() {
  final tipos = [
    {
      'id': 'ftth',
      'atributos': [
        {'clave': 'fibras', 'texto': 'Fibras', 'clase': 'numero', 'obligatorio': true}
      ]
    },
    {
      'id': 'cto',
      'superior_id': 'ftth',
      'atributos': [
        {'clave': 'fabricante', 'texto': 'Fabricante', 'clase': 'texto', 'obligatorio': false}
      ]
    },
  ];

  test('un subtipo pide los datos de su tipo y los suyos', () {
    expect(atributosDe(tipos, 'cto').map((c) => c['clave']),
        ['fibras', 'fabricante']);
    expect(atributosDe(tipos, 'ftth').length, 1);
    expect(atributosDe(tipos, null), isEmpty);
  });

  test('un número admite coma y avisa si está mal escrito', () {
    final campos = atributosDe(tipos, 'cto');
    final textos = {
      'fibras': TextEditingController(text: '47,5'),
      'fabricante': TextEditingController(text: ' '),
    };
    expect(leerDatos(campos, textos, {}).$1, {'fibras': 47.5});
    textos['fibras']!.text = 'muchas';
    expect(leerDatos(campos, textos, {}).$2, 'Fibras');
  });
}
