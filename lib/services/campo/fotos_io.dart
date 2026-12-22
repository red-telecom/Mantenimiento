import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Fotos por enviar, en la carpeta privada de la aplicación.
const guardaFotos = true;

Future<File> _fichero(String clave) async {
  final base = await getApplicationSupportDirectory();
  final carpeta = await Directory('${base.path}/campo').create(recursive: true);
  return File('${carpeta.path}/$clave.jpg');
}

Future<void> guardarFoto(String clave, Uint8List datos) async =>
    (await _fichero(clave)).writeAsBytes(datos, flush: true);

Future<Uint8List?> leerFoto(String clave) async {
  final f = await _fichero(clave);
  return await f.exists() ? f.readAsBytes() : null;
}

Future<void> borrarFoto(String clave) async {
  final f = await _fichero(clave);
  if (await f.exists()) await f.delete();
}
