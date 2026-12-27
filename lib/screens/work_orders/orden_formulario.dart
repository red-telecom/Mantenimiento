import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../models/work_order.dart';
import '../../services/service_locator.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

Map<String?, String> get opcionesPrioridad =>
    {for (final p in WorkOrderPriority.values) p.wireValue: p.label};

/// Crea o modifica una orden de trabajo. Con [incidencia], la orden nueva queda vinculada a ella.
Future<void> editarOrden(
  BuildContext context, {
  required String empresa,
  required Catalogos catalogos,
  required Future<void> Function() luego,
  Fila? orden,
  Fila? incidencia,
}) async {
  final titulo = TextEditingController(
      text: (orden?['title'] ?? incidencia?['titulo']) as String?);
  final trabajo =
      TextEditingController(text: orden?['scope_of_work'] as String?);
  final lugar = TextEditingController(text: orden?['location'] as String?);
  var proyecto = (orden?['project_id'] ??
      incidencia?['project_id'] ??
      (catalogos.proyectos.length == 1
          ? catalogos.proyectos.keys.single
          : null)) as String?;
  var persona = orden?['assigned_to'] as String?;
  var contrata = orden?['vendor_id'] as String?;
  var cuadrilla = orden?['cuadrilla_id'] as String?;
  var prioridad =
      (orden?['priority'] ?? incidencia?['prioridad'] ?? 'normal') as String;
  var desde = fechaDe(orden?['scheduled_start']);
  var hasta = fechaDe(orden?['scheduled_end']);
  final incidencias = IncidenciaService(empresa);
  final antes = <String>{};
  if (orden != null && catalogos.habilidades.isNotEmpty) {
    if (!await aplicarCambio(
            context,
            () async => antes.addAll(
                await incidencias.habilidadesDeOrden(orden['id'] as String)),
            'abrir la orden',
            luego: () async {}) ||
        !context.mounted) {
      return;
    }
  }
  final habilidades = {...antes};
  // Una por ventana: si se pierde la respuesta, volver a pulsar «Crear» no abre otra orden.
  final clave = const Uuid().v4();
  await mostrarFormulario(
    context,
    icono: Icons.assignment_outlined,
    titulo: orden == null ? 'Nueva orden de trabajo' : 'Editar orden',
    boton: orden == null ? 'Crear' : 'Guardar',
    campos: (contexto, refrescar) => [
      if (catalogos.proyectos.isEmpty)
        const Text('Crea antes un proyecto: toda orden pertenece a uno.'),
      StackedField(
          label: 'Título',
          child: TextField(controller: titulo, autofocus: true)),
      StackedField(
          label: 'Trabajo que hay que hacer',
          child: TextField(controller: trabajo, maxLines: 4)),
      if (orden == null)
        desplegable(
            'Proyecto',
            proyecto,
            {null: 'Elige un proyecto', ...catalogos.proyectos},
            (v) => proyecto = v),
      desplegable('Persona asignada', persona,
          {null: 'Sin asignar', ...catalogos.personas}, (v) => persona = v),
      desplegable(
          'Cuadrilla',
          cuadrilla,
          {
            null: 'Sin cuadrilla',
            for (final c in catalogos.cuadrillas)
              if (c['activa'] == true || c['id'] == cuadrilla)
                c['id'] as String: c['nombre'] as String,
          },
          (v) => refrescar(() {
                cuadrilla = v;
                // Una cuadrilla es siempre de la misma contrata, o propia.
                if (v != null) {
                  contrata = catalogos.cuadrillas
                      .firstWhere((c) => c['id'] == v)['vendor_id'] as String?;
                }
              })),
      desplegable('Contrata', contrata,
          {null: 'Personal propio', ...catalogos.contratas}, (v) => contrata = v),
      desplegable('Prioridad', prioridad, opcionesPrioridad,
          (v) => prioridad = v ?? prioridad),
      if (catalogos.habilidades.isNotEmpty)
        StackedField(
          label: 'Habilidades necesarias',
          child: elegirVarias(catalogos.habilidades, habilidades, refrescar),
        ),
      StackedField(label: 'Lugar', child: TextField(controller: lugar)),
      botonFechaHora(contexto, 'Inicio previsto', desde,
          (f) => refrescar(() => desde = f)),
      botonFechaHora(
          contexto, 'Fin previsto', hasta, (f) => refrescar(() => hasta = f)),
    ],
    enviar: () async {
      if (titulo.text.trim().isEmpty) return 'Escribe un título.';
      if (proyecto == null) return 'Elige un proyecto.';
      if (desde != null && hasta != null && hasta!.isBefore(desde!)) {
        return 'El fin previsto es anterior al inicio.';
      }
      final servicio = ServiceLocator.workOrderService;
      final id = orden?['id'] as String? ?? clave;
      Future<void> cambia() => servicio.update(id, {
            // Repetir un alta: el proyecto pudo cambiarse entre los dos intentos.
            if (orden == null) 'project_id': proyecto,
            'title': titulo.text.trim(),
            'scope_of_work': oNulo(trabajo),
            'priority': prioridad,
            'assigned_to': persona,
            'vendor_id': contrata,
            'cuadrilla_id': cuadrilla,
            'location': oNulo(lugar),
            'scheduled_start': desde?.toUtc().toIso8601String(),
            'scheduled_end': hasta?.toUtc().toIso8601String(),
          });
      if (orden == null) {
        await altaSinDuplicar(
            () => servicio.create(
                  id: clave,
                  workspaceId: empresa,
                  projectId: proyecto!,
                  title: titulo.text.trim(),
                  scopeOfWork: oNulo(trabajo),
                  priority: WorkOrderPriority.fromWire(prioridad),
                  assignedTo: persona,
                  vendorId: contrata,
                  cuadrillaId: cuadrilla,
                  location: oNulo(lugar),
                  scheduledStart: desde,
                  scheduledEnd: hasta,
                  incidenciaId: incidencia?['id'] as String?,
                ), () async {
          await cambia();
          // Las habilidades pudieron llegar a guardarse.
          antes.addAll(await incidencias.habilidadesDeOrden(clave));
        });
      } else {
        await cambia();
      }
      await incidencias.relacionar('orden_habilidades', 'work_order_id', id,
          'skill_id', antes, habilidades);
      return null;
    },
    luego: luego,
  );
}
