import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/activity_item.dart';
import '../../models/user.dart';
import 'user_service.dart';

/// Supabase implementation of DashboardService
class SupabaseDashboardService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final SupabaseUserService _userService = SupabaseUserService();

  /// Get recent activity across all collections
  Future<List<ActivityItem>> getRecentActivity(
    String workspaceId, {
    int limit = 20,
  }) async {
    try {
      final activities = <ActivityItem>[];

      // Get recent projects
      try {
        final projectsResponse = await _supabase
            .from('projects')
            .select()
            .eq('workspace_id', workspaceId)
            .order('updated_at', ascending: false)
            .limit(10);

        for (var row in projectsResponse) {
          activities.add(
            ActivityItem.fromDocument(
              collection: 'projects',
              data: _toProjectFirestoreFormat(row),
              id: row['id'],
            ),
          );
        }
      } catch (e) {
        // Continue with other collections
      }

      // Get recent tasks
      try {
        final tasksResponse = await _supabase
            .from('tasks')
            .select('*, projects(name)')
            .eq('workspace_id', workspaceId)
            .order('updated_at', ascending: false)
            .limit(10);

        for (var row in tasksResponse) {
          activities.add(
            ActivityItem.fromDocument(
              collection: 'tasks',
              data: _toTaskFirestoreFormat(row),
              id: row['id'],
            ),
          );
        }
      } catch (e) {
        // Continue with other collections
      }

      // Get recent customers
      try {
        final customersResponse = await _supabase
            .from('customers')
            .select()
            .eq('workspace_id', workspaceId)
            .order('created_at', ascending: false)
            .limit(5);

        for (var row in customersResponse) {
          activities.add(
            ActivityItem.fromDocument(
              collection: 'customers',
              data: _toCustomerFirestoreFormat(row),
              id: row['id'],
            ),
          );
        }
      } catch (e) {
        // Continue with other collections
      }

      // Get recent plans
      try {
        final plansResponse = await _supabase
            .from('plans')
            .select()
            .eq('workspace_id', workspaceId)
            .order('uploaded_at', ascending: false)
            .limit(5);

        for (var row in plansResponse) {
          activities.add(
            ActivityItem.fromDocument(
              collection: 'plans',
              data: _toPlanFirestoreFormat(row),
              id: row['id'],
            ),
          );
        }
      } catch (e) {
        // Continue with other collections
      }

      // Sort all activities by timestamp
      activities.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      // Take only the most recent items up to limit
      final recentActivities = activities.take(limit).toList();

      // Populate user names
      await _populateUserNames(recentActivities);

      return recentActivities;
    } catch (e) {
      return [];
    }
  }

  /// Populate user names for activities
  Future<void> _populateUserNames(List<ActivityItem> activities) async {
    final userIds = activities
        .where((a) => a.userId != null)
        .map((a) => a.userId!)
        .toSet();

    final userCache = <String, AppUser>{};

    for (var userId in userIds) {
      try {
        final user = await _userService.getUserById(userId);
        if (user != null) {
          userCache[userId] = user;
        }
      } catch (e) {
        // Continue with other users
      }
    }

    // Update activities with user names
    for (var i = 0; i < activities.length; i++) {
      if (activities[i].userId != null) {
        final user = userCache[activities[i].userId];
        if (user != null) {
          // Create new activity with updated userName
          activities[i] = ActivityItem(
            id: activities[i].id,
            type: activities[i].type,
            title: activities[i].title,
            description: activities[i].description,
            userId: activities[i].userId,
            userName: user.displayName ?? user.email,
            entityId: activities[i].entityId,
            entityName: activities[i].entityName,
            timestamp: activities[i].timestamp,
            metadata: activities[i].metadata,
          );
        }
      }
    }
  }

  // Helper methods to convert Supabase format to Firestore format

  Map<String, dynamic> _toProjectFirestoreFormat(Map<String, dynamic> row) {
    return {
      'workspaceId': row['workspace_id'],
      'name': row['name'],
      'description': row['description'],
      'status': row['status'],
      'customerId': row['customer_id'],
      'customerName': row['customer_name'],
      'contractAmount': row['contract_amount'],
      'address': row['address'],
      'createdAt': row['created_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['created_at']))
          : _FakeTimestamp(DateTime.now()),
      'updatedAt': row['updated_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['updated_at']))
          : _FakeTimestamp(DateTime.now()),
      'createdBy': row['created_by'],
    };
  }

  Map<String, dynamic> _toTaskFirestoreFormat(Map<String, dynamic> row) {
    final projectJoin = row['projects'] as Map<String, dynamic>?;
    return {
      'workspaceId': row['workspace_id'],
      'projectId': row['project_id'],
      'projectName': projectJoin?['name'],
      'title': row['title'],
      'description': row['description'],
      'status': row['status'],
      'isComplete': row['is_complete'],
      'priority': row['priority'],
      'dueDate': row['due_date'] != null
          ? _FakeTimestamp(DateTime.parse(row['due_date']))
          : null,
      'createdAt': row['created_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['created_at']))
          : _FakeTimestamp(DateTime.now()),
      'updatedAt': row['updated_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['updated_at']))
          : _FakeTimestamp(DateTime.now()),
      'createdBy': row['assigned_to'],
    };
  }

  Map<String, dynamic> _toCustomerFirestoreFormat(Map<String, dynamic> row) {
    return {
      'workspaceId': row['workspace_id'],
      'name': row['name'],
      'email': row['email'],
      'phone': row['phone'],
      'company': row['company'],
      'createdAt': row['created_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['created_at']))
          : _FakeTimestamp(DateTime.now()),
      'updatedAt': row['updated_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['updated_at']))
          : _FakeTimestamp(DateTime.now()),
      'createdBy': row['created_by'],
    };
  }

  Map<String, dynamic> _toPlanFirestoreFormat(Map<String, dynamic> row) {
    return {
      'workspaceId': row['workspace_id'],
      'projectId': row['project_id'],
      'name': row['name'],
      'fileName': row['file_name'],
      'uploadedAt': row['uploaded_at'] != null
          ? _FakeTimestamp(DateTime.parse(row['uploaded_at']))
          : _FakeTimestamp(DateTime.now()),
      'uploadedBy': row['uploaded_by'],
    };
  }
}

class _FakeTimestamp {
  final DateTime _dateTime;
  _FakeTimestamp(this._dateTime);
  DateTime toDate() => _dateTime;
}
