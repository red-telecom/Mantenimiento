import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskfleet_ops/services/campo/cola_campo.dart';
import 'package:taskfleet_ops/theme/theme.dart';

import '../test/services/cola_campo_test.dart' show ServidorFalso;
import '../test/utils/fuente_test.dart' show muestra;

/// En un Android de verdad: la cola sin cobertura guarda en el dispositivo y la letra dibuja los símbolos.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('lo hecho sin cobertura queda en el dispositivo y se envía una vez', () async {
    final servidor = ServidorFalso();
    Future<ColaCampo> abre() async {
      await (await SharedPreferences.getInstance()).reload(); // se lee de Android, no de la memoria
      final c = ColaCampo(servidor);
      await c.cambiarUsuario('prueba');
      return c;
    }

    var c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    await c.anotar('o1', 'nota', {'texto': 'Atenuación −18,5 dBm'});
    await c.anotar('o1', 'foto', {}, foto: Uint8List.fromList([0xff, 0xd8, 0xff, 1, 2, 3]));
    await c.sincronizar();
    expect(c.pendientes, 2);

    c = await abre();
    expect(c.pendientes, 2);
    servidor.red = true;
    await c.sincronizar(empresa: 'e');
    expect(c.pendientes, 0);
    expect([for (final o in servidor.aplicadas.values) o['tipo']], ['nota', 'foto']);
    expect((await abre()).pendientes, 0);
  });

  testWidgets('la letra se ve con todos sus símbolos', (t) async {
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      // La muestra de glifos es contenido, no la barra oscura.
      theme: AppTheme.build(darkChrome: false),
      home: Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const Text('👍 ❤ 🎉 📎 👷', style: TextStyle(fontSize: 24)),
            for (final (peso, cursiva) in [
              (FontWeight.w400, false),
              (FontWeight.w400, true),
              (FontWeight.w500, false),
              (FontWeight.w600, false),
              (FontWeight.w700, false),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(muestra,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: peso,
                        fontStyle: cursiva ? FontStyle.italic : null)),
              ),
          ]),
        ),
      ),
    ));
    await t.pumpAndSettle();
    // Tiempo para la captura que hace la CI desde fuera.
    await Future<void>.delayed(const Duration(seconds: 20));
  });
}
