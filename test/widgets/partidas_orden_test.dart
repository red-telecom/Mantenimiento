import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/screens/work_orders/partidas_orden.dart';
import 'package:taskfleet_ops/services/supabase/incidencia_service.dart';
import 'package:taskfleet_ops/services/supabase/partida_service.dart';
import 'package:taskfleet_ops/services/supabase/zona_service.dart';

class _Servicio extends Fake implements PartidaService {
  bool falla = true;

  @override
  Future<List<Fila>> ejecutadas(String orden) async =>
      falla ? throw Exception('sin red') : [];
  @override
  Future<List<Fila>> equivalencias() async => [];
  @override
  Future<List<Fila>> catalogos() async => [];
}

void main() {
  testWidgets('no da las partidas por vistas si no se han podido leer',
      (tester) async {
    final servicio = _Servicio();
    var vistas = 0;
    const Catalogos vacios = (
      zonas: [],
      tipos: [],
      activos: [],
      proyectos: {},
      personas: {},
      contratas: {},
      cuadrillas: [],
      habilidades: {},
    );
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PartidasOrden(
                servicio: servicio,
                orden: const {'id': 'o'},
                gestiona: true,
                escribe: true,
                catalogos: vacios,
                alMostrar: () => vistas++,
                luego: () async {}))));
    await tester.pumpAndSettle();
    expect(vistas, 0);

    servicio.falla = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(vistas, 1);
    expect(find.text('No se han anotado partidas.'), findsOneWidget);
  });
}
