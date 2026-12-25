import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/screens/incidencias/registro_aviso.dart';
import 'package:taskfleet_ops/services/supabase/aviso_service.dart';

class _Selector extends FilePicker {
  PlatformFile? siguiente;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([siguiente!]);
}

class _Servicio implements AvisoService {
  final adjuntos = <String>[], resueltas = <String>[];
  String? asunto;

  @override
  Future<String> apartar(String nombre, Uint8List datos, String motivo) async =>
      'cuarentena-$nombre';

  @override
  Future<({String ticket, String resultado})> registrar({
    required String origen,
    String? idExterno,
    required String asunto,
    required String contenido,
    String canal = 'manual',
    Map<String, dynamic> cabeceras = const {},
    DateTime? recibido,
  }) async {
    this.asunto = asunto;
    return (ticket: 't', resultado: 'nuevo');
  }

  @override
  Future<void> adjuntar(String ticket, String nombre, Uint8List datos) async =>
      adjuntos.add(nombre);

  @override
  Future<void> resolver(String id, String ticket) async => resueltas.add(id);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

PlatformFile _fichero(String nombre, String texto) {
  final datos = Uint8List.fromList(utf8.encode(texto));
  return PlatformFile(name: nombre, size: datos.length, bytes: datos);
}

final _malo = _fichero('a.eml', 'esto no es un correo');
final _bueno = _fichero('b.eml', 'From: x@b.example\nSubject: Corte B\n\nSin luz');

/// MR-024: al cargar otro fichero no queda nada del anterior.
void main() {
  late _Selector selector;
  late _Servicio servicio;

  Future<void> abre(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    FilePicker.platform = selector = _Selector();
    servicio = _Servicio();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () =>
                        registrarAviso(c, servicio, luego: () async {}),
                    child: const Text('abrir'))))));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
  }

  Future<void> carga(WidgetTester t, PlatformFile f) async {
    selector.siguiente = f;
    await t.tap(find.text('Cargar correo'));
    await t.pumpAndSettle();
  }

  testWidgets('ilegible y después legible: la cuarentena sigue pendiente',
      (t) async {
    await abre(t);
    await carga(t, _malo);
    await carga(t, _bueno);
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    expect(servicio.asunto, 'Corte B');
    expect(servicio.adjuntos, ['b.eml']);
    expect(servicio.resueltas, isEmpty);
  });

  testWidgets('legible y después ilegible: no quedan los campos del primero',
      (t) async {
    await abre(t);
    await carga(t, _bueno);
    await carga(t, _malo);
    expect(find.text('Corte B'), findsNothing);
    expect(find.text('Sin luz'), findsNothing);
  });
}
