import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taskfleet_ops/services/campo/cola_campo.dart';
import 'package:taskfleet_ops/services/supabase/ficha_service.dart';
import 'package:taskfleet_ops/services/supabase/preventivo_service.dart';

class ServidorFalso implements ServidorCampo {
  bool red = true;
  final aplicadas = <Object?, Map<String, dynamic>>{};
  final intentos = <Object?>[];
  final rechazos = <String, String>{}; // tipo → código
  bool pierdeRespuesta = false;
  String estado = 'issued';
  final empresas = <String>[];
  Map<String, Object?> otro = {}; // lo que otra persona dejó en el punto
  Map<String, Object?> otraFicha = {};

  @override
  Future<List<Map<String, dynamic>>> ordenes(String empresa, String usuario) async {
    if (!red) throw const SocketException('sin red');
    return [
      {
        'id': 'o1',
        'number': 'OT-1',
        'title': 'Corte',
        'status': estado,
        'orden_notas': [],
        'orden_asignaciones': [
          {'estado': 'pendiente'}
        ],
        'orden_fichas': [
          {'id': 'f1', 'obligatoria': true, 'estado': 'borrador', 'respuestas': {}, ...otraFicha}
        ],
        'visitas_preventivas': {
          'visita_puntos': [
            {'id': 'p1', 'resultado': null, ...otro}
          ]
        },
      }
    ];
  }

  @override
  Future<void> enviar(String empresa, Map<String, dynamic> op, Uint8List? foto) async {
    if (!red) throw const SocketException('sin red');
    intentos.add(op['clave']);
    empresas.add(empresa);
    final codigo = rechazos[op['tipo']];
    if (codigo != null) throw PostgrestException(message: 'La orden ha cambiado', code: codigo);
    aplicadas[op['clave']] = op;
    if (op['tipo'] == 'estado') estado = (op['datos'] as Map)['hasta'] as String;
    if (pierdeRespuesta) {
      pierdeRespuesta = false;
      throw TimeoutException('se perdió la respuesta');
    }
  }
}

class CarpetaFalsa extends PathProviderPlatform {
  CarpetaFalsa(this.ruta);
  final String ruta;

  @override
  Future<String?> getApplicationSupportPath() async => ruta;
}

/// El primer guardado en el dispositivo tarda y falla.
class FallaUnaVez extends InMemorySharedPreferencesStore {
  FallaUnaVez() : super.empty();

  bool _falla = true;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!_falla) return super.setValue(valueType, key, value);
    _falla = false;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ServidorFalso servidor;
  var ahora = DateTime(2027, 1, 11, 9);

  Future<ColaCampo> abre([String usuario = 'ana']) async {
    final c = ColaCampo(servidor, ahora: () => ahora);
    await c.cambiarUsuario(usuario);
    return c;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    servidor = ServidorFalso();
    ahora = DateTime(2027, 1, 11, 9);
  });

  test('sin red se guarda, sobrevive a un reinicio y se envía una sola vez y en orden', () async {
    var c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    await c.anotar('o1', 'estado', {'desde': 'issued', 'hasta': 'in_progress'});
    await c.anotar('o1', 'nota', {'texto': '-18 dBm'});
    await c.sincronizar();
    expect(c.conectado, isFalse);
    expect(c.ordenes.single['status'], 'in_progress');
    expect((c.ordenes.single['orden_notas'] as List).single['pendiente'], isTrue);

    c = await abre(); // se cerró la aplicación
    expect(c.pendientes, 2);
    expect(c.ordenes.single['status'], 'in_progress');
    servidor.red = true;
    servidor.pierdeRespuesta = true;
    await c.sincronizar(); // llega, pero se pierde la respuesta
    expect(c.pendientes, 2);
    await c.sincronizar();
    expect(c.pendientes, 0);
    expect([for (final o in servidor.aplicadas.values) o['tipo']], ['estado', 'nota']);
    expect(servidor.intentos.toSet().length, 2); // el reenvío lleva la misma clave
  });

  test('abrir la sesión dos veces a la vez no pierde lo pendiente', () async {
    var c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    await c.anotar('o1', 'nota', {'texto': 'x'});
    await c.sincronizar();
    c = ColaCampo(servidor, ahora: () => ahora);
    unawaited(c.cambiarUsuario('ana'));
    unawaited(c.cambiarUsuario('ana'));
    await c.sincronizar(empresa: 'e');
    expect(c.pendientes, 1);
    expect((await abre()).pendientes, 1);
  });

  test('un conflicto detiene lo de esa orden, conserva las notas y lo decide la persona', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    await c.anotar('o1', 'estado', {'desde': 'issued', 'hasta': 'in_progress'});
    await c.anotar('o1', 'estado', {'desde': 'in_progress', 'hasta': 'completed'});
    await c.anotar('o1', 'nota', {'texto': 'x'});
    await c.sincronizar();
    servidor
      ..red = true
      ..rechazos['estado'] = '23514';
    await c.sincronizar();
    expect(c.operaciones.first['error'], 'La orden ha cambiado');
    expect([for (final o in servidor.aplicadas.values) o['tipo']], ['nota']);
    expect(c.pendientes, 2);
    servidor.rechazos.clear();
    await c.reintentar(c.operaciones.first['clave'] as String);
    expect(c.pendientes, 0);
    expect(servidor.estado, 'completed');
  });

  test('al salir se borran las órdenes; lo pendiente solo lo recupera su autor', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    await c.anotar('o1', 'nota', {'texto': 'x'});
    await c.sincronizar();
    await c.cambiarUsuario(null);
    expect(c.ordenes, isEmpty);
    await c.cambiarUsuario('luis');
    expect(c.pendientes, 0);
    await c.cambiarUsuario('ana');
    expect(c.pendientes, 1);
    expect(c.ordenes, isEmpty);
    expect(c.guardado, isNull);
  });

  test('sin contacto durante días deja de enseñar las órdenes', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    ahora = ahora.add(caducidadCampo + const Duration(minutes: 1));
    expect(c.caducada, isTrue);
    expect(c.ordenes, isEmpty);
  });

  test('distingue lo que hay que reintentar de lo que se rechaza', () {
    expect(motivoDeRechazo(const SocketException('x')), isNull);
    expect(motivoDeRechazo(const PostgrestException(message: 'JWT expired', code: 'PGRST301')), isNull);
    expect(motivoDeRechazo(const PostgrestException(message: 'Bad gateway', code: '502')), isNull);
    expect(motivoDeRechazo(const PostgrestException(message: 'x', code: '42501')), contains('a tu cargo'));
    expect(motivoDeRechazo(const PostgrestException(message: 'violates check', code: '23514')), 'El servidor no admite este cambio.');
  });

  test('una ficha entregada sin red deja de faltar y se envía después de lo anterior', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    expect(fichasPorEntregar(c.ordenes.single), 1);
    servidor.red = false;
    final clave = await c.anotar('o1', 'nota', {'texto': 'x'});
    expect(clave, c.operaciones.single['clave']);
    await c.anotar('o1', 'ficha', {'ficha': 'f1', 'respuestas': {'pot': -18.5}, 'entregar': true});
    await c.sincronizar();
    expect(fichasPorEntregar(c.ordenes.single), 0);
    servidor.red = true;
    await c.sincronizar();
    expect([for (final o in servidor.aplicadas.values) o['tipo']], ['nota', 'ficha']);
  });

  test('las medidas fuera de límites se señalan y lo obligatorio se exige', () {
    const pot = {'clave': 'pot', 'texto': 'Potencia', 'obligatorio': true, 'unidad': 'dBm', 'minimo': -27, 'maximo': -8};
    expect(fueraDeLimites(pot, -31.5), isTrue);
    expect(fueraDeLimites(pot, -27), isFalse);
    expect(fueraDeLimites(const {}, 9), isFalse);
    expect(textoRespuesta(pot, -18.5), '-18,5 dBm');
    expect(textoRespuesta(const {}, false), 'No');
    expect(datoQueFalta([pot], {'pot': ''}), 'Potencia');
    expect(datoQueFalta([pot], {'pot': 0}), isNull);
  });

  test('lo hecho en una empresa se envía a esa empresa y dice de qué orden es', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    await c.anotar('o1', 'nota', {'texto': 'x'});
    await c.sincronizar(empresa: 'otra');
    expect(c.operaciones.single['numero'], 'OT-1');
    servidor.red = true;
    await c.sincronizar();
    expect(servidor.empresas, ['e']);
  });

  test('una sesión caducada no convierte el cambio en rechazado', () {
    expect(motivoDeRechazo(const PostgrestException(message: 'permission denied for function campo_aplicar', code: '42501')), isNull);
    expect(motivoDeRechazo(const StorageException('"exp" claim timestamp check failed', statusCode: '403')), isNull);
    expect(motivoDeRechazo(const StorageException('new row violates row-level security policy', statusCode: '403')), isNotNull);
  });

  test('antes de descartar se puede leer lo que se anotó', () {
    final orden = <String, dynamic>{
      'orden_fichas': [
        {'id': 'f1', 'nombre': 'Medidas', 'campos': [{'clave': 'pot', 'texto': 'Potencia', 'unidad': 'dBm'}]}
      ],
      'visitas_preventivas': {
        'visita_puntos': [{'id': 'p1', 'texto': 'Cierre de la caja'}]
      },
    };
    expect(detalleDeOperacion({'tipo': 'punto', 'datos': {'punto': 'p1', 'resultado': 'anomalia', 'observacion': 'rota'}}, orden),
        ['Cierre de la caja', resultadosPunto['anomalia'], 'rota']);
    expect(detalleDeOperacion({'tipo': 'ficha', 'datos': {'ficha': 'f1', 'respuestas': {'pot': -18.5}}}, orden),
        ['Medidas', 'Potencia: -18,5 dBm']);
    // Aunque la orden ya no esté guardada.
    expect(detalleDeOperacion({'tipo': 'ficha', 'datos': {'ficha': 'f1', 'respuestas': {'pot': 3}}}, null), ['pot: 3']);
  });

  test('si falla el guardado de un cambio no se lleva los anotados mientras tanto', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.red = false;
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = FallaUnaVez();
    await SharedPreferences.getInstance(); // ya cargado, se escribe en el orden en que se anota
    final a = c.anotar('o1', 'nota', {'texto': 'a'});
    final b = c.anotar('o1', 'nota', {'texto': 'b'});
    await expectLater(a, throwsStateError);
    await b;
    expect([for (final o in c.operaciones) (o['datos'] as Map)['texto']], ['b']);
  });

  test('un punto respondido se ve al momento', () {
    final o = conOperacion({
      'visitas_preventivas': [
        {
          'visita_puntos': [
            {'id': 'p1', 'resultado': null}
          ]
        }
      ]
    }, {'tipo': 'punto', 'datos': {'punto': 'p1', 'resultado': 'bien', 'observacion': null}});
    expect((visitaDe(o)!['visita_puntos'] as List).single['resultado'], 'bien');
  });
  test('un conflicto se resuelve viendo lo del servidor y enviando lo propio por encima', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.otro = {'resultado': 'anomalia', 'observacion': 'rota', 'respondido_en': 't2'};
    servidor.rechazos['punto'] = '23514';
    await c.anotar('o1', 'punto', {'punto': 'p1', 'resultado': 'bien', 'observacion': null, 'visto': null});
    await c.sincronizar();
    final op = c.operaciones.single;
    expect(c.conflicto(op)!.detalle, ['Anomalía', 'rota']);
    servidor.rechazos.clear();
    final visto = c.conflicto(op)!;
    // Vuelve a cambiar mientras se confirma: se envía sobre lo que se enseñó, no sobre lo último.
    servidor.otro = {...servidor.otro, 'respondido_en': 't3'};
    await c.sincronizar();
    await c.imponer(op['clave'] as String, visto);
    await c.sincronizar();
    expect(c.pendientes, 0);
    expect((servidor.aplicadas[op['clave']]!['datos'] as Map)['visto'], 't2');
  });

  test('un rechazo sin cambio ajeno no ofrece sobrescribir', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.rechazos['punto'] = '23514';
    servidor.rechazos['nota'] = '23514';
    await c.anotar('o1', 'punto', {'punto': 'p1', 'resultado': 'bien', 'observacion': null, 'visto': null});
    await c.anotar('o1', 'nota', {'texto': 'x'});
    await c.sincronizar();
    await c.sincronizar();
    expect([for (final o in c.operaciones) c.conflicto(o)], [null, null]);
  });

  Map<String, dynamic> ficha(String valor) =>
      {'ficha': 'f1', 'respuestas': {'x': valor}, 'entregar': true, 'visto': 't1'};

  test('sobre una ficha devuelta se enseña el motivo y lo propio va como borrador', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.otraFicha = {'guardada_en': 't2', 'motivo_devolucion': 'Falta la medida'};
    servidor.rechazos['ficha'] = '23514';
    final clave = await c.anotar('o1', 'ficha', ficha('viejo'));
    await c.sincronizar();
    final visto = c.conflicto(c.operaciones.single)!;
    expect(visto.devuelta, 'Falta la medida');
    servidor.rechazos.clear();
    await c.imponer(clave, visto);
    await c.sincronizar();
    expect((servidor.aplicadas[clave]!['datos'] as Map)['entregar'], isFalse);
  });

  test('tras imponer el cambio reciente, el anterior de la misma ficha ya no puede pisarlo', () async {
    final c = await abre();
    await c.sincronizar(empresa: 'e');
    servidor.otraFicha = {'guardada_en': 't2'};
    servidor.rechazos['ficha'] = '23514';
    final viejo = await c.anotar('o1', 'ficha', ficha('viejo'));
    final nuevo = await c.anotar('o1', 'ficha', ficha('nuevo'));
    await c.sincronizar();
    await c.sincronizar();
    final visto = c.conflicto(c.operaciones.last)!;
    servidor.rechazos.clear();
    await c.imponer(nuevo, visto);
    await c.sincronizar();
    final queda = c.operaciones.single;
    expect(queda['clave'], viejo);
    expect(queda['superada'], isTrue);
    expect(c.conflicto(queda), isNull);
    await c.imponer(viejo, visto);
    await c.sincronizar();
    expect(servidor.aplicadas.containsKey(viejo), isFalse);
  });

  test('la foto que quedó al cerrarse con la cámara abierta se guarda en su orden', () async {
    final carpeta = Directory.systemTemp.createTempSync('campo');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    PathProviderPlatform.instance = CarpetaFalsa(carpeta.path);
    var c = await abre();
    await c.sincronizar(empresa: 'e');
    // La cámara no llega a volver: la aplicación se cierra.
    unawaited(c.conCamara('o1', () => Completer<void>().future));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    servidor.red = false;

    final perdida = File('${carpeta.path}/perdida.jpg')..writeAsBytesSync([1, 2, 3]);
    var veces = 0; // Android la entrega una sola vez
    Future<XFile?> pide() async => veces++ == 0 ? XFile(perdida.path) : null;
    // La primera vez no se puede guardar: donde iría la carpeta hay un fichero.
    PathProviderPlatform.instance = CarpetaFalsa(perdida.path);
    c = ColaCampo(servidor, ahora: () => ahora, fotoPerdida: pide);
    await c.cambiarUsuario('ana');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(c.operaciones, isEmpty);

    PathProviderPlatform.instance = CarpetaFalsa(carpeta.path);
    c = ColaCampo(servidor, ahora: () => ahora, fotoPerdida: pide);
    await c.cambiarUsuario('ana'); // al volver a abrirse la pide sola
    // Guardar la foto es disco de verdad: se espera a que termine, no un plazo fijo.
    for (var i = 0; i < 500 && c.fotoRecuperada == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(c.operaciones.where((o) => o['tipo'] == 'foto').map((o) => o['orden']), ['o1']);
    expect(c.fotoRecuperada, 'OT-1');
  });
}
