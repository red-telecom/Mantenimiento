import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileObject;
import 'package:url_launcher/url_launcher.dart';

import '../../services/supabase/incidencia_service.dart';
import '../../utils/user_facing_error.dart';
import '../settings/configuracion_comun.dart';

const _maximo = 25 * 1024 * 1024; // el mismo límite que el almacén

/// Ficheros que llegaron con el ticket.
class AdjuntosTicket extends StatefulWidget {
  const AdjuntosTicket({
    super.key,
    required this.servicio,
    required this.ticket,
    required this.puedeAdjuntar,
  });

  final IncidenciaService servicio;
  final String ticket;
  final bool puedeAdjuntar;

  @override
  State<AdjuntosTicket> createState() => _AdjuntosTicketState();
}

class _AdjuntosTicketState extends State<AdjuntosTicket> {
  List<FileObject>? _adjuntos;
  Object? _error;
  bool _subiendo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final a = await widget.servicio.adjuntos(widget.ticket);
      if (mounted) {
        setState(() {
          _adjuntos = a;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _adjuntar() async {
    final elegido = await FilePicker.platform.pickFiles(withData: true);
    final fichero = elegido?.files.firstOrNull;
    final datos = fichero?.bytes;
    if (fichero == null || datos == null || !mounted) return;
    if (datos.length > _maximo) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('El fichero no puede pasar de 25 MB.')));
      return;
    }
    setState(() => _subiendo = true);
    await aplicarCambio(
        context,
        () => widget.servicio.adjuntar(widget.ticket, fichero.name, datos),
        'adjuntar el fichero',
        luego: _cargar);
    if (mounted) setState(() => _subiendo = false);
  }

  Future<void> _descargar(String nombre) => aplicarCambio(context, () async {
        final enlace =
            await widget.servicio.enlaceAdjunto(widget.ticket, nombre);
        await launchUrl(Uri.parse(enlace));
      }, 'descargar el fichero', luego: () async {});

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return TextButton(
          onPressed: _cargar,
          child: Text(
              '${UserFacingError.uiMessage(_error, action: 'cargar los adjuntos')} Reintentar'));
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final a in _adjuntos ?? const <FileObject>[])
          ActionChip(
            avatar: const Icon(Icons.download_outlined, size: 18),
            label: Text(a.name.replaceFirst(RegExp(r'^\d+-'), '')),
            tooltip: 'Descargar',
            onPressed: () => _descargar(a.name),
          ),
        if (widget.puedeAdjuntar)
          TextButton.icon(
              icon: const Icon(Icons.attach_file),
              label: Text(_subiendo ? 'Subiendo…' : 'Adjuntar'),
              onPressed: _subiendo ? null : _adjuntar),
      ],
    );
  }
}
