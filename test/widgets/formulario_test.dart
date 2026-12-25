import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/screens/settings/configuracion_comun.dart';

/// MR-041 y MR-046: lo escrito en una ventana no se pierde por un toque fuera, por Esc o por «atrás».
void main() {
  Future<void> abre(WidgetTester t, Size pantalla) async {
    t.view.physicalSize = pantalla;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => pedirTexto(c, 'Nota', 'Texto'),
                    child: const Text('abrir'))))));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
  }

  for (final (nombre, pantalla) in [
    ('escritorio', const Size(1200, 800)),
    ('móvil', const Size(390, 800)),
  ]) {
    testWidgets('$nombre: sin tocar nada se cierra sin preguntar', (t) async {
      await abre(t, pantalla);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.text('Nota'), findsNothing);
    });

    testWidgets('$nombre: con algo escrito se pregunta', (t) async {
      await abre(t, pantalla);
      await t.enterText(find.byType(TextField), 'medida');
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.text('¿Descartar los cambios?'), findsOneWidget);
      await t.tap(find.text('Seguir editando'));
      await t.pumpAndSettle();
      expect(find.text('medida'), findsOneWidget);
      await t.binding.handlePopRoute(); // «atrás»
      await t.pumpAndSettle();
      await t.tap(find.text('Descartar'));
      await t.pumpAndSettle();
      expect(find.text('Nota'), findsNothing);
    });
  }

  testWidgets('Esc también pregunta', (t) async {
    await abre(t, const Size(1200, 800));
    await t.enterText(find.byType(TextField), 'medida');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
  });
}
