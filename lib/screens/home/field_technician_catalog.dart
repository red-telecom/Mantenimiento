import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

import '../../models/widget_catalog_provider.dart';
import 'dashboard_widget_catalog.dart';

/// Widget catalog for the field technician dashboard.
///
/// Contains field-specific widgets (schedule, time clock, forms, etc.)
/// plus a curated subset of the shared manager widgets.
class FieldTechnicianCatalog implements WidgetCatalogProvider {
  String projectTerminology;

  FieldTechnicianCatalog({this.projectTerminology = 'Proyectos'});

  static const List<String> _defaultOrder = [
    'getting_started',
    'todays_schedule',
    'driving_directions',
    'safety_checklist',
    'pending_forms',
    'my_tasks',
    'job_site_weather',
    'photo_upload_queue',
    'messaging_summary',
    'material_usage',
    'active_projects',
    'recent_activity',
  ];

  static const List<String> _defaultHidden = [
    'material_usage',
    'active_projects',
    'recent_activity',
  ];

  static const Map<String, String> _labels = {
    'getting_started': 'Primeros pasos',
    'todays_schedule': "Planificación de hoy",
    'driving_directions': 'Indicaciones para llegar',
    'safety_checklist': 'Lista de seguridad',
    'pending_forms': 'Formularios pendientes',
    'job_site_weather': 'Tiempo en el emplazamiento',
    'photo_upload_queue': 'Cola de subida de fotos',
    'material_usage': 'Uso de material',
    'my_tasks': 'Mis tareas',
    'active_projects': 'Proyectos activos',
    'messaging_summary': 'Resumen de mensajes',
    'recent_activity': 'Actividad reciente',
  };

  static final Map<String, DashboardWidgetMeta> _widgets = {
    'getting_started': const DashboardWidgetMeta(
      id: 'getting_started',
      label: 'Primeros pasos',
      icon: Icons.rocket_launch,
      accentColor: AppColors.success,
      description: 'Lista de configuración para preparar tu espacio de trabajo',
      defaultSize: 'full',
      defaultH: 3,
      autoHeight: true,
    ),
    'todays_schedule': const DashboardWidgetMeta(
      id: 'todays_schedule',
      label: "Planificación de hoy",
      icon: Icons.calendar_today,
      accentColor: Color(0xFF2563EB),
      description: 'Tus trabajos y tareas planificados para hoy',
      defaultSize: 'full',
      defaultH: 3,
      needsProjectData: true,
      needsTaskData: true,
      autoHeight: true,
    ),
    'driving_directions': const DashboardWidgetMeta(
      id: 'driving_directions',
      label: 'Indicaciones para llegar',
      icon: Icons.directions_car,
      accentColor: Color(0xFF0891B2),
      description: "Cómo llegar a los emplazamientos de hoy",
      needsProjectData: true,
      needsTaskData: true,
      defaultSize: 'full',
      defaultH: 3,
    ),
    'safety_checklist': const DashboardWidgetMeta(
      id: 'safety_checklist',
      label: 'Lista de seguridad',
      icon: Icons.health_and_safety,
      accentColor: AppColors.error,
      description: 'Comprobaciones de seguridad diarias antes de empezar a trabajar',
      defaultH: 3,
      autoHeight: true,
    ),
    'pending_forms': const DashboardWidgetMeta(
      id: 'pending_forms',
      label: 'Formularios pendientes',
      icon: Icons.assignment,
      accentColor: AppColors.warningDark,
      description: 'Formularios de campo pendientes de rellenar',
      needsProjectData: true,
      defaultH: 3,
      autoHeight: true,
    ),
    'job_site_weather': const DashboardWidgetMeta(
      id: 'job_site_weather',
      label: 'Tiempo en el emplazamiento',
      icon: Icons.wb_sunny,
      accentColor: Color(0xFFE8973A),
      description: 'El tiempo en los emplazamientos que tienes asignados',
      needsProjectData: true,
      defaultH: 2,
      minH: 2,
    ),
    'photo_upload_queue': const DashboardWidgetMeta(
      id: 'photo_upload_queue',
      label: 'Cola de subida de fotos',
      icon: Icons.camera_alt,
      accentColor: Color(0xFF4F46E5),
      description: 'Fotos de campo pendientes de subir',
      needsProjectData: true,
      defaultH: 3,
      autoHeight: true,
    ),
    'material_usage': const DashboardWidgetMeta(
      id: 'material_usage',
      label: 'Uso de material',
      icon: Icons.inventory,
      accentColor: Color(0xFFE8973A),
      description: 'Registra los materiales usados en el trabajo',
      defaultSize: 'full',
      defaultH: 3,
      needsProjectData: true,
    ),
    // Shared widgets from manager catalog.
    'my_tasks': const DashboardWidgetMeta(
      id: 'my_tasks',
      label: 'Mis tareas',
      icon: Icons.check_circle_outline,
      accentColor: AppColors.warningDark,
      description: 'Tareas asignadas a ti, las vencidas primero',
      defaultSize: 'full',
      defaultH: 3,
      needsProjectData: true,
      needsTaskData: true,
      autoHeight: true,
    ),
    'active_projects': const DashboardWidgetMeta(
      id: 'active_projects',
      label: 'Proyectos activos',
      icon: Icons.folder_open,
      accentColor: Color(0xFF0891B2),
      description: 'Tus proyectos en curso de un vistazo',
      needsProjectData: true,
      defaultH: 3,
      autoHeight: true,
    ),
    'messaging_summary': const DashboardWidgetMeta(
      id: 'messaging_summary',
      label: 'Resumen de mensajes',
      icon: Icons.chat_bubble_outline,
      accentColor: Color(0xFFDB2777),
      description: 'Conversaciones sin leer y mensajes recientes',
      defaultH: 2,
      autoHeight: true,
    ),
    'recent_activity': const DashboardWidgetMeta(
      id: 'recent_activity',
      label: 'Actividad reciente',
      icon: Icons.timeline,
      accentColor: Color(0xFF4F46E5),
      description: 'Últimos cambios en tu espacio de trabajo',
      defaultH: 3,
      autoHeight: true,
    ),
  };

  @override
  List<String> get defaultOrder => _defaultOrder;

  @override
  List<String> get defaultHidden => _defaultHidden;

  @override
  Map<String, String> get labels => {
        for (final entry in _labels.entries)
          entry.key: entry.key == 'active_projects'
              ? '$projectTerminology activos'
              : entry.value,
      };

  @override
  DashboardWidgetMeta metaFor(String id) {
    final base = _widgets[id];
    if (id == 'active_projects' && base != null) {
      return DashboardWidgetMeta(
        id: base.id,
        label: '$projectTerminology activos',
        icon: base.icon,
        accentColor: base.accentColor,
        defaultSize: base.defaultSize,
        needsProjectData: base.needsProjectData,
        needsTaskData: base.needsTaskData,
        description: base.description,
        defaultW: base.defaultW,
        defaultH: base.defaultH,
        minW: base.minW,
        minH: base.minH,
        maxW: base.maxW,
        maxH: base.maxH,
        autoHeight: base.autoHeight,
      );
    }
    return base ??
        DashboardWidgetMeta(
          id: id,
          label: id,
          icon: Icons.widgets,
          accentColor: const Color(0xFF64748B),
        );
  }
}
