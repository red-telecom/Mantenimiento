import 'dart:convert';

import 'package:http/http.dart' as http;

/// Cliente HTTP de Supabase que da acceso temporal a los ficheros privados.
///
/// La base de datos guarda la dirección estable (`object/public/…`), que en un almacén privado no abre nada. Al leer
/// una fila se cambia por un enlace firmado, que el servidor solo concede a quien puede leer ese fichero; al escribir
/// se deshace el cambio para no guardar enlaces que caducan.
class EnlacesPrivados extends http.BaseClient {
  EnlacesPrivados(this._base, {http.Client? cliente, DateTime Function()? ahora})
      : _cliente = cliente ?? http.Client(),
        _ahora = ahora ?? DateTime.now {
    actual = this;
  }

  static EnlacesPrivados? actual;
  static const vigencia = Duration(hours: 4);
  static const _almacenes =
      '(project-files|project-documents|project-images|construction-plans)';
  static final _estable =
      RegExp('/storage/v1/object/public/$_almacenes/([^"\\\\?#\\s<>)]+)');
  static final _firmado = RegExp(
      '/storage/v1/object/sign/$_almacenes/([^"\\\\?#\\s<>)]+)\\?token=[^"\\\\\\s<>)]+');

  final String _base;
  final http.Client _cliente;
  final DateTime Function() _ahora;
  final _cache = <String, ({String enlace, DateTime caduca})>{};
  Map<String, String> _credenciales = const {};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!request.url.path.startsWith('/rest/v1/')) {
      return _cliente.send(request);
    }
    final credenciales = {
      for (final c in request.headers.entries)
        if (const {'authorization', 'apikey'}.contains(c.key.toLowerCase()))
          c.key.toLowerCase(): c.value,
    };
    if (credenciales['authorization'] != _credenciales['authorization']) {
      _cache.clear(); // otra sesión: sus permisos pueden ser distintos
    }
    _credenciales = credenciales;
    if (request is http.Request && request.body.contains('/object/sign/')) {
      request.body = estables(request.body);
    }

    final respuesta = await _cliente.send(request);
    final bytes = await respuesta.stream.toBytes();
    final texto = utf8.decode(bytes, allowMalformed: true);
    final salida =
        _estable.hasMatch(texto) ? utf8.encode(await firmar(texto)) : bytes;
    return http.StreamedResponse(
      Stream.value(salida),
      respuesta.statusCode,
      contentLength: salida.length,
      request: respuesta.request,
      headers: respuesta.headers,
      isRedirect: respuesta.isRedirect,
      persistentConnection: respuesta.persistentConnection,
      reasonPhrase: respuesta.reasonPhrase,
    );
  }

  /// Cambia los enlaces firmados de [texto] por la dirección estable.
  static String estables(String texto) => texto.replaceAllMapped(
      _firmado, (m) => '/storage/v1/object/public/${m[1]}/${m[2]}');

  /// Cambia las direcciones estables de [texto] por enlaces firmados. Las que el servidor no autoriza quedan igual.
  Future<String> firmar(String texto) async {
    final limite = _ahora().add(vigencia ~/ 2);
    final pendientes = <String, Set<String>>{};
    for (final m in _estable.allMatches(texto)) {
      if (!(_cache[m[0]!]?.caduca.isAfter(limite) ?? false)) {
        pendientes.putIfAbsent(m[1]!, () => {}).add(m[2]!);
      }
    }
    final caduca = _ahora().add(vigencia);
    await Future.wait(pendientes.entries.map((e) async {
      try {
        final r = await _cliente.post(
          Uri.parse('$_base/storage/v1/object/sign/${e.key}'),
          headers: {..._credenciales, 'content-type': 'application/json'},
          body: jsonEncode({
            'expiresIn': vigencia.inSeconds,
            'paths': e.value.map(Uri.decodeFull).toList(),
          }),
        );
        if (r.statusCode != 200) return;
        for (final (i, f) in (jsonDecode(r.body) as List).indexed) {
          final enlace = (f as Map)['signedURL'] as String?;
          if (enlace == null) continue;
          _cache['/storage/v1/object/public/${e.key}/${e.value.elementAt(i)}'] =
              (enlace: '/storage/v1$enlace', caduca: caduca);
        }
      } catch (_) {
        // Sin enlace la imagen no se ve, pero los datos de la pantalla sí.
      }
    }));
    return texto.replaceAllMapped(
        _estable, (m) => _cache[m[0]!]?.enlace ?? m[0]!);
  }
}

/// Lo mismo para las filas que llegan por tiempo real, que no pasan por HTTP.
Future<List<Map<String, dynamic>>> firmarFilas(
    List<Map<String, dynamic>> filas) async {
  final enlaces = EnlacesPrivados.actual;
  if (enlaces == null) return filas;
  final texto = jsonEncode(filas);
  final firmado = await enlaces.firmar(texto);
  return firmado == texto
      ? filas
      : (jsonDecode(firmado) as List).cast<Map<String, dynamic>>();
}

/// Enlace temporal de un fichero recién subido.
Future<String> enlaceTemporal(String direccion) async =>
    await EnlacesPrivados.actual?.firmar(direccion) ?? direccion;
