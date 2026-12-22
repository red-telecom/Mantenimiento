import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/red_service.dart';

void main() {
  final activos = [
    {'id': 'a', 'codigo': 'A', 'nombre': '=1+1', 'clase': 'nodo', 'tipo_id': 't', 'zona_id': 'z2', 'estado': 'en_servicio', 'latitud': 40.1, 'longitud': -3.1, 'cabecera': true, 'notas': 'Una; dos\n"tres"'},
    {'id': 'b', 'codigo': 'B', 'nombre': 'B', 'clase': 'nodo', 'tipo_id': 't', 'estado': 'en_servicio', 'latitud': 40.2, 'longitud': -3.2, 'cabecera': false},
    {'id': 'c', 'codigo': 'T', 'nombre': 'T', 'clase': 'tramo', 'tipo_id': 't', 'estado': 'previsto', 'origen_id': 'a', 'destino_id': 'b', 'trazado': [[40.1, -3.1], [40.2, -3.2]], 'cabecera': false},
  ];
  final zonas = [
    {'id': 'z1', 'nombre': 'Norte', 'superior_id': null},
    {'id': 'z2', 'nombre': 'Centro', 'superior_id': 'z1'},
  ];
  final filas = filasDeRed(activos, activos, zonas, [{'id': 't', 'nombre': 'FTTH'}]);

  test('lo exportado en CSV se puede volver a importar', () {
    final leidas = leerCsvRed(escribirCsvRed(filas));
    expect(leidas.first, {
      'codigo': 'A', 'nombre': '=1+1', 'clase': 'nodo', 'tipo': 'FTTH', 'zona': 'Norte/Centro', 'estado': 'en_servicio',
      'latitud': '40.1', 'longitud': '-3.1', 'cabecera': true, 'notas': 'Una; dos\n"tres"',
    });
    expect(leidas.last['origen'], 'A');
    expect(leidas.last['trazado'], [[40.1, -3.1], [40.2, -3.2]]);
  });

  test('el CSV no deja fórmulas activas', () {
    expect(escribirCsvRed(filas), contains("'=1+1"));
  });

  test('GeoJSON va y vuelve con las coordenadas en su orden', () {
    final texto = escribirGeoJsonRed(filas);
    expect(texto.replaceAll(RegExp(r'\s'), ''), contains('[-3.1,40.1]'));
    final leidas = leerGeoJsonRed(texto);
    expect(leidas.first['latitud'], 40.1);
    expect(leidas.first['longitud'], -3.1);
    expect(leidas.last['trazado'], [[40.1, -3.1], [40.2, -3.2]]);
  });

  test('explica qué está mal en el fichero', () {
    Matcher dice(String t) => throwsA(isA<FormatException>().having((e) => e.message, 'mensaje', contains(t)));
    expect(() => leerCsvRed('codigo,color\nA,rojo'), dice('color'));
    expect(() => leerCsvRed('nombre\nA'), dice('codigo'));
    expect(() => leerCsvRed('codigo;cabecera\nA;quizá'), dice('Fila 1'));
    expect(() => leerCsvRed('codigo;trazado\nA;40,1 -3'), dice('punto decimal'));
    expect(() => leerGeoJsonRed('{}'), dice('FeatureCollection'));
    expect(leerCsvRed('codigo;latitud;longitud\r\nA;40,5;-3,2').single, {'codigo': 'A', 'latitud': '40.5', 'longitud': '-3.2'});
  });

  test('un tramo sin trazado se dibuja entre sus extremos', () {
    final porId = <Object?, Map<String, dynamic>>{for (final a in activos) a['id']: a};
    expect(puntosDe({...activos.last, 'trazado': null}, porId), [[40.1, -3.1], [40.2, -3.2]]);
    expect(zonaYDentro(zonas, 'z1'), {'z1', 'z2'});
    expect(zonaYDentro([...zonas, {'id': 'o', 'nombre': 'Anillo', 'superior_id': null, 'agrupa': ['z1']}], 'o'), {'o', 'z1', 'z2'});
  });
}
