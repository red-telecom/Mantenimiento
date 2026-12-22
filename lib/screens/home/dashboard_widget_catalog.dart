import 'package:flutter/material.dart';
import '../../models/widget_catalog_provider.dart';
import '../../theme/theme.dart';

/// Metadata for a single dashboard widget.
///
/// Grid sizing fields ([defaultW], [defaultH], [minW], [minH], [maxW], [maxH],
/// [autoHeight]) are used by the v3 grid layout system. They're optional and
/// fall back to values derived from [defaultSize] for widgets that haven't
/// been explicitly tuned.
class DashboardWidgetMeta {
  final String id;
  final String label;
  final IconData icon;
  final Color accentColor;
  final String defaultSize; // "half" | "full"
  final bool needsProjectData;
  final bool needsTaskData;

  /// One-line summary of what the widget shows, displayed in the manage-
  /// widgets sheet so users can decide what to show without trial and error.
  /// May contain the words "Project"/"Projects" — render through
  /// [substituteProjectTerminology] like [label].
  final String description;

  /// Default width in 12-column grid units. If null, derived from [defaultSize]
  /// (half → 6, full → 12).
  final int? defaultW;

  /// Default height in row units (one row unit ≈ 64px). If null, defaults to 3.
  final int? defaultH;

  /// Minimum width the user can resize to. Defaults to 2 (1/6 of a 12-col
  /// desktop grid), so widgets can be packed compactly side by side.
  final int minW;

  /// Minimum height the user can resize to. Defaults to 1, letting sparse
  /// widgets (e.g. an empty alerts feed) shrink instead of leaving dead space.
  final int minH;

  /// Maximum width. Null = no cap (subject to grid columns).
  final int? maxW;

  /// Maximum height. Null = no cap.
  final int? maxH;

  /// When true, the widget reports its content height and the grid shrinks `h`
  /// to match (clamped to [minH]). Used for variable-content lists/feeds to
  /// avoid trailing visual gaps.
  final bool autoHeight;

  const DashboardWidgetMeta({
    required this.id,
    required this.label,
    required this.icon,
    required this.accentColor,
    this.defaultSize = 'half',
    this.needsProjectData = false,
    this.needsTaskData = false,
    this.description = '',
    this.defaultW,
    this.defaultH,
    this.minW = 2,
    this.minH = 1,
    this.maxW,
    this.maxH,
    this.autoHeight = false,
  });

  /// Effective default width on a 12-column desktop grid.
  int get desktopDefaultW =>
      defaultW ?? (defaultSize == 'full' ? 12 : 6);

  /// Effective default height in row units.
  int get desktopDefaultH => defaultH ?? 3;
}

/// Public catalog of all available dashboard widgets with metadata.
class DashboardWidgetCatalog {
  DashboardWidgetCatalog._();

  // Order is tuned so each row of the 3-col desktop grid is a coherent
  // group. Every widget defaults to 1/3 width except the dismissable
  // onboarding banner (full row at top) and Recent Activity (2/3, anchors
  // the bottom alongside Messaging).
  //
  //   Row 1 (full):   getting_started
  //   Row 2 (3 × 1/3): daily_summary    weekly_digest    todays_schedule
  //                      ↑ at-a-glance period summaries + today's plan
  //   Row 3 (3 × 1/3): my_tasks         active_projects  recent_projects
  //                      ↑ your work + portfolio
  //   Row 4 (3 × 1/3): financial_summary  team_utilization  capacity_alerts
  //                      ↑ health: money + team
  //   Row 5 (1/3 + 2/3): messaging_summary  recent_activity
  //                      ↑ communications + activity feed
  static const List<String> defaultOrder = [
    'getting_started',
    'todays_schedule',
    'my_tasks',
    'active_projects',
    'recent_projects',
    'messaging_summary',
    'recent_activity',
  ];

  static const Map<String, String> labels = {
    'getting_started': 'Primeros pasos',
    'recent_projects': 'Proyectos recientes',
    'active_projects': 'Proyectos activos',
    'my_tasks': 'Mis tareas',
    'todays_schedule': "Planificación de hoy",
    'messaging_summary': 'Resumen de mensajes',
    'recent_activity': 'Actividad reciente',
  };

  // Default widget widths are designed for a 3-per-row desktop layout on the
  // 12-col grid (most widgets at defaultW: 4 = a third). The breakpoint
  // scaler maps that to ~3/8 width on tablet (~2 per row) and a full row on
  // mobile. Widgets that genuinely benefit from horizontal room — the
  // onboarding banner, the schedule, the team chart — default to wider spans
  // (8 or 12) so they don't cramp.
  static final Map<String, DashboardWidgetMeta> widgets = {
    'getting_started': const DashboardWidgetMeta(
      id: 'getting_started',
      label: 'Primeros pasos',
      icon: Icons.rocket_launch,
      accentColor: AppColors.success,
      description: 'Lista de configuración para preparar tu espacio de trabajo',
      defaultW: 12,
      defaultH: 3,
      autoHeight: true,
    ),
    'recent_projects': const DashboardWidgetMeta(
      id: 'recent_projects',
      label: 'Proyectos recientes',
      icon: Icons.history,
      accentColor: AppColors.success,
      description: 'Proyectos que has visto últimamente',
      needsProjectData: true,
      defaultW: 4,
      defaultH: 3,
      autoHeight: true,
    ),
    'active_projects': const DashboardWidgetMeta(
      id: 'active_projects',
      label: 'Proyectos activos',
      icon: Icons.folder_open,
      accentColor: Color(0xFF0891B2),
      description: 'Tus proyectos en curso de un vistazo',
      needsProjectData: true,
      defaultW: 4,
      defaultH: 3,
      autoHeight: true,
    ),
    'my_tasks': const DashboardWidgetMeta(
      id: 'my_tasks',
      label: 'Mis tareas',
      icon: Icons.check_circle_outline,
      accentColor: AppColors.warningDark,
      description: 'Tareas asignadas a ti, las vencidas primero',
      needsProjectData: true,
      needsTaskData: true,
      defaultW: 4,
      defaultH: 3,
      autoHeight: true,
    ),
    'messaging_summary': const DashboardWidgetMeta(
      id: 'messaging_summary',
      label: 'Resumen de mensajes',
      icon: Icons.chat_bubble_outline,
      accentColor: Color(0xFFDB2777),
      description: 'Conversaciones sin leer y mensajes recientes',
      defaultW: 4,
      defaultH: 2,
      autoHeight: true,
    ),
    'recent_activity': const DashboardWidgetMeta(
      id: 'recent_activity',
      label: 'Actividad reciente',
      icon: Icons.timeline,
      accentColor: Color(0xFF4F46E5),
      description: 'Últimos cambios en tu espacio de trabajo',
      // 2/3 width — the activity feed is a long vertical list of events,
      // and using 2/3 lets it anchor the bottom row of the dashboard
      // alongside the 1/3-wide Messaging card (4 + 8 = 12 fills the row).
      defaultW: 8,
      defaultH: 3,
      autoHeight: true,
    ),
    'todays_schedule': const DashboardWidgetMeta(
      id: 'todays_schedule',
      label: "Planificación de hoy",
      icon: Icons.calendar_today,
      accentColor: Color(0xFF2563EB),
      description: 'Proyectos y tareas planificados para hoy',
      // 1/3 width — sits in the top "at-a-glance" row alongside the daily
      // and weekly summaries, and the empty state stays proportional.
      defaultW: 4,
      defaultH: 3,
      needsProjectData: true,
      needsTaskData: true,
      autoHeight: true,
    ),
  };

  /// Returns metadata for a widget, with a sensible fallback.
  static DashboardWidgetMeta metaFor(String id) {
    return metaForWithTerminology(id, 'Proyectos');
  }

  /// Returns metadata for a widget, using workspace terminology where relevant.
  static DashboardWidgetMeta metaForWithTerminology(
    String id,
    String projectTerminology,
  ) {
    final baseMeta =
        widgets[id] ??
        DashboardWidgetMeta(
          id: id,
          label: id,
          icon: Icons.widgets,
          accentColor: const Color(0xFF64748B),
        );

    if (id == 'recent_projects') {
      return _withLabel(baseMeta, '$projectTerminology recientes');
    }

    if (id == 'active_projects') {
      return _withLabel(baseMeta, '$projectTerminology activos');
    }

    return baseMeta;
  }

  static DashboardWidgetMeta _withLabel(DashboardWidgetMeta m, String label) =>
      DashboardWidgetMeta(
        id: m.id,
        label: label,
        icon: m.icon,
        accentColor: m.accentColor,
        defaultSize: m.defaultSize,
        needsProjectData: m.needsProjectData,
        needsTaskData: m.needsTaskData,
        description: m.description,
        defaultW: m.defaultW,
        defaultH: m.defaultH,
        minW: m.minW,
        minH: m.minH,
        maxW: m.maxW,
        maxH: m.maxH,
        autoHeight: m.autoHeight,
      );
}

/// Instance wrapper that delegates to [DashboardWidgetCatalog] statics,
/// implementing [WidgetCatalogProvider] so it can be injected into
/// [DashboardEditController].
class DashboardCatalogInstance implements WidgetCatalogProvider {
  String projectTerminology;
  final List<String> _excludedWidgetIds;

  DashboardCatalogInstance({
    this.projectTerminology = 'Proyectos',
    List<String> excludedWidgetIds = const [],
  }) : _excludedWidgetIds = excludedWidgetIds;

  @override
  List<String> get defaultOrder => DashboardWidgetCatalog.defaultOrder
      .where((id) => !_excludedWidgetIds.contains(id))
      .toList(growable: false);

  @override
  List<String> get defaultHidden => const [];

  @override
  Map<String, String> get labels => Map.unmodifiable({
    for (final entry in DashboardWidgetCatalog.labels.entries)
      if (!_excludedWidgetIds.contains(entry.key))
        entry.key: switch (entry.key) {
          'recent_projects' => '$projectTerminology recientes',
          'active_projects' => '$projectTerminology activos',
          _ => entry.value,
        },
  });

  @override
  DashboardWidgetMeta metaFor(String id) =>
      DashboardWidgetCatalog.metaForWithTerminology(id, projectTerminology);
}
