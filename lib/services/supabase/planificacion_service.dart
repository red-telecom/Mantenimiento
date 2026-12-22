import 'package:supabase_flutter/supabase_flutter.dart';

import 'incidencia_service.dart';
import 'zona_service.dart';

const conflictosPlan = {
  'solape': 'Coincide con',
  'no_disponible': 'La cuadrilla no está disponible',
  'zona': 'Fuera de las zonas de la cuadrilla',
  'habilidad': 'Falta en la cuadrilla la habilidad',
  'capacidad': 'Supera la jornada',
};

const _abiertas = ['draft', 'issued', 'in_progress', 'on_hold'];

/// Lunes de la semana de [dia], a las 00:00.
DateTime lunesDe(DateTime dia) =>
    DateTime(dia.year, dia.month, dia.day - dia.weekday + 1);

/// Lo que ocupa una orden: lo estimado, lo que ya tenía previsto o dos horas.
Duration duracionDe(Fila orden) {
  final horas = orden['estimated_hours'] as num?;
  final desde = fechaDe(orden['scheduled_start']);
  final hasta = fechaDe(orden['scheduled_end']);
  if (desde != null && hasta != null && hasta.isAfter(desde)) {
    return hasta.difference(desde);
  }
  return horas != null && horas > 0
      ? Duration(minutes: (horas * 60).round())
      : const Duration(hours: 2);
}

typedef Cambio = ({Fila orden, String? cuadrilla, DateTime inicio, DateTime fin});

/// Coloca las órdenes una detrás de otra a partir de [inicio].
List<Cambio> encadenar(
    List<Fila> ordenes, String? cuadrilla, DateTime inicio) {
  var cursor = inicio;
  return [
    for (final o in ordenes)
      (
        orden: o,
        cuadrilla: cuadrilla,
        inicio: cursor,
        fin: cursor = cursor.add(duracionDe(o)),
      )
  ];
}

/// Órdenes en el tiempo y en las cuadrillas (MR-040).
class PlanificacionService {
  PlanificacionService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  static const _campos = 'id, number, title, status, priority, zona_id, '
      'cuadrilla_id, assigned_to, vendor_id, scheduled_start, scheduled_end, '
      'estimated_hours, updated_at, orden_habilidades(skill_id)';

  Future<List<Fila>> semana(DateTime lunes) => _bd
      .from('work_orders')
      .select(_campos)
      .eq('workspace_id', empresa)
      .neq('status', 'cancelled')
      .gte('scheduled_start', lunes.toUtc().toIso8601String())
      .lt('scheduled_start',
          DateTime(lunes.year, lunes.month, lunes.day + 7)
              .toUtc()
              .toIso8601String())
      .order('scheduled_start');

  Future<List<Fila>> sinPlanificar() => _bd
      .from('work_orders')
      .select(_campos)
      .eq('workspace_id', empresa)
      .inFilter('status', _abiertas)
      .or('scheduled_start.is.null,scheduled_end.is.null')
      .order('created_at');

  Future<List<Fila>> disponibilidad(DateTime desde, DateTime hasta) => _bd
      .from('cuadrilla_disponibilidad')
      .select()
      .eq('workspace_id', empresa)
      .lt('desde', hasta.toUtc().toIso8601String())
      .gt('hasta', desde.toUtc().toIso8601String())
      .order('desde');

  /// Conflictos encontrados. Sin [aceptar], si hay alguno no se ha cambiado nada.
  Future<List<Fila>> planificar(List<Cambio> cambios,
          {bool aceptar = false}) async =>
      ((await _bd.rpc('ordenes_planificar', params: {
        'p_cambios': [
          for (final c in cambios)
            {
              'orden': c.orden['id'],
              'cuadrilla': c.cuadrilla,
              'inicio': c.inicio.toUtc().toIso8601String(),
              'fin': c.fin.toUtc().toIso8601String(),
              'visto': c.orden['updated_at'],
            }
        ],
        'p_aceptar': aceptar,
      })) as List)
          .cast<Fila>();
}
