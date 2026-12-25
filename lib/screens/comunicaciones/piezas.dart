import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/incidencia_service.dart' show fechaDe;
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/user_facing_error.dart';

IconData iconoCanal(Object? canal) => switch (canal) {
      'telegram' => Icons.send_outlined,
      'correo' => Icons.mail_outline,
      _ => Icons.phone_in_talk_outlined,
    };

/// Hora si es de hoy; si no, el día.
String momentoCorto(Object? valor, [DateTime? ahora]) {
  final d = fechaDe(valor);
  if (d == null) return '';
  return DateUtils.isSameDay(d, ahora ?? DateTime.now())
      ? DateFormat('HH:mm').format(d)
      : DateFormat('dd/MM/yy').format(d);
}

/// Quién lleva la conversación. El icono y el texto acompañan al color.
class EstadoAtencion extends StatelessWidget {
  const EstadoAtencion(this.conversacion, {super.key});

  final Fila conversacion;

  @override
  Widget build(BuildContext context) {
    final a = conversacion['atencion'] as String;
    final quien = conversacion['responsable'] as String?;
    final (IconData icono, Color color) = switch (a) {
      'agente' => (Icons.smart_toy_outlined, AppColors.info),
      'revision' => (Icons.priority_high, AppColors.error),
      'resuelta' => (Icons.check_circle_outline, AppColors.successDark),
      _ => (Icons.person_outline, AppColors.textSecondary),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icono, size: 14, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          [
            atenciones[a]!,
            if (quien != null && a != 'resuelta') quien,
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.caption.copyWith(color: color),
        ),
      ),
    ]);
  }
}

/// Icono del menú con las conversaciones que esperan a una persona.
class IconoComunicaciones extends StatefulWidget {
  const IconoComunicaciones({super.key, this.relleno = false});

  final bool relleno;

  @override
  State<IconoComunicaciones> createState() => _IconoComunicacionesState();
}

class _IconoComunicacionesState extends State<IconoComunicaciones> {
  Timer? _reloj;
  int _pendientes = 0;

  @override
  void initState() {
    super.initState();
    _leer();
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => _leer());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _leer() async {
    final sesion = context.read<AuthProvider>();
    final empresa = sesion.appUser?.currentWorkspaceId;
    if (empresa == null ||
        !sesion.effectivePermissions.hasModuleAccess('communications', 'read')) {
      return;
    }
    try {
      final n = await ComunicacionService(empresa).pendientes();
      if (mounted) setState(() => _pendientes = n);
    } catch (_) {
      // Un contador que no se puede leer no debe estorbar en el menú.
    }
  }

  @override
  Widget build(BuildContext context) => Badge(
        label: Text('$_pendientes'),
        isLabelVisible: _pendientes > 0,
        child: Icon(widget.relleno ? Icons.forum : Icons.forum_outlined),
      );
}

/// Las conversaciones de una persona, un ticket, una incidencia o una orden: las mismas de Comunicaciones.
class HistorialComunicaciones extends StatefulWidget {
  const HistorialComunicaciones(
      {super.key, required this.tipo, required this.entidad});

  final String tipo, entidad;

  @override
  State<HistorialComunicaciones> createState() =>
      _HistorialComunicacionesState();
}

class _HistorialComunicacionesState extends State<HistorialComunicaciones> {
  List<Fila>? _filas;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final sesion = context.read<AuthProvider>();
    final empresa = sesion.appUser?.currentWorkspaceId;
    if (empresa == null ||
        !sesion.effectivePermissions.hasModuleAccess('communications', 'read')) {
      return;
    }
    try {
      final f = await ComunicacionService(empresa)
          .historial(widget.tipo, widget.entidad);
      if (mounted) {
        setState(() {
          _filas = f;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error == null && (_filas == null || _filas!.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.base),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
                header: true,
                child: Text('Comunicaciones',
                    style: Theme.of(context).textTheme.titleMedium)),
            if (_error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: _leer,
                    child: Text(
                        '${UserFacingError.uiMessage(_error, action: 'cargar las comunicaciones')} Reintentar')),
              ),
            for (final c in _filas ?? const <Fila>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c['nombre'] as String),
                subtitle: Text(
                    vistaPrevia((c['ultimo'] as Map?)?.cast<String, dynamic>()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                trailing: Text(momentoCorto(c['ultimo_en'])),
                onTap: () => context.go('/communications?c=${c['id']}'),
              ),
          ],
        ),
      ),
    );
  }
}
