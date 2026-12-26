import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/screens/settings/puesta_en_marcha_screen.dart';

Map<String, dynamic> requisito(String estado, String titulo,
        {bool obligatorio = true, String? ruta}) =>
    {
      'grupo': 'Grupo',
      'titulo': titulo,
      'porque': 'Porque sí.',
      'detalle': 'Detalle.',
      'ruta': ruta,
      'estado': estado,
      'obligatorio': obligatorio,
    };

void main() {
  testWidgets('cuenta solo lo imprescindible y no da lo manual por cumplido',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: PuestaEnMarchaScreen(
            cargar: () async => [
                  requisito('cumplido', 'Almacén', ruta: '/inventory'),
                  requisito('pendiente', 'Plazos'),
                  requisito('manual', 'Copia externa'),
                  requisito('pendiente', 'Red', obligatorio: false),
                ])));
    await t.pumpAndSettle();
    expect(
        find.text(
            'Imprescindible: 1 comprobados, 1 pendientes y 1 a comprobar a mano.'),
        findsOneWidget);
    expect(find.textContaining('A comprobar a mano · '), findsOneWidget);
    expect(find.textContaining('Sin completar (opcional)'), findsOneWidget);
    expect(find.text('Abrir'), findsOneWidget);
  });

  testWidgets('si falla la comprobación lo dice y deja reintentar', (t) async {
    var veces = 0;
    await t.pumpWidget(MaterialApp(
        home: PuestaEnMarchaScreen(cargar: () async {
      if (veces++ == 0) throw Exception('sin red');
      return [requisito('cumplido', 'Almacén')];
    })));
    await t.pumpAndSettle();
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('Almacén'), findsOneWidget);
  });
}
