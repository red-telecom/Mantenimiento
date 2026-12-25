import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';

import '../../services/avisos/correo_eml.dart';
import '../../services/supabase/aviso_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

const _maximo = 25 * 1024 * 1024; // el mismo límite que el almacén

typedef _Fichero = ({String nombre, Uint8List datos});

/// Registro asistido de un aviso: a mano, pegando el correo o cargando un .eml. Nada se guarda sin que la persona lo revise.
/// [apartado] es una entrada de la cuarentena que se está resolviendo, con su [fichero] original.
/// [propuesta] llega de una conversación, y [alRegistrar] la vincula con el ticket.
Future<void> registrarAviso(
  BuildContext context,
  AvisoService servicio, {
  required Future<void> Function() luego,
  String? apartado,
  _Fichero? fichero,
  ({Correo correo, bool esCorreo})? propuesta,
  String? notaPropuesta,
  Future<void> Function(String ticket)? alRegistrar,
}) async {
  final origen = TextEditingController();
  final externo = TextEditingController();
  final asunto = TextEditingController();
  final contenido = TextEditingController();
  final avisos = ScaffoldMessenger.of(context);
  Correo? correo;
  _Fichero? original = fichero;
  final otros = <_Fichero>[];
  var pendiente = apartado;
  String? nota;

  void proponer(Correo c) {
    correo = c;
    final p = proponerAviso(c);
    if (p.origen.isNotEmpty) origen.text = p.origen;
    if (p.asunto.isNotEmpty) asunto.text = p.asunto;
    contenido.text = p.contenido;
  }

  Future<void> cargar(_Fichero f, {bool apartadoYa = false}) async {
    // Nada del fichero anterior puede quedar asociado a este, ni su entrada de cuarentena.
    if (original != null || correo != null) {
      for (final campo in [origen, externo, asunto, contenido]) {
        campo.clear();
      }
    }
    correo = null;
    pendiente = apartadoYa ? apartado : null;
    original = f;
    try {
      final c = leerEml(f.datos);
      proponer(c);
      nota = [
        'Propuesta leída de «${f.nombre}»: revísala antes de registrar.',
        if (c.adjuntos.isNotEmpty) 'Adjuntos: ${c.adjuntos.map((a) => a.nombre).join(', ')}.',
        ...c.errores.map((e) => '$e.'),
      ].join(' ');
    } on FormatException catch (e) {
      original = null;
      nota = 'No se puede leer «${f.nombre}»: ${e.message}. Se ha apartado en la cuarentena.';
      try {
        pendiente ??= await servicio.apartar(f.nombre, f.datos, e.message);
        original = f;
      } catch (_) {
        nota = 'No se puede leer «${f.nombre}» ni se ha podido apartar. Guárdalo y vuelve a intentarlo.';
      }
    }
  }

  Future<List<_Fichero>> elegir({bool varios = false}) async {
    final r = await FilePicker.platform
        .pickFiles(withData: true, allowMultiple: varios);
    final elegidos = [
      for (final f in r?.files ?? const <PlatformFile>[])
        if (f.bytes != null && f.bytes!.length <= _maximo)
          (nombre: f.name, datos: f.bytes!)
    ];
    if (elegidos.length < (r?.files.length ?? 0)) {
      nota = 'No se han cargado los ficheros de más de 25 MB.';
    }
    return elegidos;
  }

  if (propuesta != null) {
    proponer(propuesta.correo);
    nota = notaPropuesta;
  }
  if (fichero != null) {
    original = null;
    await cargar(fichero, apartadoYa: true);
  }
  if (!context.mounted) return;

  await mostrarFormulario(
    context,
    icono: Icons.mark_email_unread_outlined,
    titulo: 'Registrar un ticket',
    boton: 'Registrar',
    campos: (_, refrescar) => [
      Text(propuesta == null
          ? 'Pega el aviso tal como llegó o carga el correo (.eml). Si ya estaba registrado no se duplica, y si ha cambiado se guarda como otra versión.'
          : 'Revisa los campos y escribe el identificador del operador si el aviso lo trae. Registrar dos veces el mismo mensaje no lo duplica.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (propuesta == null)
        OutlinedButton.icon(
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('Cargar correo'),
            onPressed: () async {
              final f = await elegir();
              if (f.isNotEmpty) await cargar(f.first);
              refrescar(() {});
            }),
        if (original == null && propuesta == null)
        OutlinedButton.icon(
            icon: const Icon(Icons.auto_fix_high_outlined),
            label: const Text('Proponer campos'),
            onPressed: () => refrescar(() {
                  proponer(leerPegado(contenido.text));
                  nota = 'Propuesta leída del texto pegado: revísala antes de registrar.';
                })),
        OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: Text(otros.isEmpty ? 'Adjuntar ficheros' : 'Ficheros: ${otros.length}'),
            onPressed: () async {
              otros.addAll(await elegir(varios: true));
              refrescar(() {});
            }),
      ]),
      if (nota != null) Semantics(liveRegion: true, child: Text(nota!)),
      StackedField(
          label: 'Origen (operador o canal)',
          child: TextField(controller: origen, autofocus: true)),
      StackedField(
          label: 'Identificador del operador',
          child: TextField(controller: externo)),
      StackedField(label: 'Asunto', child: TextField(controller: asunto)),
      StackedField(
          label: 'Contenido',
          child: TextField(controller: contenido, maxLines: 8)),
    ],
    enviar: () async {
      if (origen.text.trim().isEmpty) return 'Indica de dónde viene.';
      if (asunto.text.trim().isEmpty) return 'Escribe el asunto.';
      final c = correo;
      final String ticket, resultado;
      try {
        final r = await servicio.registrar(
          origen: origen.text.trim(),
          idExterno: oNulo(externo),
          asunto: asunto.text.trim(),
          contenido: contenido.text,
          canal: c == null || propuesta?.esCorreo == false ? 'manual' : 'correo',
          cabeceras: {
            if (c != null && c.remitente.isNotEmpty) 'remitente': c.remitente,
            if (c?.messageId != null) 'message_id': c!.messageId,
          },
          recibido: c?.fecha,
        );
        ticket = r.ticket;
        resultado = r.resultado;
        await alRegistrar?.call(ticket);
        for (final f in [
          if (original != null) original!,
          ...?c?.adjuntos,
          ...otros
        ]) {
          await servicio.adjuntar(ticket, f.nombre, f.datos);
        }
      } catch (e) {
        final motivo = mensajeDeRechazo(e, 'registrar el aviso');
        if (original != null && pendiente == null) {
          try {
            pendiente = await servicio.apartar(original!.nombre, original!.datos, motivo);
          } catch (_) {
            // Sin conexión no se puede apartar: el formulario sigue abierto con todo.
          }
        }
        return '$motivo Puedes volver a intentarlo: no se duplicará.';
      }
      if (c != null && c.errores.isNotEmpty && pendiente == null && original != null) {
        await servicio.apartar(original!.nombre, original!.datos, c.errores.join('. '));
      } else if (pendiente != null) {
        await servicio.resolver(pendiente!, ticket);
      }
      avisos.showSnackBar(SnackBar(
          content: Text(switch (resultado) {
        'repetido' => 'Este ticket ya estaba registrado: no se ha duplicado.',
        'reenvio' =>
          'El ticket ya existía con otro contenido. Se ha guardado la versión nueva.',
        _ => 'Ticket registrado.',
      })));
      return null;
    },
    luego: luego,
  );
}

/// Avisos que no se han podido registrar, para reintentarlos, hacerlos a mano o descartarlos.
Future<void> verCuarentena(
  BuildContext context,
  AvisoService servicio,
  List<Fila> apartados, {
  required Future<void> Function() luego,
}) =>
    showDialog<void>(
      context: context,
      builder: (dialogo) {
        Future<void> abrir(Fila f, {required bool aMano}) async {
          Navigator.pop(dialogo);
          await aplicarCambio(context, () async {
            final datos = await servicio.original(f['id'] as String);
            final fichero = (nombre: f['nombre'] as String, datos: datos);
            if (!aMano) {
              try {
                leerEml(datos);
              } on FormatException catch (e) {
                await servicio.reintentoFallido(f, e.message);
                rethrow;
              }
            }
            if (!context.mounted) return;
            await registrarAviso(context, servicio,
                apartado: f['id'] as String, fichero: fichero, luego: luego);
          }, 'reintentar el aviso', luego: luego);
        }

        return AlertDialog(
          title: const Text('Cuarentena'),
          content: SizedBox(
            width: 520,
            child: ListView(shrinkWrap: true, children: [
              for (final f in apartados)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(f['nombre'] as String),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${fechaHora(fechaDe(f['created_at'])!)} · intentos: ${f['intentos']} · ${f['motivo']}'),
                        Wrap(spacing: 8, children: [
                          TextButton(
                              onPressed: () => abrir(f, aMano: false),
                              child: const Text('Reintentar')),
                          TextButton(
                              onPressed: () => abrir(f, aMano: true),
                              child: const Text('Registrar a mano')),
                          TextButton(
                              onPressed: () async {
                                Navigator.pop(dialogo);
                                final motivo = await pedirTexto(context,
                                    'Descartar el aviso', 'Motivo',
                                    boton: 'Descartar');
                                if (motivo == null || !context.mounted) return;
                                await aplicarCambio(
                                    context,
                                    () => servicio.descartar(f['id'] as String, motivo),
                                    'descartar el aviso',
                                    luego: luego);
                              },
                              child: const Text('Descartar')),
                        ]),
                      ]),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogo),
                child: const Text('Cerrar')),
          ],
        );
      },
    );
