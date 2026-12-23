import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/supabase/comunicacion_service.dart';

void main() {
  test('la lista resume el último mensaje', () {
    expect(vistaPrevia(null), 'Sin mensajes');
    expect(
        vistaPrevia({'texto': 'Hola\n  equipo', 'direccion': 'entrante'}), 'Hola equipo');
    expect(
        vistaPrevia({'texto': '', 'adjunto': 'image/jpeg', 'direccion': 'entrante'}),
        'Fotografía');
    expect(vistaPrevia({'texto': 'Ok', 'direccion': 'saliente', 'autor': 'agente'}),
        'Agente: Ok');
    expect(vistaPrevia({'texto': 'Ok', 'direccion': 'saliente', 'autor': 'persona'}),
        'Respuesta: Ok');
  });

  test('el enlace lleva el código al chat de la empresa', () {
    expect(enlaceVinculacion('telegram', '@bot_prueba', 'abc').toString(),
        'https://t.me/bot_prueba?start=abc');
    final w = enlaceVinculacion('whatsapp', '+34 600 000 000', 'abc');
    expect(w.path, '/34600000000');
    expect(w.queryParameters['text'], 'VINCULAR abc');
  });

  test('solo se mandan los filtros puestos', () {
    expect(filtroBandeja({'vista': 'todas', 'canal': null, 'q': '  '}),
        {'vista': 'todas'});
  });

  test('leer otra vez el hilo no repite mensajes y actualiza su estado', () {
    Map<String, dynamic> m(String id, String hora, [String? estado]) =>
        {'id': id, 'creado_en': '2026-12-23T$hora:00+00:00', 'estado': estado};
    final r = juntarMensajes([m('b', '10:05', 'pendiente')],
        [m('a', '10:00'), m('b', '10:05', 'enviado')]);
    expect([for (final x in r) x['id']], ['a', 'b']);
    expect(r.last['estado'], 'enviado');
  });

  test('en la web solo se abre lo que no puede ejecutar nada', () {
    expect(seVeEnNavegador('image/png'), isTrue);
    expect(seVeEnNavegador('audio/ogg'), isTrue);
    expect(seVeEnNavegador('image/svg+xml'), isFalse);
    expect(seVeEnNavegador('text/html'), isFalse);
  });
}
