import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../services/supabase/ia_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/sla_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';
import '../work_orders/orden_formulario.dart';

String nombreDe(List<Fila> filas, Object? id) {
  for (final f in filas) {
    if (f['id'] == id) return f['nombre'] as String;
  }
  return 'Sin indicar';
}

const avisosSla = {
  'sin_regla': 'Sin plazo: ninguna regla de SLA corresponde a esta incidencia.',
  'sin_version': 'Sin plazo: la política no tenía una versión publicada en ese momento.',
  'conflicto': 'Sin plazo: hay varias reglas de SLA que coinciden. Corrígelas en Ajustes.',
};

/// Plazo que corre o motivo por el que no hay. El color acompaña al texto; nunca es la única señal.
Widget resumenPlazo(Fila incidencia) {
  final plazo = proximoPlazo(hijas(incidencia, 'incidencia_plazos'));
  final (String texto, Color color, IconData icono) = switch (incidencia) {
    {'estado': 'cerrada' || 'anulada'} => (
        'Terminada',
        AppColors.textTertiary,
        Icons.check_circle_outline
      ),
    {'estado': 'en_pausa'} => (
        'Plazo en pausa',
        AppColors.textTertiary,
        Icons.pause_circle_outline
      ),
    {'sla_estado': 'ok'} when plazo == null => (
        'Sin plazos pendientes',
        AppColors.successDark,
        Icons.check_circle_outline
      ),
    {'sla_estado': 'ok'} => () {
        final vence = fechaDe(plazo!['vence_en'])!, ahora = DateTime.now();
        return (
          '${objetivosSla[plazo['objetivo']]}: ${textoVencimiento(vence, ahora)}',
          vence.isBefore(ahora) ? AppColors.error : AppColors.textSecondary,
          vence.isBefore(ahora) ? Icons.error_outline : Icons.timer_outlined
        );
      }(),
    _ => ('Sin plazo aplicado', AppColors.error, Icons.help_outline),
  };
  return Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icono, size: 16, color: color),
    const SizedBox(width: 4),
    Flexible(child: Text(texto, style: TextStyle(color: color))),
  ]);
}

/// Alta o cambio de una incidencia. Con [ticket], se parte de lo que avisó el operador.
Future<void> editarIncidencia(
  BuildContext context, {
  required IncidenciaService servicio,
  required Catalogos catalogos,
  required Future<void> Function(String id) luego,
  Fila? incidencia,
  Fila? ticket,
}) {
  final i = incidencia;
  final version = ticket == null
      ? null
      : (hijas(ticket, 'ticket_versiones')
            ..sort((a, b) => (b['numero'] as int).compareTo(a['numero'] as int)))
          .first;
  final titulo =
      TextEditingController(text: (i?['titulo'] ?? version?['asunto']) as String?);
  final descripcion = TextEditingController(
      text: (i?['descripcion'] ?? version?['contenido']) as String?);
  final afectacion = TextEditingController(text: i?['afectacion'] as String?);
  final realidad =
      TextEditingController(text: i?['realidad_observada'] as String?);
  var zona = i?['zona_id'] as String?;
  var tipo = i?['tipo_id'] as String?;
  var proyecto = i?['project_id'] as String?;
  var responsable = i?['responsable_id'] as String?;
  var prioridad = i?['prioridad'] as String? ?? 'normal';
  var inicio = fechaDe(version?['recibida_en']) ?? DateTime.now();
  var id = i?['id'] as String?;
  // Una por ventana: si se pierde la respuesta, volver a pulsar «Crear» no abre otra incidencia.
  final clave = const Uuid().v4();
  final ia = IaService(servicio.empresa);
  final funciones = ia.disponibles().catchError((_) => <String>{});
  String? propuesta, aviso;
  var clasificando = false;
  final avisos = ScaffoldMessenger.of(context);

  /// La IA solo propone: la persona lo ve en el formulario y decide si lo guarda.
  Future<void> clasificar(BuildContext contexto, StateSetter refrescar) async {
    refrescar(() => clasificando = true);
    Fila? r;
    Object? error;
    try {
      r = await ia.llamar('clasificar', {
        'peticion': const Uuid().v4(),
        'texto': '${titulo.text}\n\n${descripcion.text}'.trim(),
      });
    } catch (e) {
      error = e;
    }
    if (!contexto.mounted) return;
    refrescar(() {
      clasificando = false;
      tipo = r?['tipo_id'] as String? ?? tipo;
      prioridad = r?['prioridad'] as String? ?? prioridad;
      propuesta = error != null
          ? mensajeDeRechazo(error, 'proponer la clasificación')
          : r!['tipo_id'] == null && r['prioridad'] == null
              ? 'El texto no lo deja claro: elígelo a mano.'
              : 'Propuesta de la IA (${r['modelo']}), revísala: ${r['motivo'] ?? 'sin explicación'}';
    });
  }

  return mostrarFormulario(
    context,
    icono: Icons.report_problem_outlined,
    titulo: i == null ? 'Nueva incidencia' : 'Editar incidencia',
    boton: i == null ? 'Crear' : 'Guardar',
    campos: (contexto, refrescar) => [
      StackedField(
          label: 'Título',
          child: TextField(controller: titulo, autofocus: true)),
      if (i == null)
        FutureBuilder(
          future: funciones,
          builder: (_, f) => f.data?.contains('clasificacion') != true
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: Text(clasificando
                            ? 'Clasificando…'
                            : 'Proponer infraestructura y prioridad'),
                        onPressed: clasificando
                            ? null
                            : () => clasificar(contexto, refrescar)),
                    if (propuesta != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Semantics(
                              liveRegion: true, child: Text(propuesta!))),
                  ],
                ),
        ),
      desplegable('Zona', zona, opcionesArbol(catalogos.zonas, 'Sin indicar'),
          (v) => zona = v),
      desplegable('Infraestructura', tipo,
          opcionesArbol(catalogos.tipos, 'Sin indicar'), (v) => tipo = v),
      desplegable('Prioridad', prioridad, opcionesPrioridad,
          (v) => prioridad = v ?? prioridad),
      if (i == null) ...[
        botonFechaHora(contexto, 'Inicio de la incidencia', inicio,
            (f) => refrescar(() => inicio = f)),
        const Text(
            'La zona, la infraestructura, la prioridad y el inicio deciden el plazo. Se aplica al crear la incidencia y después no cambia.'),
      ] else if (i['sla_estado'] == 'ok')
        const Text(
            'El plazo ya está aplicado: estos cambios no lo modifican.'),
      desplegable('Proyecto', proyecto,
          {null: 'Sin proyecto', ...catalogos.proyectos}, (v) => proyecto = v),
      desplegable('Responsable', responsable,
          {null: 'Sin asignar', ...catalogos.personas}, (v) => responsable = v),
      StackedField(
          label: 'Afectación (clientes o servicios)',
          child: TextField(controller: afectacion, maxLines: 2)),
      StackedField(
          label: 'Descripción',
          child: TextField(controller: descripcion, maxLines: 5)),
      if (i != null)
        StackedField(
            label: 'Realidad observada',
            child: TextField(controller: realidad, maxLines: 3)),
    ],
    enviar: () async {
      if (titulo.text.trim().isEmpty) return 'Escribe un título.';
      final datos = {
        'titulo': titulo.text.trim(),
        'descripcion': oNulo(descripcion),
        'zona_id': zona,
        'tipo_id': tipo,
        'project_id': proyecto,
        'responsable_id': responsable,
        'prioridad': prioridad,
        'afectacion': oNulo(afectacion),
      };
      if (i == null) {
        aviso = await servicio.crear({
          ...datos,
          'inicio_en': inicio.toUtc().toIso8601String(),
          if (ticket != null) 'ticket_id': ticket['id'],
        }, clave: clave);
        id = clave;
      } else {
        await servicio.modificar(
            id!, {...datos, 'realidad_observada': oNulo(realidad)});
      }
      return null;
    },
    luego: () async {
      await luego(id!);
      if (aviso != null) {
        avisos.showSnackBar(SnackBar(
            content: Text(aviso!), duration: const Duration(seconds: 15)));
      }
    },
  );
}
