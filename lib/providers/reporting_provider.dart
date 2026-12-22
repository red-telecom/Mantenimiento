import 'package:flutter/foundation.dart';
import '../services/supabase/reporting_service.dart';
import '../services/service_locator.dart';
import '../utils/app_logger.dart';

class ReportingProvider extends ChangeNotifier {
  final dynamic _servicio = ServiceLocator.reportingService;

  bool isLoading = false;
  String? error;
  List<ProjectCompletionReport> completionReports = [];
  Map<String, dynamic>? workspaceStats;

  Future<void> load(String workspaceId) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      workspaceStats = await _servicio.getWorkspaceStats(workspaceId);
      completionReports = [
        for (final r in await _servicio.getProjectCompletionRates(workspaceId))
          ProjectCompletionReport(
            projectId: r.projectId as String,
            projectName: r.projectName as String,
            totalTasks: r.totalTasks as int,
            completedTasks: r.completedTasks as int,
            completionPercentage: (r.completionPercentage as num).toDouble(),
          ),
      ];
    } catch (e) {
      AppLogger.error('Error al cargar los informes', error: e);
      error = e.toString();
    }
    isLoading = false;
    notifyListeners();
  }
}
