import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/zona_service.dart';
import '../settings/configuracion_comun.dart';

/// Vincula el WhatsApp o el Telegram de quien ha entrado. No aparece mientras no haya ningún canal activo.
class BotonMisCanales extends StatefulWidget {
  const BotonMisCanales({super.key, required this.empresa});

  final String empresa;

  @override
  State<BotonMisCanales> createState() => _BotonMisCanalesState();
}

class _BotonMisCanalesState extends State<BotonMisCanales> {
  late final _servicio = ComunicacionService(widget.empresa);
  List<Fila> _canales = const [];

  @override
  void initState() {
    super.initState();
    // Es un canal añadido: si no se puede leer su estado, el resto funciona igual.
    _leer().catchError((_) {});
  }

  Future<void> _leer() async {
    final c = await _servicio.misCanales();
    if (mounted) setState(() => _canales = c);
  }

  Future<void> _abrir() => showDialog<void>(
        context: context,
        builder: (dialogo) => StatefulBuilder(
          builder: (dialogo, refrescar) {
            Future<void> hacer(Future<void> Function() cambio, String accion) =>
                aplicarCambio(dialogo, cambio, accion, luego: () async {
                  await _leer();
                  if (dialogo.mounted) refrescar(() {});
                });
            return AlertDialog(
              title: const Text('Mis canales'),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                          'Vincula tu cuenta para consultar y recibir avisos desde el chat, con tus mismos permisos. Los mensajes pasan por los servidores de cada servicio: no escribas datos de clientes.'),
                      for (final c in _canales)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(nombresCanal[c['tipo']]!),
                          subtitle: Text(c['vinculado'] == null
                              ? 'Sin vincular'
                              : 'Vinculado: ${c['vinculado']}'),
                          trailing: c['vinculado'] == null
                              ? FilledButton(
                                  onPressed: () => hacer(() async {
                                        final codigo = await _servicio
                                            .codigo(c['tipo'] as String);
                                        if (!await launchUrl(
                                            enlaceVinculacion(
                                                c['tipo'] as String,
                                                c['cuenta'] as String,
                                                codigo),
                                            mode: LaunchMode
                                                .externalApplication)) {
                                          throw StateError(
                                              'Sin aplicación para abrirlo');
                                        }
                                      }, 'abrir el chat'),
                                  child: const Text('Vincular'))
                              : TextButton(
                                  onPressed: () async {
                                    final seguro = await showDialog<bool>(
                                      context: dialogo,
                                      builder: (s) => AlertDialog(
                                        title: const Text('Desvincular'),
                                        content: Text(
                                            'Dejarás de recibir avisos y de consultar por ${nombresCanal[c['tipo']]}. Para volver habrá que vincularlo de nuevo.'),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(s, false),
                                              child: const Text('Cancelar')),
                                          FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(s, true),
                                              child: const Text('Desvincular')),
                                        ],
                                      ),
                                    );
                                    if (seguro == true && dialogo.mounted) {
                                      await hacer(
                                          () => _servicio.desvincularMio(
                                              c['tipo'] as String),
                                          'desvincular');
                                    }
                                  },
                                  child: const Text('Desvincular')),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => hacer(() async {}, 'actualizar'),
                    child: const Text('Actualizar')),
                TextButton(
                    onPressed: () => Navigator.pop(dialogo),
                    child: const Text('Cerrar')),
              ],
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) => _canales.isEmpty
      ? const SizedBox.shrink()
      : Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              icon: const Icon(Icons.forum_outlined),
              label: const Text('Mis canales de WhatsApp y Telegram'),
              onPressed: _abrir),
        );
}
