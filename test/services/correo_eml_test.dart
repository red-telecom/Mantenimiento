import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/avisos/correo_eml.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s.replaceAll('\n', '\r\n')));

void main() {
  test('correo con adjunto, asunto codificado y cuerpo quoted-printable', () {
    final c = leerEml(bytes('''
From: Avisos <avisos@operador.example>
Subject: =?utf-8?B?QXZlcsOtYQ==?=
 =?utf-8?Q?_en_nodo?=
Date: Tue, 15 Dec 2026 10:20:30 +0100
Message-ID: <abc@operador.example>
Content-Type: multipart/mixed; boundary="X"

--X
Content-Type: text/plain; charset=utf-8
Content-Transfer-Encoding: quoted-printable

Sin se=C3=B1al =
en la zona.
--X
Content-Type: application/pdf; name="plano.pdf"
Content-Disposition: attachment; filename="plano.pdf"
Content-Transfer-Encoding: base64

aG9sYQ==
--X--
'''));
    expect(c.asunto, 'Avería en nodo');
    expect(c.texto, 'Sin señal en la zona.');
    expect(c.messageId, '<abc@operador.example>');
    expect(c.fecha, DateTime.utc(2026, 12, 15, 9, 20, 30));
    expect(c.adjuntos.single.nombre, 'plano.pdf');
    expect(utf8.decode(c.adjuntos.single.datos), 'hola');
    expect(c.errores, isEmpty);
    expect(proponerAviso(c).origen, 'operador.example');
  });

  test('correo sin identificador de mensaje y solo en HTML', () {
    final c = leerEml(bytes(
        'From: a@b.example\nSubject: Corte\nContent-Type: text/html\n\n<p>Uno &amp; dos</p><style>p{}</style>'));
    expect(c.texto, 'Uno & dos');
    expect(c.messageId, isNull);
  });

  test('un adjunto ilegible se señala sin perder el resto', () {
    final c = leerEml(bytes(
        'Subject: x\nContent-Type: multipart/mixed; boundary=X\n\n--X\nContent-Type: text/plain\n\nbien\n--X\nContent-Type: image/png; name=f.png\nContent-Transfer-Encoding: base64\n\n@@@@\n--X--\n'));
    expect(c.texto, 'bien');
    expect(c.adjuntos, isEmpty);
    expect(c.errores.single, contains('f.png'));
  });

  test('un fichero que no es un correo', () {
    expect(() => leerEml(bytes('hola qué tal')), throwsFormatException);
  });

  test('texto pegado con cabeceras en castellano', () {
    final c = leerPegado('De: Juan <j@operador.example>\nAsunto: Corte\nEnviado: lunes\n\nNo hay servicio.');
    expect((c.asunto, c.texto, c.fecha), ('Corte', 'No hay servicio.', null));
    expect(leerPegado('Solo el texto del aviso').texto, 'Solo el texto del aviso');
  });

  // Un correo ajeno no puede congelar la interfaz: con parseo cuadrático estos no acaban a tiempo.
  test('HTML hostil se lee en tiempo lineal', () {
    for (final cuerpo in ['<' * 300000, '<style>' * 100000]) {
      final reloj = Stopwatch()..start();
      leerEml(bytes('Subject: x\nContent-Type: text/html\n\n$cuerpo'));
      expect(reloj.elapsed, lessThan(const Duration(seconds: 5)));
    }
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('cabeceras plegadas o pegadas enormes', () {
    final reloj = Stopwatch()..start();
    final c = leerEml(bytes('Subject: x\n' + ' mas\n' * 200000 + '\ncuerpo'));
    expect(c.asunto.length, lessThan(20000));
    expect(c.texto, 'cuerpo');
    leerPegado('a ' * 100000);
    expect(reloj.elapsed, lessThan(const Duration(seconds: 5)));
  }, timeout: const Timeout(Duration(seconds: 20)));
}
