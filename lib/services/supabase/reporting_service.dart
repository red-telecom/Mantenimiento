import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/time_entry.dart';

class ProjectCompletionReport {
  final String projectId;
  final String projectName;
  final int totalTasks;
  final int completedTasks;
  final double completionPercentage;

  ProjectCompletionReport({
    required this.projectId,
    required this.projectName,
    required this.totalTasks,
    required this.completedTasks,
    required this.completionPercentage,
  });
}

/// Supabase implementation of ReportingService
class SupabaseReportingService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Get project completion rates
  Future<List<ProjectCompletionReport>> getProjectCompletionRates(
    String workspaceId, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      // Get all projects
      var projectsQuery = _supabase
          .from('projects')
          .select('id, name, status')
          .eq('workspace_id', workspaceId);
      if (startDate != null) {
        projectsQuery = projectsQuery.gte(
          'created_at',
          startDate.toIso8601String(),
        );
      }
      if (endDate != null) {
        projectsQuery = projectsQuery.lte(
          'created_at',
          endDate.toIso8601String(),
        );
      }
      final projectsResponse = await projectsQuery;

      final reports = <ProjectCompletionReport>[];

      for (final projectRow in projectsResponse) {
        final project = _normalizeRow(projectRow);
        final projectId = project['id']?.toString();
        if (projectId == null || projectId.isEmpty) {
          continue;
        }
        final projectName = project['name']?.toString() ?? 'Proyecto sin título';

        // Get all tasks for this project
        final tasksResponse = await _supabase
            .from('tasks')
            .select('is_complete, status, progress')
            .eq('workspace_id', workspaceId)
            .eq('project_id', projectId);

        final totalTasks = tasksResponse.length;
        if (totalTasks == 0) {
          reports.add(
            ProjectCompletionReport(
              projectId: projectId,
              projectName: projectName,
              totalTasks: 0,
              completedTasks: 0,
              completionPercentage: 0.0,
            ),
          );
          continue;
        }

        int completedTasks = 0;
        for (final taskRow in tasksResponse) {
          final task = _normalizeRow(taskRow);
          final isComplete = task['is_complete'] == true ||
              task['status'] == 'done' ||
              (task['progress'] is num && (task['progress'] as num) >= 100);
          if (isComplete) {
            completedTasks++;
          }
        }

        final completionPercentage = (completedTasks / totalTasks) * 100;

        reports.add(
          ProjectCompletionReport(
            projectId: projectId,
            projectName: projectName,
            totalTasks: totalTasks,
            completedTasks: completedTasks,
            completionPercentage: completionPercentage,
          ),
        );
      }

      return reports;
    } catch (e) {
      throw Exception('No se ha podido completar la operación: $e');
    }
  }

  // Summary/Dashboard Stats

  /// Get overall workspace statistics
  Future<Map<String, dynamic>> getWorkspaceStats(String workspaceId) async {
    try {
      // Get total projects
      final projectsResponse = await _supabase
          .from('projects')
          .select()
          .eq('workspace_id', workspaceId);

      final totalProjects = projectsResponse.length;

      // Get active projects (awarded, active, on_hold)
      const openStatuses = {'active', 'awarded', 'on_hold'};
      final activeProjects = projectsResponse
          .where((row) => openStatuses.contains(row['status']))
          .length;

      // Get total invoices this month
      final firstDayOfMonth = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        1,
      );
      final invoicesResponse = await _supabase
          .from('generated_documents')
          .select()
          .eq('workspace_id', workspaceId)
          .eq('document_type', 'invoice')
          .eq('status', 'signed')
          .not('paid_date', 'is', null)
          .gte('paid_date', firstDayOfMonth.toIso8601String());

      double monthlyRevenue = 0.0;
      for (final row in invoicesResponse) {
        final normalized = _normalizeRow(row);
        monthlyRevenue += (normalized['total_price'] as num?)?.toDouble() ?? 0.0;
      }

      // Get total labor hours this month
      final timeEntriesResponse = await _supabase
          .from('time_entries')
          .select()
          .eq('workspace_id', workspaceId)
          .eq('status', 'approved')
          .gte('date', firstDayOfMonth.toIso8601String());

      double monthlyLaborHours = 0.0;
      for (final row in timeEntriesResponse) {
        final timeEntry = TimeEntry.fromJson(
          _toTimeEntryFirestoreFormat(row),
          row['id'],
        );
        monthlyLaborHours +=
            timeEntry.regularHours +
            timeEntry.overtimeHours +
            timeEntry.doubleTimeHours;
      }

      return {
        'totalProjects': totalProjects,
        'activeProjects': activeProjects,
        'monthlyRevenue': monthlyRevenue,
        'monthlyLaborHours': monthlyLaborHours,
      };
    } catch (e) {
      throw Exception('No se ha podido completar la operación: $e');
    }
  }

  // Dashboard KPI Stats

  // Helper methods to convert Supabase format to Firestore format

  Map<String, dynamic> _toTimeEntryFirestoreFormat(dynamic row) {
    final normalized = _normalizeRow(row);
    return {
      'workspaceId': normalized['workspace_id'],
      'workerId': normalized['worker_id'],
      'projectId': normalized['project_id'],
      'taskId': normalized['task_id'],
      'date': normalized['date'] != null
          ? _FakeTimestamp(DateTime.parse(normalized['date'] as String))
          : _FakeTimestamp(DateTime.now()),
      'clockIn': normalized['clock_in'] != null
          ? _FakeTimestamp(DateTime.parse(normalized['clock_in'] as String))
          : _FakeTimestamp(DateTime.now()),
      'clockOut': normalized['clock_out'] != null
          ? _FakeTimestamp(DateTime.parse(normalized['clock_out'] as String))
          : null,
      'breakDuration': normalized['break_duration'] ?? 0,
      'totalDuration': normalized['total_duration'] ?? 0,
      'regularHours': (normalized['regular_hours'] as num?)?.toDouble() ?? 0.0,
      'overtimeHours':
          (normalized['overtime_hours'] as num?)?.toDouble() ?? 0.0,
      'doubleTimeHours':
          (normalized['double_time_hours'] as num?)?.toDouble() ?? 0.0,
      'hourlyRate': (normalized['hourly_rate'] as num?)?.toDouble() ?? 0.0,
      'regularCost': (normalized['regular_cost'] as num?)?.toDouble() ?? 0.0,
      'overtimeCost':
          (normalized['overtime_cost'] as num?)?.toDouble() ?? 0.0,
      'doubleTimeCost':
          (normalized['double_time_cost'] as num?)?.toDouble() ?? 0.0,
      'totalCost': (normalized['total_cost'] as num?)?.toDouble() ?? 0.0,
      'notes': normalized['notes'],
      'status': normalized['status'],
      'submittedAt': normalized['submitted_at'] != null
          ? _FakeTimestamp(
              DateTime.parse(normalized['submitted_at'] as String),
            )
          : null,
      'approvedBy': normalized['approved_by'],
      'approvedAt': normalized['approved_at'] != null
          ? _FakeTimestamp(
              DateTime.parse(normalized['approved_at'] as String),
            )
          : null,
      'rejectionReason': normalized['rejection_reason'],
      'createdAt': normalized['created_at'] != null
          ? _FakeTimestamp(
              DateTime.parse(normalized['created_at'] as String),
            )
          : _FakeTimestamp(DateTime.now()),
      'updatedAt': normalized['updated_at'] != null
          ? _FakeTimestamp(
              DateTime.parse(normalized['updated_at'] as String),
            )
          : _FakeTimestamp(DateTime.now()),
    };
  }

  Map<String, dynamic> _normalizeRow(dynamic row) {
    if (row is Map<String, dynamic>) {
      if (!row.containsKey('total_price') && row.containsKey('total_amount')) {
        return <String, dynamic>{...row, 'total_price': row['total_amount']};
      }
      return row;
    }
    if (row is Map) {
      final normalized = row.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      if (!normalized.containsKey('total_price') &&
          normalized.containsKey('total_amount')) {
        normalized['total_price'] = normalized['total_amount'];
      }
      return normalized;
    }
    throw StateError(
      'Unexpected Supabase row type: ${row.runtimeType}',
    );
  }
}

class _FakeTimestamp {
  final DateTime _dateTime;
  _FakeTimestamp(this._dateTime);
  DateTime toDate() => _dateTime;
}
