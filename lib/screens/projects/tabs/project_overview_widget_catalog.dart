import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';

import '../../../models/widget_catalog_provider.dart';
import '../../home/dashboard_widget_catalog.dart';

/// Widget catalog for the project detail Overview tab.
class ProjectOverviewCatalog implements WidgetCatalogProvider {
  const ProjectOverviewCatalog();

  // Order is tuned so each row of the 3-col desktop grid is a coherent
  // group. Every widget defaults to 1/3 width except Recent Activity
  // (2/3 — anchors the bottom alongside Recent Notes at 1/3).
  //
  //   Row 1 (3 × 1/3): summary_kpis    active_alerts   project_details
  //                      ↑ status snapshot (financial KPIs, urgent
  //                        attention, metadata)
  //   Row 2 (3 × 1/3): project_timeline  phase_timeline  budget_burndown
  //                      ↑ schedule + money — "where are we, on budget?"
  //   Row 3 (3 × 1/3): location_weather  team_on_site   messaging_summary
  //                      ↑ where & who & talking
  //   Row 4 (1/3 + 2/3): recent_notes    recent_activity
  //                      ↑ notes + activity feed
  static const List<String> _defaultOrder = [
    'active_alerts',
    'project_details',
    'project_timeline',
    'phase_timeline',
    'location_weather',
    'team_on_site',
    'messaging_summary',
    'recent_notes',
    'recent_activity',
  ];

  static const Map<String, String> _labels = {
    'active_alerts': 'Alertas activas',
    'phase_timeline': 'Cronología de fases',
    'project_timeline': 'Cronograma',
    'project_details': 'Detalles del proyecto',
    'recent_activity': 'Actividad reciente',
    'location_weather': 'Ubicación y tiempo',
    'team_on_site': 'Equipo en el emplazamiento',
    'messaging_summary': 'Mensajes',
    'recent_notes': 'Notas recientes',
  };

  // All widgets default to 1/3 of the 12-col desktop grid (defaultW: 4) — three
  // cards per row at desktop, scaled by the breakpoint logic to ~2 per row on
  // tablet (8 col) and one per row on mobile (4 col, always full). Charts that
  // benefit from horizontal room (budget burndown, phase timeline) default
  // wider so they don't cramp at 1/3.
  static final Map<String, DashboardWidgetMeta> _widgets = {
    'active_alerts': const DashboardWidgetMeta(
      id: 'active_alerts',
      label: 'Alertas activas',
      icon: Icons.warning_amber,
      accentColor: AppColors.error,
      description: 'Incidencias que requieren atención en este proyecto',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
    'phase_timeline': const DashboardWidgetMeta(
      id: 'phase_timeline',
      label: 'Cronología de fases',
      icon: Icons.timeline,
      accentColor: Color(0xFF7C3AED),
      description: 'Las fases y el avance de cada una',
      // 1/3 width — phase cards wrap to 2-3 rows inside the card. The
      // dense vertical stack reads cleanly at narrow widths.
      defaultW: 4,
      defaultH: 3,
      autoHeight: true,
    ),
    'project_timeline': const DashboardWidgetMeta(
      id: 'project_timeline',
      label: 'Cronograma',
      icon: Icons.event,
      accentColor: Color(0xFF0284C7),
      description: 'Fechas de inicio y fin de un vistazo',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
    'project_details': const DashboardWidgetMeta(
      id: 'project_details',
      label: 'Detalles del proyecto',
      icon: Icons.info_outline,
      accentColor: Color(0xFF475569),
      description: 'Tipo, número y datos clave',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
    'recent_activity': const DashboardWidgetMeta(
      id: 'recent_activity',
      label: 'Actividad reciente',
      icon: Icons.history,
      accentColor: Color(0xFF4F46E5),
      description: 'Últimos eventos de este proyecto',
      // 2/3 width — anchors the bottom row paired with Recent Notes at
      // 1/3, so the activity feed has room for the longer event
      // descriptions and the row fills the grid cleanly (4 + 8 = 12).
      defaultW: 8,
      defaultH: 4,
      autoHeight: true,
    ),
    'location_weather': const DashboardWidgetMeta(
      id: 'location_weather',
      label: 'Ubicación y tiempo',
      icon: Icons.place,
      accentColor: Color(0xFF0891B2),
      description: 'Mapa del emplazamiento, dirección y tiempo',
      defaultW: 4,
      defaultH: 4,
      autoHeight: true,
    ),
    'team_on_site': const DashboardWidgetMeta(
      id: 'team_on_site',
      label: 'Equipo en el emplazamiento',
      icon: Icons.groups,
      accentColor: AppColors.warningDark,
      description: 'Quién está hoy en el emplazamiento',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
    'messaging_summary': const DashboardWidgetMeta(
      id: 'messaging_summary',
      label: 'Mensajes',
      icon: Icons.chat_bubble_outline,
      accentColor: Color(0xFFDB2777),
      description: 'Mensajes recientes sobre este proyecto',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
    'recent_notes': const DashboardWidgetMeta(
      id: 'recent_notes',
      label: 'Notas recientes',
      icon: Icons.sticky_note_2,
      accentColor: Color(0xFF8B5CF6),
      description: 'Últimas notas de este proyecto',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
  };

  @override
  List<String> get defaultOrder => _defaultOrder;

  @override
  List<String> get defaultHidden => const [];

  @override
  Map<String, String> get labels => _labels;

  @override
  DashboardWidgetMeta metaFor(String id) =>
      _widgets[id] ??
      DashboardWidgetMeta(
        id: id,
        label: id,
        icon: Icons.widgets,
        accentColor: const Color(0xFF64748B),
      );
}
