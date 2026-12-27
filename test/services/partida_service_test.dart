import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/partida_service.dart';

void main() {
  test('lee el catálogo con coma decimal y vuelve a escribirlo igual', () {
    final filas = leerCatalogo(
        '\uFEFFCodigo;Descripcion;Unidad;Precio\r\nA-1;"Uno; con zanja";m;1,5\r\nA-2;Dos;ud;\r\n;;;\r\n');
    expect(filas, [
      {'codigo': 'A-1', 'descripcion': 'Uno; con zanja', 'unidad': 'm', 'precio': '1.5'},
      {'codigo': 'A-2', 'descripcion': 'Dos', 'unidad': 'ud', 'precio': ''},
    ]);
    final texto = escribirCatalogo([
      {...filas.first, 'precio': 1.5},
      {'codigo': '=2+2', 'descripcion': 'Tres', 'unidad': 'ud', 'precio': null},
    ]);
    expect(texto, contains("'=2+2"));
    expect(leerCatalogo(texto).first, filas.first);
    expect(leerCatalogo(texto).last['codigo'], '=2+2');
  });

  test('un precio dudoso no se interpreta', () {
    expect(numero('1.234,56'), isNull);
    expect(numero('12a'), isNull);
    expect(leerCatalogo('codigo;descripcion;unidad;precio\nA;x;m;1.234,56').single['precio'], '1.234,56');
  });

  test('avisa de columnas ajenas, ausentes o repetidas', () {
    for (final t in [
      'codigo;descripcion;unidad;color\nA;x;m;y',
      'codigo;descripcion\nA;x',
      'codigo;codigo;descripcion;unidad\nA;B;x;m',
      'codigo;descripcion;unidad',
    ]) {
      expect(() => leerCatalogo(t), throwsFormatException);
    }
  });

  test('los lados de una regla se escriben y se leen igual', () {
    const lado = [
      {'codigo': 'A', 'cantidad': 1.5},
      {'codigo': 'B', 'cantidad': 1}
    ];
    expect(leerLado(escribirLado(lado)), lado);
    expect(leerLado('A\n\n'), [{'codigo': 'A', 'cantidad': 1}]);
    expect(() => leerLado('A;cero'), throwsFormatException);
    expect(() => leerLado('A;0'), throwsFormatException);
  });

  test('una rectificación enseña solo lo que cambia', () {
    expect(
        cambiosDePartidas([
          {'codigo': 'A', 'cantidad': 1.1},
          {'codigo': 'A', 'cantidad': 2.2},
          {'codigo': 'B', 'cantidad': 3},
        ], [
          {'codigo': 'A', 'cantidad': 3.3},
          {'codigo': 'C', 'cantidad': 1},
        ]),
        ['B: 3 → nada', 'C: nada → 1']);
    expect(lineaPartida({'codigo': 'Q', 'cantidad': 2.5, 'unidad': 'm', 'motivo': 'sin_regla'}),
        'Q: 2,5 m — Ninguna regla la cubre');
  });
}
