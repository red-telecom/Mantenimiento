import 'dart:async';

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

  testWidgets('móvil: arrastrar el contenido hacia abajo no cierra ni pierde lo escrito',
      (t) async {
    await abre(t, const Size(390, 800));
    await t.enterText(find.byType(TextField), 'medida');
    await t.dragFrom(
        t.getTopLeft(find.byType(SingleChildScrollView)) + const Offset(5, 5),
        const Offset(0, 700));
    await t.pumpAndSettle();
    expect(find.text('medida'), findsOneWidget);
  });

  for (final descarta in [false, true]) {
    testWidgets(
        'al terminar de guardar con la pregunta ${descarta ? 'contestada' : 'abierta'} se cierra lo que toca',
        (t) async {
      final guardado = Completer<String?>();
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () => mostrarFormulario(c,
                          icono: Icons.edit,
                          titulo: 'Alta',
                          boton: 'Guardar',
                          campos: (_, __) => [const TextField()],
                          enviar: () => guardado.future,
                          luego: () async {}),
                      child: const Text('abrir'))))));
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'x');
      await t.tap(find.text('Guardar'));
      await t.pump();
      await t.tap(find.byTooltip('Cerrar'));
      await t.pump(const Duration(milliseconds: 500));
      if (descarta) {
        await t.tap(find.text('Descartar'));
        await t.pump(); // la ventana aún se está cerrando
      }
      guardado.complete(null);
      await t.pumpAndSettle();
      expect(find.text('Alta'), findsNothing);
      expect(find.text('¿Descartar los cambios?'), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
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
