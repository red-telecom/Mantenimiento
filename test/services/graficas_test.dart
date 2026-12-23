import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/screens/operaciones/graficas.dart';

void main() {
  test('el eje acaba en un número redondo y nunca se queda corto', () {
    for (final (maximo, tope) in [
      (0, 4), (4, 4), (5, 8), (9, 20), (41, 80), (201, 400), //
    ]) {
      expect(topeEje(maximo), tope);
    }
  });

  for (final tamano in const [Size(360, 1600), Size(1440, 1600)]) {
    testWidgets(
        'las gráficas caben en ${tamano.width.toInt()}, también sin datos',
        (tester) async {
      tester.view.physicalSize = tamano;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var pulsada = 0;
      for (final valores in [
        const <int>[],
        const [0],
        List.generate(30, (i) => i % 7),
        const [1200, 3],
      ]) {
        final tramos = [
          for (final v in valores)
            (
              eje: '23/12',
              nombre: '23/12/2026',
              entradas: v,
              restablecidas: v ~/ 2,
              pendientes: v
            ),
        ];
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: ListView(children: [
          IntrinsicHeight(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Expanded(
                    child: Tarjeta(
                        titulo: 'Averías sin restablecer',
                        child: Column(children: [
                          const Cifra('123 h 45 min', alerta: true),
                          const Diferencia('3 más que hace 30 días',
                              sube: true, mejora: false),
                          Tendencia(valores),
                        ]))),
                const Expanded(
                    child: Tarjeta(
                        titulo: 'Plazos cumplidos',
                        child: Medidor(.85, centro: '85 %'))),
              ])),
          const Medidor(null, centro: '–'),
          if (tramos.isNotEmpty) Columnas(tramos),
          Barra(
              nombre: 'Plazo vencido',
              cifra: '2',
              partes: const [(2, Colors.red), (0, Colors.blue)],
              tope: 5,
              elegida: false,
              alPulsar: () => pulsada++),
          const Barra(
              nombre: 'Nada', cifra: '0', partes: [(0, Colors.red)], tope: 0),
          const Barra(
              nombre: 'Se pasa de la jornada',
              cifra: '10 de 8 h',
              partes: [(10, Colors.red)],
              tope: 8),
        ]))));
        expect(tester.takeException(), isNull, reason: '$valores');
      }
      await tester.tap(find.text('Plazo vencido'));
      expect(pulsada, 1);
    });
  }
}
