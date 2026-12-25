import 'dart:typed_data';

import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'incidencia_service.dart';
import 'zona_service.dart';

/// Nombre del adjunto según su contenido: volver a guardar el mismo no lo duplica.
String nombreEstable(String nombre, Uint8List datos) {
  var a = 1, b = 0; // Adler-32: exacto también en la web
  for (final x in datos) {
    a = (a + x) % 65521;
    b = (b + a) % 65521;
  }
  return nombreDeAdjunto(
      nombre, DateTime.fromMillisecondsSinceEpoch(b * 65536 + a));
}

/// Alta de avisos y cuarentena (MR-024). El servidor comprueba permisos y duplicados.
class AvisoService {
  AvisoService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  /// Devuelve el ticket y «nuevo», «repetido» o «reenvio».
  Future<({String ticket, String resultado})> registrar({
    required String origen,
    String? idExterno,
    required String asunto,
    required String contenido,
    String canal = 'manual',
    Fila cabeceras = const {},
    DateTime? recibido,
  }) async {
    final filas = await _bd.rpc('aviso_registrar', params: {
      'p_workspace': empresa,
      'p_origen': origen,
      'p_id_externo': idExterno,
      'p_asunto': asunto,
      'p_contenido': contenido,
      'p_canal': canal,
      'p_cabeceras': cabeceras,
      'p_recibido': recibido?.toUtc().toIso8601String(),
    }) as List;
    final f = filas.single as Map;
    return (
      ticket: f['ticket_id'] as String,
      resultado: f['resultado'] as String
    );
  }

  Future<void> adjuntar(String ticket, String nombre, Uint8List datos) async {
    try {
      await _bd.storage.from('tickets').uploadBinary(
          '$empresa/$ticket/${nombreEstable(nombre, datos)}', datos,
          fileOptions: FileOptions(
              contentType:
                  lookupMimeType(nombre) ?? 'application/octet-stream'));
    } on StorageException catch (e) {
      if (e.statusCode != '409' && e.error != 'Duplicate') rethrow;
    }
  }

  Future<List<Fila>> cuarentena() => _bd
      .from('aviso_cuarentena')
      .select()
      .eq('workspace_id', empresa)
      .eq('estado', 'pendiente')
      .order('created_at')
      .limit(200);

  /// Guarda el fichero tal como llegó, con el motivo. Devuelve su identificador.
  Future<String> apartar(String nombre, Uint8List datos, String motivo) async {
    final id = const Uuid().v4();
    await _bd.storage.from('cuarentena').uploadBinary('$empresa/$id', datos,
        fileOptions: const FileOptions(contentType: 'application/octet-stream'));
    await _bd.from('aviso_cuarentena').insert({
      'id': id,
      'workspace_id': empresa,
      'nombre':
          nombre.length > 200 ? nombre.substring(nombre.length - 200) : nombre,
      'motivo': motivo.length > 2000 ? motivo.substring(0, 2000) : motivo,
    });
    return id;
  }

  Future<Uint8List> original(String id) =>
      _bd.storage.from('cuarentena').download('$empresa/$id');

  Future<void> _cambiar(String id, Fila datos) =>
      _bd.from('aviso_cuarentena').update(datos).eq('id', id);

  Future<void> resolver(String id, String ticket) =>
      _cambiar(id, {'estado': 'resuelta', 'ticket_id': ticket});

  Future<void> descartar(String id, String nota) =>
      _cambiar(id, {'estado': 'descartada', 'nota': nota});

  Future<void> reintentoFallido(Fila f, String motivo) => _cambiar(
      f['id'] as String,
      {'intentos': (f['intentos'] as int) + 1, 'motivo': motivo});
}
