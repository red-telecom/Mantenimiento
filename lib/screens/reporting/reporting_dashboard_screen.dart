import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../config/backend_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/reporting_provider.dart';
import '../../utils/workspace_gated_loader.dart';
import '../../theme/theme.dart';
import '../../utils/raw_data_export.dart';
import '../../widgets/common/module_header.dart';
import 'widgets/profit_loss_report_widget.dart';
import 'widgets/revenue_trends_widget.dart';
import 'widgets/labor_report_widget.dart';
import 'widgets/project_completion_widget.dart';
import 'widgets/wip_schedule_widget.dart';
import 'widgets/cash_flow_projection_widget.dart';
import 'widgets/workspace_stats_widget.dart';

class ReportingDashboardScreen extends StatefulWidget {
  const ReportingDashboardScreen({super.key});

  @override
  State<ReportingDashboardScreen> createState() =>
      _ReportingDashboardScreenState();
}

class _ReportingDashboardScreenState extends State<ReportingDashboardScreen>
    with WorkspaceGatedLoader {
  final RawDataExportService _rawDataExportService = RawDataExportService();

  // One-shot post-frame loading raced cold-load auth hydration: appUser was
  // still null, nothing was fetched, and the screen sat on its empty states
  // forever. WorkspaceGatedLoader re-fires the moment the workspace id is
  // available (and on workspace switches).
  @override
  void onWorkspaceReady(String workspaceId) {
    context.read<ReportingProvider>().load(workspaceId);
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final reportingProvider = context.watch<ReportingProvider>();
    final workspaceId = authProvider.appUser?.currentWorkspaceId;
    final chrome = ChromeColors.of(context);

    if (workspaceId == null) {
      return const Center(child: Text('Error: no se ha encontrado ningún espacio de trabajo'));
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Column(
        children: [
          const ModuleHeader(
            icon: Icons.assessment_outlined,
            title: 'Informes',
            description:
                'Avance de los trabajos y exportación de datos.',
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Workspace Stats Summary
                  WorkspaceStatsWidget(
              stats: reportingProvider.workspaceStats,
              isLoading:
                  reportingProvider.isLoading &&
                  reportingProvider.workspaceStats == null,
            ),

            if (BackendConfig.isSupabaseEnabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.base, AppSpacing.sm, AppSpacing.base, 0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Exportar datos'),
                    onPressed: () => _showExportBottomSheet(workspaceId),
                  ),
                ),
              ),

            // Report Content
            reportingProvider.error != null
                ? _buildErrorState(
                    reportingProvider.error!,
                    reportingProvider,
                    workspaceId,
                    chrome,
                  )
                : _buildReportContent(reportingProvider),
          ],
        ),
      ),
          ),
        ],
      ),
    );
  }

  Future<void> _showColumnGuide() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Guía de columnas CSV'),
          content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final type in _rawDataExportService.exportTypes)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('${type.label} CSV'),
                      children: [
                        for (final guide
                            in _rawDataExportService.getColumnGuide(type))
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                            ),
                            title: Text(
                              guide.column,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(guide.description),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  void _showExportBottomSheet(String workspaceId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          minChildSize: 0.3,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) {
            var isExporting = false;
            String? exportingLabel;

            return StatefulBuilder(
              builder: (context, setSheetState) {
                Future<void> runExport(
                  String label,
                  Future<void> Function() action,
                ) async {
                  if (isExporting) return;
                  setSheetState(() {
                    isExporting = true;
                    exportingLabel = label;
                  });
                  try {
                    await action();
                    if (!mounted) return;
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(content: Text('Exportación de $label iniciada')),
                    );
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(content: Text('No se ha podido exportar $label: $e')),
                    );
                  } finally {
                    if (mounted) {
                      setSheetState(() {
                        isExporting = false;
                        exportingLabel = null;
                      });
                    }
                  }
                }

                return Column(
                  children: [
                    // Drag handle
                    Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    // Header
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.base,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.download_for_offline_outlined,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Exportación de datos',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _showColumnGuide,
                            icon: const Icon(Icons.help_outline, size: 16),
                            label: const Text('Guía de columnas'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    // Content
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(AppSpacing.base),
                        children: [
                          // Export progress
                          if (isExporting) ...[
                            Card(
                              color: AppColors.infoLight,
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Row(
                                  children: [
                                    const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      'Preparando la exportación de ${exportingLabel ?? ''}...',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          // Raw Data section
                          Text(
                            'Datos sin procesar (CSV)',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          ListTile(
                            leading: const Icon(Icons.download),
                            title: const Text('Descargar todos los datos'),
                            subtitle: const Text(
                              'Exportar todas las tablas como archivos CSV',
                            ),
                            enabled: !isExporting,
                            onTap: () => runExport(
                              'Todos los datos',
                              () => _rawDataExportService
                                  .exportAll(workspaceId),
                            ),
                          ),
                          const Divider(),
                          for (final type
                              in _rawDataExportService.exportTypes) ...[
                            ListTile(
                              leading: const Icon(
                                Icons.file_download_outlined,
                                size: 20,
                              ),
                              title: Text(type.label),
                              enabled: !isExporting,
                              onTap: () => runExport(
                                type.label,
                                () => _rawDataExportService.exportType(
                                  type: type,
                                  workspaceId: workspaceId,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          // Import Templates section
                          Text(
                            'Plantillas de importación',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          ListTile(
                            leading: const Icon(Icons.table_view_outlined),
                            title: const Text('Descargar todas las plantillas'),
                            subtitle: const Text(
                              'Consigue plantillas en blanco para importar datos',
                            ),
                            enabled: !isExporting,
                            onTap: () => runExport(
                              'Todas las plantillas',
                              () =>
                                  _rawDataExportService.exportAllTemplates(),
                            ),
                          ),
                          const Divider(),
                          for (final type
                              in _rawDataExportService.exportTypes) ...[
                            ListTile(
                              leading: const Icon(
                                Icons.description_outlined,
                                size: 20,
                              ),
                              title: Text('${type.label} Template'),
                              enabled: !isExporting,
                              onTap: () => runExport(
                                'Plantilla de ${type.label}',
                                () => _rawDataExportService
                                    .exportTemplateType(type),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildReportContent(ReportingProvider provider) {
    if (provider.isLoading) {
      return const SizedBox(
        height: 300,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return ProjectCompletionWidget(reports: provider.completionReports);
  }

  Widget _buildErrorState(
    String error,
    ReportingProvider provider,
    String workspaceId,
    ChromeColors chrome,
  ) {
    return SizedBox(
      height: 300,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: AppColors.error),
            const SizedBox(height: 16),
            Text(
              'Error al cargar el informe',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: chrome.scaffoldText,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
              child: SelectableText(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: chrome.scaffoldTextSecondary),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                provider.load(workspaceId);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
