import 'dart:typed_data';

/// El navegador no garantiza conservar ficheros: en la web las fotos se envían en el momento o no se aceptan.
const guardaFotos = false;

Future<void> guardarFoto(String clave, Uint8List datos) async =>
    throw UnsupportedError('La web no guarda fotos');

Future<Uint8List?> leerFoto(String clave) async => null;

Future<void> borrarFoto(String clave) async {}
