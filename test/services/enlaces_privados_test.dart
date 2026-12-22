import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taskfleet_ops/services/supabase/enlaces_privados.dart';

void main() {
  const base = 'https://api.example.com';
  const foto =
      '$base/storage/v1/object/public/project-images/e1/mi%20foto.jpg';
  const ajena = '$base/storage/v1/object/public/project-images/e2/no.jpg';
  const logo = '$base/storage/v1/object/public/workspace-logos/e1/l.png';
  late List<http.Request> pedidas;
  late DateTime reloj;

  EnlacesPrivados cliente() => EnlacesPrivados(
        base,
        ahora: () => reloj,
        cliente: MockClient((r) async {
          pedidas.add(r);
          if (r.url.path.contains('/object/sign/')) {
            return http.Response(
              jsonEncode([
                for (final p in jsonDecode(r.body)['paths'] as List)
                  (p as String).startsWith('e1/')
                      ? {
                          'path': p,
                          'signedURL':
                              '/object/sign/project-images/${Uri.encodeFull(p)}?token=t${pedidas.length}.a-b_c'
                        }
                      : {'path': p, 'signedURL': null, 'error': 'no'},
              ]),
              200,
            );
          }
          return http.Response.bytes(
            utf8.encode(
                jsonEncode([{'nombre': 'Señal', 'a': foto, 'b': ajena, 'c': logo}])),
            200,
          );
        }),
      );

  setUp(() {
    pedidas = [];
    reloj = DateTime(2026);
  });

  final filas = Uri.parse('$base/rest/v1/projects');
  Map<String, String> sesion(String s) => {'Authorization': 'Bearer $s'};

  test('firma solo lo autorizado y con las credenciales de la petición',
      () async {
    final r = await cliente().get(filas, headers: sesion('uno'));
    final fila = (jsonDecode(utf8.decode(r.bodyBytes)) as List).single as Map;
    expect(fila['nombre'], 'Señal');
    expect(fila['a'],
        '$base/storage/v1/object/sign/project-images/e1/mi%20foto.jpg?token=t2.a-b_c');
    expect(fila['b'], ajena);
    expect(fila['c'], logo);
    expect(jsonDecode(pedidas[1].body)['paths'], ['e1/mi foto.jpg', 'e2/no.jpg']);
    expect(pedidas[1].headers['authorization'], 'Bearer uno');
  });

  test('reutiliza el enlace, lo renueva al envejecer y al cambiar de sesión',
      () async {
    final c = cliente();
    int firmas() => pedidas.where((p) => p.url.path.contains('/sign/')).length;
    Future<String> enlace(String s) async => (jsonDecode(
            utf8.decode((await c.get(filas, headers: sesion(s))).bodyBytes))
        as List)[0]['a'] as String;
    final primero = await enlace('uno');
    expect(await enlace('uno'), primero);
    reloj = reloj.add(const Duration(hours: 3));
    expect(await enlace('uno'), isNot(primero));
    final antes = firmas();
    await enlace('dos');
    expect(firmas(), antes + 1);
  });

  test('al guardar se recupera la dirección estable', () async {
    final c = cliente();
    final firmada = await c.firmar(foto);
    expect(firmada, isNot(foto));
    await c.patch(filas, body: jsonEncode({'photo_url': firmada, 'x': 1}));
    expect(jsonDecode(pedidas.singleWhere((p) => p.method == 'PATCH').body), {'photo_url': foto, 'x': 1});
  });
}
