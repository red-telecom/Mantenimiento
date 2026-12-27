import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../models/work_order.dart';
import '../../utils/app_logger.dart';
import '../supabase/ficha_service.dart';
import '../supabase/incidencia_service.dart';
import '../supabase/preventivo_service.dart';
import '../supabase/zona_service.dart';
import 'fotos_io.dart' if (dart.library.html) 'fotos_web.dart' as fotos;

/// Pasado este tiempo sin hablar con el servidor, las órdenes guardadas dejan de mostrarse: puede que ya no haya acceso.
const caducidadCampo = Duration(hours: 72);

/// Lo que habla con el servidor. Se sustituye en las pruebas.
abstract class ServidorCampo {
  Future<List<Fila>> ordenes(String empresa, String usuario);
  Future<void> enviar(String empresa, Fila operacion, Uint8List? foto);
}

/// Nulo si el fallo es pasajero y conviene reintentar; si no, el motivo que se enseña a la persona.
String? motivoDeRechazo(Object e) {
  // La sesión caducada no es un rechazo: se envía cuando la persona vuelva a tener acceso.
  if (e is PostgrestException && e.code == '42501' &&
          e.message.startsWith('permission denied') ||
      e is StorageException &&
          (e.message.contains('"exp"') ||
              e.message.toLowerCase().contains('jwt'))) {
    return null;
  }
  if (e is PostgrestException) {
    return switch (e.code) {
      '23514' || 'P0001' when !e.message.contains('violates') => e.message,
      '42501' => 'Esta orden ya no está a tu cargo.',
      '23514' ||
      '22P02' ||
      '23502' ||
      '23503' ||
      '22007' =>
        'El servidor no admite este cambio.',
      _ => null,
    };
  }
  if (e is StorageException) {
    return switch (e.statusCode) {
      '400' || '403' || '413' || '415' => 'El servidor no admite esta foto.',
      _ => null,
    };
  }
  return null;
}

/// La visita preventiva de una orden, si la tiene. PostgREST la entrega como objeto o como lista.
Fila? visitaDe(Fila orden) => switch (orden['visitas_preventivas']) {
      final Map<String, dynamic> v => v,
      [final Map<String, dynamic> v, ...] => v,
      _ => null,
    };

/// La orden tal como quedará cuando el servidor acepte [op].
Fila conOperacion(Fila orden, Fila op) {
  final datos = op['datos'] as Map;
  switch (op['tipo']) {
    case 'estado':
      return {...orden, 'status': datos['hasta']};
    case 'nota':
      return {
        ...orden,
        'orden_notas': [
          ...hijas(orden, 'orden_notas'),
          {
            'id': op['clave'],
            'texto': datos['texto'],
            'momento': op['momento'],
            'pendiente': true,
          }
        ],
      };
    case 'responder':
      return {
        ...orden,
        'orden_asignaciones': [
          for (final a in hijas(orden, 'orden_asignaciones'))
            a['estado'] == 'pendiente'
                ? {
                    ...a,
                    'estado': datos['acepta'] == true ? 'aceptada' : 'rechazada'
                  }
                : a
        ],
      };
    case 'punto':
      final visita = visitaDe(orden);
      if (visita == null) return orden;
      return {
        ...orden,
        'visitas_preventivas': {
          ...visita,
          'visita_puntos': [
            for (final p in hijas(visita, 'visita_puntos'))
              p['id'] == datos['punto']
                  ? {
                      ...p,
                      'resultado': datos['resultado'],
                      'observacion': datos['observacion'],
                      'pendiente': true,
                    }
                  : p
          ],
        },
      };
    case 'ficha':
      return {
        ...orden,
        'orden_fichas': [
          for (final f in hijas(orden, 'orden_fichas'))
            f['id'] == datos['ficha']
                ? {
                    ...f,
                    'respuestas': datos['respuestas'],
                    if (datos['entregar'] == true) 'estado': 'entregada',
                    'pendiente': true,
                  }
                : f
        ],
      };
  }
  return orden;
}

/// Lo que dice un cambio sin enviar, para saber qué se pierde al descartarlo. [orden] es nula si ya no está guardada.
List<String> detalleDeOperacion(Fila op, Fila? orden) {
  final datos = op['datos'] as Map;
  switch (op['tipo']) {
    case 'estado':
      return ['Pasar a «${WorkOrderStatus.fromWire(datos['hasta'] as String?).label}»'];
    case 'responder':
      return [
        datos['acepta'] == true ? 'Aceptar' : 'Rechazar',
        if (datos['motivo'] != null) '${datos['motivo']}',
      ];
    case 'nota':
      return ['${datos['texto']}'];
    case 'punto':
      final visita = orden == null ? null : visitaDe(orden);
      final punto = visita == null
          ? null
          : hijas(visita, 'visita_puntos')
              .where((p) => p['id'] == datos['punto'])
              .firstOrNull;
      return [
        if (punto?['texto'] != null) '${punto!['texto']}',
        resultadosPunto[datos['resultado']] ?? '${datos['resultado']}',
        if (datos['observacion'] != null) '${datos['observacion']}',
      ];
    case 'ficha':
      final ficha = orden == null
          ? null
          : hijas(orden, 'orden_fichas')
              .where((f) => f['id'] == datos['ficha'])
              .firstOrNull;
      final campos = {
        for (final c in (ficha?['campos'] as List? ?? const []).cast<Map>())
          c['clave']: c
      };
      return [
        if (ficha?['nombre'] != null) '${ficha!['nombre']}',
        for (final r in (datos['respuestas'] as Map).entries)
          '${campos[r.key]?['texto'] ?? r.key}: ${textoRespuesta(campos[r.key] ?? const {}, r.value)}',
      ];
  }
  return const [];
}

/// Lo que hay ahora en el servidor frente a un cambio rechazado. [devuelta] es el motivo si la oficina devolvió la ficha.
typedef Conflicto = ({Object? visto, List<String> detalle, String? devuelta});

/// El punto o la ficha que escribe [op]; nulo en lo demás.
String? _blanco(Fila op) {
  final datos = op['datos'] as Map;
  final id = datos['ficha'] ?? datos['punto'];
  return id == null ? null : '${op['orden']}/$id';
}

/// Órdenes guardadas en el dispositivo y cambios por enviar (MR-041).
///
/// Todo cambio se guarda antes de intentar enviarlo y solo se quita cuando el servidor lo confirma. Repetir un envío es inocuo.
class ColaCampo extends ChangeNotifier {
  ColaCampo(this._servidor, {DateTime Function()? ahora, this.fotoPerdida})
      : _ahora = ahora ?? DateTime.now;

  static final instance =
      ColaCampo(_Supabase(), fotoPerdida: _fotoPerdidaDeAndroid);

  /// Android puede cerrar la aplicación mientras la cámara está abierta; esto pide la foto que quedó.
  final Future<XFile?> Function()? fotoPerdida;

  /// Número de la orden en la que se ha guardado una foto rescatada así.
  String? fotoRecuperada;

  final ServidorCampo _servidor;
  final DateTime Function() _ahora;
  String? _usuario, _empresa, _destino;
  Future<void> _listo = Future.value();
  List<Fila> _ordenes = [], _operaciones = [];
  DateTime? _guardado;
  Future<void>? _envio;
  Timer? _reloj;
  StreamSubscription<Object>? _red;

  /// Si el último contacto con el servidor funcionó.
  bool conectado = true;

  /// Motivo por el que no se han podido actualizar las órdenes aun habiendo conexión.
  Object? error;

  String? get usuario => _usuario;
  DateTime? get guardado => _guardado;
  List<Fila> get operaciones => List.unmodifiable(_operaciones);
  int get pendientes => _operaciones.length;
  bool get enviando => _envio != null;
  bool get caducada =>
      _guardado != null && _ahora().difference(_guardado!) > caducidadCampo;

  /// Las órdenes con los cambios todavía sin enviar ya aplicados. Los rechazados no se aplican.
  List<Fila> get ordenes => caducada
      ? const []
      : [
          for (final o in _ordenes)
            _operaciones
                .where((p) => p['orden'] == o['id'] && p['error'] == null)
                .fold(o, conOperacion)
        ];

  String _llave(String usuario) => 'campo:$usuario';

  /// Cambia de persona. Al salir se borran las órdenes guardadas; lo que falte por enviar espera a que esa misma persona vuelva a entrar.
  Future<void> cambiarUsuario(String? usuario) {
    if (usuario == _destino) return _listo;
    _destino = usuario;
    // En fila: nadie guarda ni envía mientras se lee lo que había.
    return _listo =
        _listo.catchError((_) {}).then((_) => _cambiarUsuario(usuario));
  }

  Future<void> _cambiarUsuario(String? usuario) async {
    final anterior = _usuario;
    _usuario = usuario;
    _reloj?.cancel();
    await _red?.cancel();
    if (anterior != null) {
      _ordenes = [];
      _guardado = null;
      await _guardar(anterior);
    }
    _operaciones = [];
    _empresa = null;
    if (usuario != null) {
      final texto =
          (await SharedPreferences.getInstance()).getString(_llave(usuario));
      if (texto != null) {
        final d = jsonDecode(texto) as Fila;
        _empresa = d['empresa'] as String?;
        _guardado = fechaDe(d['guardado']);
        _ordenes = hijas(d, 'ordenes').toList();
        _operaciones = hijas(d, 'operaciones').toList();
      }
      _reloj = Timer.periodic(const Duration(minutes: 1), (_) {
        if (pendientes > 0) sincronizar();
      });
      _red = _cambiosDeRed().listen((_) => sincronizar());
      // Aparte: anotar espera a que termine este cambio de persona.
      unawaited(recuperarFoto().catchError((Object e) {
        AppLogger.warning('No se ha podido recuperar la foto: $e');
      }));
    }
    notifyListeners();
  }

  String _llaveCamara(String usuario) => 'campo_camara:$usuario';

  /// Apunta para qué orden se abre la cámara, por si la aplicación no sigue viva al volver.
  Future<T> conCamara<T>(String orden, Future<T> Function() tomar) async {
    final usuario = _usuario;
    if (usuario == null) return tomar();
    final datos = await SharedPreferences.getInstance();
    await datos.setString(_llaveCamara(usuario), orden);
    try {
      return await tomar();
    } finally {
      await datos.remove(_llaveCamara(usuario));
    }
  }

  Future<void> recuperarFoto() async {
    await _listo;
    final usuario = _usuario;
    if (usuario == null || fotoPerdida == null) return;
    final datos = await SharedPreferences.getInstance();
    final camara = datos.getString(_llaveCamara(usuario));
    final rescate = 'campo_foto:$usuario';
    if (camara != null) {
      // Android entrega la foto perdida una sola vez: se apunta dónde está antes de intentar guardarla.
      final foto = await fotoPerdida!();
      if (foto != null) await datos.setString(rescate, '$camara\n${foto.path}');
      await datos.remove(_llaveCamara(usuario));
    }
    final pendiente = datos.getString(rescate);
    if (pendiente == null) return;
    final [orden, ruta] = pendiente.split('\n');
    final foto = await XFile(ruta).readAsBytes();
    if (_usuario != usuario) return;
    // Si no se puede guardar, sigue apuntada y se reintenta al volver a abrir.
    await anotar(orden, 'foto', const {}, foto: foto);
    await datos.remove(rescate);
    fotoRecuperada = _ordenes
            .where((o) => o['id'] == orden)
            .firstOrNull?['number'] as String? ??
        'que tenías abierta';
    notifyListeners();
  }

  /// Si [op] se rechazó porque otra persona cambió el mismo punto o la misma ficha: lo que hay ahora en el
  /// servidor. Nulo si volver a enviarlo por encima no tiene sentido.
  Conflicto? conflicto(Fila op) {
    if (op['error'] == null || op['superada'] == true) return null;
    final orden = _ordenes.where((o) => o['id'] == op['orden']).firstOrNull;
    if (orden == null) return null;
    final datos = op['datos'] as Map;
    Object? visto;
    String? devuelta;
    Fila suyo;
    if (op['tipo'] == 'punto') {
      final visita = visitaDe(orden);
      final p = visita == null
          ? null
          : hijas(visita, 'visita_puntos')
              .where((p) => p['id'] == datos['punto'])
              .firstOrNull;
      if (p?['resultado'] == null) return null;
      visto = p!['respondido_en'];
      suyo = {
        'punto': datos['punto'],
        'resultado': p['resultado'],
        'observacion': p['observacion'],
      };
    } else if (op['tipo'] == 'ficha') {
      final f = hijas(orden, 'orden_fichas')
          .where((f) => f['id'] == datos['ficha'])
          .firstOrNull;
      if (f == null || f['estado'] == 'entregada') return null;
      visto = f['guardada_en'];
      devuelta = f['motivo_devolucion'] as String?;
      suyo = {'ficha': datos['ficha'], 'respuestas': f['respuestas']};
    } else {
      return null;
    }
    if (visto == null || visto == datos['visto']) return null;
    return (
      visto: visto,
      detalle: detalleDeOperacion({'tipo': op['tipo'], 'datos': suyo}, orden),
      devuelta: devuelta,
    );
  }

  /// Envía lo de aquí por encima de [visto], que es lo que se le enseñó a la persona: si ha vuelto a cambiar,
  /// se rechaza otra vez. Sobre una ficha devuelta por la oficina solo se guarda borrador, sin volver a entregar.
  Future<void> imponer(String clave, Conflicto visto) async {
    _operaciones = [
      for (final o in _operaciones)
        o['clave'] == clave && o['superada'] != true
            ? ({
                ...o,
                'datos': {
                  ...o['datos'] as Map,
                  'visto': visto.visto,
                  if (visto.devuelta != null) 'entregar': false,
                }
              }..remove('error'))
            : o
    ];
    await _guardar(_usuario!);
    notifyListeners();
    await sincronizar();
  }

  Stream<Object> _cambiosDeRed() =>
      _servidor is _Supabase ? Connectivity().onConnectivityChanged : const Stream.empty();

  Future<void> _guardar(String usuario) async {
    final datos = await SharedPreferences.getInstance();
    if (_ordenes.isEmpty && _operaciones.isEmpty) {
      await datos.remove(_llave(usuario));
      return;
    }
    final bien = await datos.setString(
        _llave(usuario),
        jsonEncode({
          'empresa': _empresa,
          'guardado': _guardado?.toUtc().toIso8601String(),
          'ordenes': _ordenes,
          'operaciones': _operaciones,
        }));
    if (!bien) throw StateError('No se ha podido guardar en el dispositivo');
  }

  /// Guarda el cambio y trata de enviarlo. Al volver ya está a salvo en el dispositivo, aunque no haya cobertura.
  /// Devuelve la clave del cambio, que en una foto es también su nombre en el servidor.
  Future<String> anotar(String orden, String tipo, Fila datos,
      {Uint8List? foto}) async {
    await _listo;
    final usuario = _usuario, empresa = _empresa;
    if (usuario == null || empresa == null) {
      throw StateError('No hay ninguna sesión abierta');
    }
    final clave = const Uuid().v4();
    final op = <String, dynamic>{
      'clave': clave,
      'orden': orden,
      'tipo': tipo,
      'datos': datos,
      'empresa': empresa,
      'numero': _ordenes.where((o) => o['id'] == orden).firstOrNull?['number'],
      'momento': _ahora().toUtc().toIso8601String(),
    };
    if (foto != null) {
      if (!fotos.guardaFotos) {
        await _servidor.enviar(empresa, op, foto);
        return clave;
      }
      await fotos.guardarFoto(clave, foto);
    }
    _operaciones = [..._operaciones, op];
    try {
      await _guardar(usuario);
    } catch (_) {
      // Se avisa del fallo: que no se envíe y luego se repita a mano. Lo anotado mientras tanto se queda.
      _operaciones = [
        for (final o in _operaciones)
          if (o['clave'] != clave) o
      ];
      rethrow;
    }
    notifyListeners();
    unawaited(sincronizar());
    return clave;
  }

  /// Vuelve a intentar un cambio rechazado.
  Future<void> reintentar(String clave) async {
    _operaciones = [
      for (final o in _operaciones)
        o['clave'] == clave ? ({...o}..remove('error')) : o
    ];
    await _guardar(_usuario!);
    notifyListeners();
    await sincronizar();
  }

  /// Renuncia a un cambio que no se ha enviado.
  Future<void> descartar(String clave) async {
    await _quitar(clave);
    notifyListeners();
  }

  Future<void> _quitar(String clave) async {
    final op = _operaciones.where((o) => o['clave'] == clave).firstOrNull;
    if (op == null) return;
    _operaciones = [
      for (final o in _operaciones)
        if (o['clave'] != clave) o
    ];
    await _guardar(_usuario!);
    if (op['tipo'] == 'foto') await fotos.borrarFoto(clave);
  }

  /// Envía lo pendiente en orden y actualiza las órdenes. Si ya hay un envío en marcha, espera a ese.
  Future<void> sincronizar({String? empresa}) async {
    await _listo;
    if (empresa != null && empresa != _empresa) {
      _empresa = empresa;
      _ordenes = [];
    }
    await (_envio ??= _sincronizar().whenComplete(() {
      _envio = null;
      notifyListeners();
    }));
  }

  /// La primera sin rechazar cuya orden no tenga antes otra rechazada: lo de una misma orden va siempre en su orden.
  Fila? get _siguiente {
    final detenidas = <Object?>{};
    for (final o in _operaciones) {
      if (o['error'] != null) {
        // Una nota o una foto rechazada no impide seguir con lo demás.
        if (o['tipo'] == 'estado' || o['tipo'] == 'responder') {
          detenidas.add(o['orden']);
        }
      } else if (!detenidas.contains(o['orden']) ||
          o['tipo'] == 'nota' ||
          o['tipo'] == 'foto') {
        return o;
      }
    }
    return null;
  }

  Future<void> _sincronizar() async {
    final usuario = _usuario, empresa = _empresa;
    if (usuario == null || empresa == null) return;
    await Future<void>.delayed(Duration.zero); // deja que [_envio] quede puesto
    notifyListeners();
    try {
      while (_usuario == usuario) {
        final op = _siguiente;
        if (op == null) break;
        final clave = op['clave'] as String;
        final foto = op['tipo'] == 'foto' ? await fotos.leerFoto(clave) : null;
        try {
          if (op['tipo'] == 'foto' && foto == null) {
            throw const StorageException('Falta el fichero', statusCode: '400');
          }
          // Cada cambio va a la empresa en la que se hizo, aunque después se haya cambiado.
          await _servidor
              .enviar(op['empresa'] as String? ?? empresa, op, foto)
              .timeout(Duration(seconds: foto == null ? 30 : 120));
          if (_usuario != usuario) return;
          // Hasta la próxima actualización, la orden guardada refleja lo aceptado.
          _ordenes = [
            for (final o in _ordenes)
              o['id'] == op['orden'] ? conOperacion(o, op) : o
          ];
          // Lo rechazado antes sobre el mismo punto o ficha ya no puede pisar esto. Se conserva para verlo.
          final blanco = _blanco(op);
          final hasta = _operaciones.indexWhere((o) => o['clave'] == clave);
          _operaciones = [
            for (final (i, o) in _operaciones.indexed)
              i < hasta && blanco != null && o['error'] != null && _blanco(o) == blanco
                  ? {...o, 'superada': true}
                  : o
          ];
          await _quitar(clave);
        } catch (e) {
          if (_usuario != usuario) return;
          final motivo = motivoDeRechazo(e);
          if (motivo == null) rethrow; // sin red: se queda y se reintenta
          _operaciones = [
            for (final o in _operaciones)
              o['clave'] == clave ? {...o, 'error': motivo} : o
          ];
          await _guardar(usuario);
        }
        notifyListeners();
      }
      final nuevas = await _servidor
          .ordenes(empresa, usuario)
          .timeout(const Duration(seconds: 30));
      if (_usuario != usuario || _empresa != empresa) return;
      _ordenes = nuevas;
      _guardado = _ahora();
      conectado = true;
      error = null;
      await _guardar(usuario);
    } catch (e) {
      // Un error del servidor no es falta de cobertura, y hay que poder distinguirlos.
      conectado = e is PostgrestException || e is StorageException;
      error = conectado ? e : null;
    }
  }
}

Future<XFile?> _fotoPerdidaDeAndroid() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  final perdida = await ImagePicker().retrieveLostData();
  return perdida.isEmpty ? null : perdida.file;
}

class _Supabase implements ServidorCampo {
  SupabaseClient get _bd => Supabase.instance.client;

  @override
  Future<List<Fila>> ordenes(String empresa, String usuario) async {
    final cuadrillas = [
      for (final c in await _bd
          .from('cuadrilla_miembros')
          .select('cuadrilla_id')
          .eq('workspace_id', empresa)
          .eq('user_id', usuario))
        c['cuadrilla_id'] as String
    ];
    final devueltas = [
      for (final r in await _bd
          .from('orden_revisiones')
          .select('work_order_id')
          .eq('workspace_id', empresa)
          .eq('estado', 'devuelta'))
        r['work_order_id'] as String
    ];
    return _bd
        .from('work_orders')
        .select('id, number, title, status, priority, scope_of_work, location, '
            'scheduled_start, scheduled_end, projects(name, address), '
            'incidencias(id, numero, titulo, descripcion), '
            'orden_asignaciones(estado, asignada_en), '
            'orden_notas(id, texto, momento), '
            'orden_fichas(id, nombre, uso, obligatoria, campos, respuestas, estado, motivo_devolucion, guardada_en), '
            'orden_revisiones(estado, motivo), '
            'visitas_preventivas(id, fecha, planes_preventivos(nombre, instrucciones), '
            'visita_puntos(id, orden, texto, obligatorio, resultado, observacion, respondido_en))')
        .eq('workspace_id', empresa)
        // Abiertas o devueltas por la oficina.
        .or(devueltas.isEmpty
            ? 'status.in.(issued,in_progress,on_hold)'
            : 'status.in.(issued,in_progress,on_hold),id.in.(${devueltas.join(',')})')
        .or([
          'assigned_to.eq.$usuario',
          if (cuadrillas.isNotEmpty) 'cuadrilla_id.in.(${cuadrillas.join(',')})',
        ].join(','))
        .order('scheduled_start', nullsFirst: false)
        .limit(200);
  }

  @override
  Future<void> enviar(String empresa, Fila op, Uint8List? foto) async {
    if (op['tipo'] == 'foto') {
      try {
        await _bd.storage.from('ordenes').uploadBinary(
            '$empresa/${op['orden']}/${op['clave']}.jpg', foto!,
            fileOptions: const FileOptions(contentType: 'image/jpeg'));
      } on StorageException catch (e) {
        // Ya estaba: el envío anterior llegó y se perdió la respuesta.
        if (e.statusCode != '409' && e.error != 'Duplicate') rethrow;
      }
      return;
    }
    await _bd.rpc('campo_aplicar', params: {
      'p_clave': op['clave'],
      'p_orden': op['orden'],
      'p_tipo': op['tipo'],
      'p_datos': op['datos'],
      'p_momento': op['momento'],
    });
  }
}
