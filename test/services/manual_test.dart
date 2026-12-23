import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taskfleet_ops/services/manual.dart';
import 'package:taskfleet_ops/widgets/ayuda/articulo.dart';
import 'package:taskfleet_ops/widgets/ayuda/guiame.dart';
import 'package:taskfleet_ops/widgets/forms/stacked_field.dart';

Manual manual([bool Function(String, String)? puede]) => Manual(
    jsonDecode(
        File('supabase/functions/_shared/manual.json').readAsStringSync()),
    puede ?? (_, __) => true);

void main() {
  test('encuentra la tarea con las palabras de quien pregunta', () {
    final m = manual();
    for (final (pregunta, id) in [
      ('¿Cómo creo una incidencia?', 'crear-incidencia'),
      ('cambiar la contraseña', 'cambiar-contrasena'),
      ('trabajar sin cobertura', 'trabajar-sin-cobertura'),
      ('vincular WhatsApp', 'vincular-mi-canal'),
      ('CUADRILLAS', 'gestionar-cuadrillas'),
    ]) {
      expect(m.buscar(pregunta).take(3).map((a) => a.id), contains(id),
          reason: pregunta);
    }
    expect(m.buscar('zzz inexistente'), isEmpty);
    expect(m.buscar('  '), isEmpty);
  });

  test('no aparece lo que el perfil no puede hacer', () {
    final m = manual((modulo, nivel) => modulo == 'work_orders');
    expect(m.articulos.keys, contains('crear-incidencia'));
    expect(m.articulos.keys, isNot(contains('conectar-proveedor-ia')));
    expect(m.articulos.keys, isNot(contains('invitar-persona')));
    expect(m.buscar('proveedor de inteligencia artificial').map((a) => a.id),
        isNot(contains('conectar-proveedor-ia')));
    expect(m.novedades.map((n) => n.articulo).nonNulls,
        everyElement(isIn(m.articulos.keys)));
  });

  test('propone primero los artículos de la pantalla abierta', () {
    final m = manual();
    expect(m.dePantalla(Uri.parse('/incidents/abc')).first.modulo,
        'incidencias');
    expect(m.dePantalla(Uri.parse('/settings/sla')).first.id, 'configurar-sla');
    expect(m.dePantalla(Uri.parse('/')).first.modulo, 'panel');
  });

  test('una pantalla con pestaña solo es la misma si coincide', () {
    expect(enPantalla(Uri.parse('/inventory'), '/inventory?tab=warehouses'),
        isFalse);
    expect(
        enPantalla(Uri.parse('/inventory?tab=warehouses&x=1'),
            '/inventory?tab=warehouses'),
        isTrue);
  });

  testWidgets('cada artículo se pinta entero en un móvil', (tester) async {
    tester.view.physicalSize = const Size(360, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = manual();
    for (final a in m.articulos.values) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: VistaArticulo(
                      manual: m,
                      articulo: a,
                      alGuiar: () {},
                      alIr: (_) {},
                      alAbrir: (_) {})))));
      expect(tester.takeException(), isNull, reason: a.id);
      expect(find.text(a.pasos.last.texto), findsWidgets);
    }
  });

  test('a quien solo ve su trabajo no se le ofrece gestionar', () {
    final m = manual((modulo, nivel) => nivel != 'gestiona');
    expect(m.articulos.keys, contains('atender-orden'));
    expect(m.articulos.keys, isNot(contains('crear-incidencia')));
  });

  testWidgets('con el teclado se llega al campo, no a su rótulo',
      (tester) async {
    final campo = FocusNode(), otro = FocusNode(), boton = FocusNode();
    await tester.pumpWidget(MaterialApp(
        home: SelectionArea(
            child: Scaffold(
                body: Column(children: [
      StackedField(label: 'Título', child: TextField(focusNode: campo)),
      TextField(
          focusNode: otro,
          decoration: const InputDecoration(labelText: 'Causa')),
      ElevatedButton(
          focusNode: boton, onPressed: () {}, child: const Text('Crear')),
    ])))));
    for (final (rotulo, nodo) in [
      ('Título', campo),
      ('Causa', otro),
      ('Crear', boton)
    ]) {
      focoDe(buscarControl(rotulo).last)!.requestFocus();
      await tester.pump();
      expect(nodo.hasFocus, isTrue, reason: rotulo);
    }
  });

  testWidgets('la guía lleva a la pantalla, señala el control y no lo pulsa',
      (tester) async {
    var pulsado = 0;
    final m = manual();
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (c, _) => Scaffold(
              body: TextButton(
                  onPressed: () =>
                      guiame(c, m, m.articulos['crear-incidencia']!),
                  child: const Text('empezar')))),
      GoRoute(
          path: '/incidents',
          builder: (_, __) => Scaffold(
              body: ElevatedButton(
                  onPressed: () => pulsado++,
                  child: const Text('Incidencia')))),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('empezar'));
    await tester.pump();
    await tester.tap(find.text('Ir a Incidencias'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('marco')), findsOneWidget);
    expect(pulsado, 0);

    // El segundo paso necesita la ventana que no se ha abierto: lo dice y ofrece el artículo.
    await tester.tap(find.text('Paso siguiente'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 250)));
      await tester.pump(const Duration(milliseconds: 350));
    }
    expect(find.textContaining('No encuentro'), findsOneWidget);
    expect(find.text('Ver el artículo'), findsOneWidget);
    await tester.tap(find.byTooltip('Salir de la guía'));
    await tester.pump();
    expect(find.byType(Guia), findsNothing);
  });
}
