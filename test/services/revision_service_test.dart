import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/revision_service.dart';

void main() {
  const campo = {'clave': 'pot', 'texto': 'Potencia', 'clase': 'numero', 'maximo': -8};

  test('solo señala hechos que constan', () {
    final orden = <String, dynamic>{
      'tipo_id': 'a',
      'incidencias': {'tipo_id': 'b', 'realidad_observada': 'Arqueta rota'},
      'orden_fichas': [
        {'nombre': 'Parte', 'uso': 'parte', 'estado': 'entregada', 'campos': [campo], 'respuestas': {'pot': -5}},
      ],
    };
    final d = diferenciasDeRevision(orden);
    expect(d.length, 3);
    expect(d[0], contains('Arqueta rota'));
    expect(d[2], contains('fuera de límites'));
  });

  test('avisa de que no hay parte y lee la revisión sola o en lista', () {
    expect(diferenciasDeRevision({}), ['La orden no tiene parte de ejecución.']);
    expect(revisionDe({'orden_revisiones': {'estado': 'pendiente'}})?['estado'], 'pendiente');
    expect(revisionDe({'orden_revisiones': <Object?>[]}), isNull);
  });
}
