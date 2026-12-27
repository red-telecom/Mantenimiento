import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskfleet_ops/providers/auth_provider.dart';
import 'package:taskfleet_ops/services/manual.dart';
import 'package:taskfleet_ops/widgets/ayuda/formacion.dart';

void main() {
  testWidgets('el recorrido del perfil guarda lo practicado', (t) async {
    SharedPreferences.setMockInitialValues({});
    final m = Manual(
        jsonDecode(
            File('supabase/functions/_shared/manual.json').readAsStringSync()),
        (_, __) => true);
    await t.pumpWidget(Provider<AuthProvider?>.value(
      value: null,
      child: MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: Formacion(
                      manual: m,
                      perfil: 'tecnico',
                      alElegir: (_) {},
                      alAbrir: (_) {})))),
    ));
    await t.pumpAndSettle();
    final total = m.formacion['tecnico']!.length;
    expect(find.text('Practicadas 0 de $total'), findsOneWidget);
    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    expect(find.text('Practicadas 1 de $total'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getStringList('formacion_'),
        [m.formacion['tecnico']!.first.id]);
  });

  test('quien no puede usar una función no la tiene en su formación', () {
    final m = Manual(
        jsonDecode(
            File('supabase/functions/_shared/manual.json').readAsStringSync()),
        (modulo, nivel) => modulo == 'work_orders');
    expect(m.formacion['administracion']!.map((a) => a.id),
        isNot(contains('puesta-en-marcha')));
    expect(m.formacion['tecnico']!.map((a) => a.id), contains('atender-orden'));
  });
}
