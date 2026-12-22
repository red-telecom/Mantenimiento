import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/supabase/conocimiento_service.dart';
import '../../services/supabase/zona_service.dart';
import '../settings/configuracion_comun.dart';

/// Vincula el Telegram de quien ha entrado con el agente. No aparece mientras el servidor no tenga un bot conectado.
class BotonTelegram extends StatefulWidget {
  const BotonTelegram({super.key, required this.servicio});

  final ConocimientoService servicio;

  @override
  State<BotonTelegram> createState() => _BotonTelegramState();
}

class _BotonTelegramState extends State<BotonTelegram> {
  Fila? _estado;

  @override
  void initState() {
    super.initState();
    // Es un canal añadido: si no se puede leer su estado, la consulta funciona igual.
    _leer().catchError((_) {});
  }

  Future<void> _leer() async {
    final e = await widget.servicio.telegram();
    if (mounted) setState(() => _estado = e);
  }

  Future<void> _abrir() => showDialog<void>(
        context: context,
        builder: (dialogo) => StatefulBuilder(
          builder: (dialogo, refrescar) {
            final e = _estado!;
            final autorizado = e['autorizado'] == true;
            final vinculado = e['vinculado'] == true;
            Future<void> hacer(Future<void> Function() cambio, String accion) =>
                aplicarCambio(dialogo, cambio, accion, luego: () async {
                  await _leer();
                  if (dialogo.mounted) refrescar(() {});
                });
            return AlertDialog(
              title: const Text('Agente por Telegram'),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(vinculado
                          ? 'Tu Telegram está vinculado con @${e['bot']}.'
                          : 'Consulta la documentación técnica desde el chat de @${e['bot']}, con tus mismos permisos.'),
                      const SizedBox(height: 8),
                      const Text(
                          'Las preguntas, las fotos y las respuestas pasan por los servidores de Telegram. Lo restringido no se envía. No escribas datos de clientes.'),
                      if (e['administra'] == true)
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Permitir el uso de Telegram'),
                            subtitle: const Text(
                                'Autoriza que las respuestas con información de la red salgan por este canal.'),
                            value: autorizado,
                            onChanged: (v) => hacer(
                                () => widget.servicio.autorizarTelegram(v),
                                'cambiar el permiso'))
                      else if (!autorizado)
                        const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                                'La administración todavía no ha permitido este canal.')),
                    ],
                  ),
                ),
              ),
              actions: [
                if (vinculado)
                  TextButton(
                      onPressed: () => hacer(
                          widget.servicio.desvincularTelegram, 'desvincular'),
                      child: const Text('Desvincular')),
                TextButton(
                    onPressed: () => Navigator.pop(dialogo),
                    child: const Text('Cerrar')),
                if (autorizado)
                  FilledButton(
                      onPressed: () => hacer(() async {
                            final codigo =
                                await widget.servicio.codigoTelegram();
                            if (!await launchUrl(
                                Uri.https('t.me', '/${e['bot']}',
                                    {'start': codigo}),
                                mode: LaunchMode.externalApplication)) {
                              throw StateError('Sin aplicación para abrirlo');
                            }
                          }, 'abrir Telegram'),
                      child: Text(vinculado ? 'Vincular otro' : 'Vincular')),
              ],
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) => _estado?['bot'] == null
      ? const SizedBox.shrink()
      : TextButton.icon(
          icon: const Icon(Icons.send_outlined),
          label: Text(_estado!['vinculado'] == true
              ? 'Telegram vinculado'
              : 'Telegram'),
          onPressed: _abrir);
}
