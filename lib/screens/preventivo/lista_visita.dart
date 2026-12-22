import 'package:flutter/material.dart';

import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/preventivo_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

/// Lista de comprobación de una visita preventiva, dentro de su orden de trabajo.
class ListaVisita extends StatelessWidget {
  const ListaVisita({
    super.key,
    required this.servicio,
    required this.visita,
    required this.puedeResponder,
    required this.puedeAplazar,
    required this.luego,
  });

  final PreventivoService servicio;
  final Fila visita;
  final bool puedeResponder, puedeAplazar;
  final Future<void> Function() luego;

  Future<void> _responder(BuildContext context, Fila p) async {
    final observacion =
        TextEditingController(text: p['observacion'] as String?);
    var resultado = p['resultado'] as String?;
    await mostrarFormulario(
      context,
      icono: Icons.checklist,
      titulo: p['texto'] as String,
      boton: 'Guardar',
      campos: (_, refrescar) => [
        desplegable('Resultado', resultado,
            {null: 'Elige un resultado', ...resultadosPunto},
            (v) => refrescar(() => resultado = v)),
        StackedField(
            label: resultado == 'anomalia'
                ? 'Describe la anomalía'
                : 'Medida u observación',
            child: TextField(controller: observacion, maxLines: 3)),
        if (resultado == 'anomalia' && p['incidencia_id'] == null)
          const Text('Al guardar se abrirá una incidencia correctiva.'),
      ],
      enviar: () async {
        if (resultado == null) return 'Elige un resultado.';
        if (resultado == 'anomalia' && oNulo(observacion) == null) {
          return 'Describe la anomalía.';
        }
        await servicio.responder(
            p['id'] as String, resultado!, oNulo(observacion));
        return null;
      },
      luego: luego,
    );
  }

  Future<void> _aplazar(BuildContext context) async {
    final fecha =
        await pedirFecha(context, DateTime.parse(visita['fecha'] as String));
    if (fecha == null || !context.mounted) return;
    final motivo = await pedirTexto(
        context, 'Aplazar al ${fechaCorta(fecha)}', 'Motivo',
        boton: 'Aplazar');
    if (motivo == null || !context.mounted) return;
    await aplicarCambio(
        context,
        () => servicio.aplazar(visita['id'] as String, fechaIso(fecha), motivo),
        'aplazar la visita',
        luego: luego);
  }

  @override
  Widget build(BuildContext context) {
    final puntos = hijas(visita, 'visita_puntos')
      ..sort((a, b) => (a['orden'] as int).compareTo(b['orden'] as int));
    final aplazamientos = hijas(visita, 'visita_aplazamientos')
      ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    final hechos = puntos.where((p) => p['resultado'] != null).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Semantics(
              header: true,
              child: Text(
                  puntos.isEmpty
                      ? 'Visita preventiva'
                      : 'Lista de comprobación ($hechos de ${puntos.length})',
                  style: Theme.of(context).textTheme.titleMedium)),
        ),
        if (puedeAplazar)
          TextButton.icon(
              icon: const Icon(Icons.event_repeat_outlined),
              label: const Text('Aplazar'),
              onPressed: () => _aplazar(context)),
      ]),
      Text(
          'Plan «${visita['planes_preventivos']?['nombre'] ?? 'no disponible'}», periodo del ${fechaCorta(DateTime.parse(visita['periodo'] as String))}'),
      for (final a in aplazamientos)
        Text(
            'Aplazada del ${fechaCorta(DateTime.parse(a['antes'] as String))} al ${fechaCorta(DateTime.parse(a['despues'] as String))}: ${a['motivo']}',
            style: const TextStyle(color: AppColors.textSecondary)),
      for (final p in puntos)
        ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 56, // se usa con guantes y al sol
          leading: Icon(
              switch (p['resultado']) {
                'bien' => Icons.check_circle_outline,
                'anomalia' => Icons.error_outline,
                'no_procede' => Icons.remove_circle_outline,
                _ => Icons.radio_button_unchecked,
              },
              color: switch (p['resultado']) {
                'bien' => AppColors.successDark,
                'anomalia' => AppColors.error,
                _ => AppColors.textTertiary,
              }),
          title: Text(p['texto'] as String),
          subtitle: Text([
            resultadosPunto[p['resultado']] ??
                (p['obligatorio'] == true ? 'Obligatorio' : 'Opcional'),
            if (p['observacion'] != null) p['observacion'] as String,
            if (p['incidencias'] != null)
              'Incidencia ${p['incidencias']['numero']}'
            else if (p['incidencia_id'] != null)
              'Incidencia abierta',
          ].join(' · ')),
          trailing: puedeResponder ? const Icon(Icons.chevron_right) : null,
          onTap: puedeResponder ? () => _responder(context, p) : null,
        ),
    ]);
  }
}
