import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/services/avisos/correo_eml.dart';

void main() {
  test('un mensaje de una conversación propone el aviso sin inventar el identificador', () {
    final correo = avisoDeMensaje({
      'id': 'm1',
      'canal': 'correo',
      'texto': 'Sin luz',
      'creado_en': '2026-12-25T10:00:00+00:00',
      'correo': {'asunto': 'Corte', 'de': 'noc@operador.example', 'mensaje_id': '<a@x>'},
    });
    expect(correo.esCorreo, isTrue);
    expect(correo.correo.messageId, '<a@x>');
    expect(proponerAviso(correo.correo),
        (origen: 'operador.example', asunto: 'Corte', contenido: 'Sin luz'));

    final chat = avisoDeMensaje({'id': 'm2', 'canal': 'whatsapp', 'texto': 'Sin luz'});
    expect(chat.esCorreo, isFalse);
    expect(chat.correo.messageId, 'com:m2');
    expect(proponerAviso(chat.correo).origen, '');
  });
}
