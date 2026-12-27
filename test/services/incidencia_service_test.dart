import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taskfleet_ops/services/supabase/incidencia_service.dart';

void main() {
  test('el próximo plazo es el que vence antes sin cumplir', () {
    final plazos = [
      {'objetivo': 'respuesta', 'vence_en': '2027-01-01T08:00:00Z', 'cumplido_en': '2027-01-01T07:00:00Z'},
      {'objetivo': 'definitivo', 'vence_en': '2027-01-03T08:00:00Z', 'cumplido_en': null},
      {'objetivo': 'restablecimiento', 'vence_en': '2027-01-01T12:00:00Z', 'cumplido_en': null},
      {'objetivo': 'en_sitio', 'vence_en': null, 'cumplido_en': null},
    ];
    expect(proximoPlazo(plazos)!['objetivo'], 'restablecimiento');
    expect(proximoPlazo([plazos.first, plazos.last]), isNull);
  });

  test('texto del vencimiento', () {
    final ahora = DateTime(2027, 1, 1, 12);
    String t(Duration d) => textoVencimiento(ahora.add(d), ahora);
    expect(t(const Duration(minutes: 80)), 'Vence en 1 h 20 min');
    expect(t(const Duration(days: -2, hours: -3, minutes: -5)), 'Vencido hace 2 d 3 h');
    expect(t(const Duration(seconds: 20)), 'Vence en menos de un minuto');
    expect(t(const Duration(days: 1)), 'Vence en 1 d');
  });

  test('la asignación dice cuadrilla, persona y contrata', () {
    final Catalogos c = (
      zonas: [],
      tipos: [],
      activos: [],
      proyectos: {},
      personas: {'p': 'Ana'},
      contratas: {'v': 'Obras'},
      cuadrillas: [
        {'id': 'q', 'nombre': 'Norte'}
      ],
      habilidades: {},
    );
    expect(textoAsignacion({}, c), 'Sin asignar');
    expect(
        textoAsignacion(
            {'cuadrilla_id': 'q', 'assigned_to': 'p', 'vendor_id': 'v'}, c),
        'Norte · Ana · Obras');
    expect(textoAsignacion({'cuadrilla_id': 'x'}, c), 'cuadrilla no disponible');
  });

  test('el nombre de un adjunto es válido para el almacén', () {
    final t = DateTime.fromMillisecondsSinceEpoch(5);
    expect(nombreDeAdjunto(r'C:\avisos\Avería nº 3.pdf', t), '5-Aver_a_n_3.pdf');
    expect(nombreDeAdjunto('../../x.eml', t), '5-x.eml');
  });

  test('la búsqueda ignora tildes y mayúsculas', () {
    expect(coincide('ALAVA nodo', ['Nodo 3', 'Álava', null]), isTrue);
    expect(coincide('', ['x']), isTrue);
    expect(coincide('nodo 4', ['Nodo 3']), isFalse);
  });

  test('los cambios que cortan o retoman el trabajo piden motivo', () {
    expect(pideMotivo('en_curso', 'en_pausa'), isTrue);
    expect(pideMotivo('cerrada', 'en_curso'), isTrue);
    expect(pideMotivo('en_pausa', 'en_curso'), isFalse);
    expect(pideMotivo('restablecida', 'cerrada'), isFalse);
  });
  test('repetir un alta cuya respuesta se perdió no la duplica', () async {
    var cambios = 0;
    Future<void> alta(String? codigo, [String indice = 'incidencias_pkey']) =>
        altaSinDuplicar(() async {
          if (codigo != null) {
            throw PostgrestException(
                message: 'duplicate key value violates unique constraint "$indice"',
                code: codigo);
          }
        }, () async => cambios++);
    await alta(null);
    expect(cambios, 0);
    await alta('23505');
    expect(cambios, 1);
    await expectLater(alta('42501'), throwsA(isA<PostgrestException>()));
    // Otra persona convirtió antes ese ticket: no se da por creada.
    await expectLater(
        alta('23505', 'incidencias_ticket'), throwsA(isA<PostgrestException>()));
    expect(cambios, 1);
  });

  test('avisa si el plazo guardado se calculó con otros datos', () {
    final guardada = {
      'sla_estado': 'ok',
      'zona_id': 'z',
      'tipo_id': null,
      'prioridad': 'normal',
      'inicio_en': '2027-01-11T09:00:00+00:00',
    };
    final igual = {...guardada, 'inicio_en': '2027-01-11T09:00:00.000Z'};
    expect(plazoDeOtrosDatos(guardada, igual), isFalse);
    expect(plazoDeOtrosDatos(guardada, {...igual, 'prioridad': 'alta'}), isTrue);
    expect(plazoDeOtrosDatos(guardada, {...igual, 'inicio_en': '2027-01-11T08:00:00Z'}), isTrue);
    expect(plazoDeOtrosDatos({...guardada, 'sla_estado': 'sin_politica'}, {...igual, 'prioridad': 'alta'}), isFalse);
  });
}
