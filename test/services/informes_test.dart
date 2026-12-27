import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/informe_service.dart';
import 'package:taskfleet_ops/services/supabase/material_service.dart';

void main() {
  test('cada informe tiene módulo, y filas de tantas celdas como columnas', () {
    expect(moduloDeInforme.keys, informes.keys);
    final filas = {
      'trabajos': {'orden': 'OT-1', 'titulo': '=1+1', 'estado': 'completed'},
      'materiales': {
        'articulo': 'Cable',
        'unidad': 'meter',
        'entregado': 50,
        'devuelto': 0,
        'consumido': 20.5,
        'consumido_contrata': 0,
        'diferencia': 29.5,
      },
      'saldos': {'articulo': 'Cable', 'saldo': 30, 'vendor_id': 'v'},
      'calidad': {'orden': 'OT-1', 'problema': 'Falta algo'},
      'partidas': {'orden': 'OT-1', 'seccion': 'sin_anotar'},
      'auditoria': {
        'momento': '2026-01-02T03:04:00',
        'objeto': 'zonas',
        'accion': 'update',
        'target_id': '1',
      },
    };
    for (final i in informes.keys) {
      final t = tablaInforme(i, [filas[i]!], (id) => id == null ? '' : 'X');
      expect(t[1].length, t[0].length, reason: i);
    }
  });

  test('cantidades con coma y sin fórmulas en el CSV', () {
    final t = tablaInforme(
        'materiales',
        [
          {'orden': '=A1', 'articulo': 'Cable', 'consumido': 20.5}
        ],
        (_) => '');
    expect(t[1].first, "'=A1");
    expect(t[1][t[0].indexOf('Consumido Fibraport')], '20,5');
    expect(t[1][t[0].indexOf('Aviso')], '');
  });

  test('ni saltos de línea ni fórmulas escondidas, y los negativos son números', () {
    final t = tablaInforme(
        'materiales',
        [
          {
            'orden': '\n=A1',
            'articulo': 'x\r\n=HYPERLINK(1)',
            'aviso': 'uno\ndos',
            'diferencia': -5.5,
          }
        ],
        (_) => '@nombre');
    String celda(String c) => t[1][t[0].indexOf(c)];
    expect(celda('Orden'), "'=A1");
    expect(celda('Material'), 'x =HYPERLINK(1)');
    expect(celda('Aviso'), 'uno dos');
    expect(celda('Diferencia'), '-5,5');
    expect(celda('Contrata'), "'@nombre");
  });

  test('el consumo no se confunde con una devolución', () {
    expect(nombreMovimiento({'movement_type': 'consumo', 'origen': 'contrata'}),
        'Consumido (material de la contrata)');
    expect(nombreMovimiento({'movement_type': 'anula_consumo'}),
        'Consumo anulado');
    expect(nombreMovimiento({'movement_type': 'devolucion'}), 'Devuelto');
  });
}
