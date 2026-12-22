import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../config/supabase_config.dart';
import '../../models/app_notification.dart';
import '../../models/field_form_template.dart';
import '../../models/field_form_submission.dart';
import '../../models/form_field_definition.dart';
import '../../models/form_field_type.dart';
import '../../utils/app_logger.dart';
import 'notification_service.dart';
import 'storage_service.dart';

class FieldFormService {
  final SupabaseClient _supabase = Supabase.instance.client;
  final SupabaseStorageService _storage = SupabaseStorageService();
  final SupabaseNotificationService _notificationService =
      SupabaseNotificationService();
  final _uuid = const Uuid();

  // =========================================================
  // Templates
  // =========================================================

  Stream<List<FieldFormTemplate>> getTemplates(String workspaceId) {
    return _supabase
        .from('field_form_templates')
        .stream(primaryKey: ['id'])
        .eq('workspace_id', workspaceId)
        .order('name', ascending: true)
        .map((rows) => rows.map(FieldFormTemplate.fromRow).toList());
  }

  Future<List<FieldFormTemplate>> getDefaultTemplates(
    String workspaceId,
  ) async {
    final rows = await _supabase
        .from('field_form_templates')
        .select()
        .eq('workspace_id', workspaceId)
        .eq('is_default', true)
        .order('name', ascending: true);
    return rows.map<FieldFormTemplate>(FieldFormTemplate.fromRow).toList();
  }

  Future<FieldFormTemplate?> getTemplate(String templateId) async {
    final row = await _supabase
        .from('field_form_templates')
        .select()
        .eq('id', templateId)
        .maybeSingle();
    if (row == null) return null;
    return FieldFormTemplate.fromRow(row);
  }

  Future<FieldFormTemplate> createTemplate({
    required String workspaceId,
    required String name,
    String? description,
    FieldFormCategory category = FieldFormCategory.custom,
    List<FormFieldDefinition> fields = const [],
    bool requiresTechSignature = false,
    bool requiresSupervisorSignature = false,
    bool requiresCustomerSignature = false,
    bool isDefault = false,
    List<String> defaultTaskCategories = const [],
    String? defaultKey,
    int? defaultVersion,
    String? defaultSeedHash,
    required String createdBy,
  }) async {
    final row = await _supabase
        .from('field_form_templates')
        .insert({
          'workspace_id': workspaceId,
          'name': name,
          'description': description,
          'category': category.name,
          'fields': fields.map((f) => f.toJson()).toList(),
          'requires_tech_signature': requiresTechSignature,
          'requires_supervisor_signature': requiresSupervisorSignature,
          'requires_customer_signature': requiresCustomerSignature,
          'is_default': isDefault,
          'default_task_categories': defaultTaskCategories,
          'default_key': defaultKey,
          'default_version': defaultVersion,
          'default_seed_hash': defaultSeedHash,
          'created_by': createdBy,
        })
        .select()
        .single();
    return FieldFormTemplate.fromRow(row);
  }

  /// Set [clearDescription] to true to remove an existing description.
  Future<void> updateTemplate({
    required String templateId,
    String? name,
    String? description,
    bool clearDescription = false,
    FieldFormCategory? category,
    List<FormFieldDefinition>? fields,
    bool? requiresTechSignature,
    bool? requiresSupervisorSignature,
    bool? requiresCustomerSignature,
    bool? isDefault,
    List<String>? defaultTaskCategories,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name;
    if (description != null) {
      updates['description'] = description;
    } else if (clearDescription) {
      updates['description'] = null;
    }
    if (category != null) updates['category'] = category.name;
    if (fields != null) {
      updates['fields'] = fields.map((f) => f.toJson()).toList();
    }
    if (requiresTechSignature != null) {
      updates['requires_tech_signature'] = requiresTechSignature;
    }
    if (requiresSupervisorSignature != null) {
      updates['requires_supervisor_signature'] = requiresSupervisorSignature;
    }
    if (requiresCustomerSignature != null) {
      updates['requires_customer_signature'] = requiresCustomerSignature;
    }
    if (isDefault != null) updates['is_default'] = isDefault;
    if (defaultTaskCategories != null) {
      updates['default_task_categories'] = defaultTaskCategories;
    }
    if (updates.isEmpty) return;
    await _supabase
        .from('field_form_templates')
        .update(updates)
        .eq('id', templateId);
  }

  Future<void> deleteTemplate(String templateId) async {
    await _supabase.from('field_form_templates').delete().eq('id', templateId);
  }

  Future<FieldFormTemplate> duplicateTemplate({
    required String templateId,
    required String createdBy,
    String? name,
  }) async {
    final original = await getTemplate(templateId);
    if (original == null) throw Exception('No se ha encontrado la plantilla');
    return createTemplate(
      workspaceId: original.workspaceId,
      name: name ?? '${original.name} (Copy)',
      description: original.description,
      category: original.category,
      fields: original.fields,
      requiresTechSignature: original.requiresTechSignature,
      requiresSupervisorSignature: original.requiresSupervisorSignature,
      requiresCustomerSignature: original.requiresCustomerSignature,
      isDefault: false,
      defaultTaskCategories: original.defaultTaskCategories,
      createdBy: createdBy,
    );
  }

  // =========================================================
  // Submissions
  // =========================================================

  Stream<List<FieldFormSubmission>> getSubmissions(
    String workspaceId, {
    String? taskId,
    String? projectId,
    FieldFormStatus? status,
  }) {
    // Streams don't support multiple eq filters via .stream(), so we use
    // a one-time fetch + periodic refresh pattern via a realtime channel
    // for filtered queries. For the base workspace stream this is fine.
    var query = _supabase
        .from('field_form_submissions')
        .stream(primaryKey: ['id'])
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false);

    return query.map((rows) {
      var submissions = rows.map(FieldFormSubmission.fromRow).toList();
      if (taskId != null) {
        submissions = submissions.where((s) => s.taskId == taskId).toList();
      }
      if (projectId != null) {
        submissions = submissions
            .where((s) => s.projectId == projectId)
            .toList();
      }
      if (status != null) {
        submissions = submissions.where((s) => s.status == status).toList();
      }
      return submissions;
    });
  }

  Future<FieldFormSubmission?> getSubmission(String submissionId) async {
    final row = await _supabase
        .from('field_form_submissions')
        .select()
        .eq('id', submissionId)
        .maybeSingle();
    if (row == null) return null;
    return FieldFormSubmission.fromRow(row);
  }

  Future<FieldFormSubmission> createSubmission({
    required String workspaceId,
    required String templateId,
    required String templateName,
    String? projectId,
    String? taskId,
    String? title,
    required String filledById,
    required String filledByName,
    Map<String, dynamic> data = const {},
    List<String> attachedPhotoIds = const [],
    List<String> notifiedUserIds = const [],
  }) async {
    final now = DateTime.now();
    final row = await _supabase
        .from('field_form_submissions')
        .insert({
          'workspace_id': workspaceId,
          'template_id': templateId,
          'template_name': templateName,
          'project_id': projectId,
          'task_id': taskId,
          'title': title,
          'status': FieldFormStatus.draft.name,
          'data': data,
          'filled_by_id': filledById,
          'filled_by_name': filledByName,
          'filled_at': now.toIso8601String(),
          if (attachedPhotoIds.isNotEmpty)
            'attached_photo_ids': attachedPhotoIds,
          if (notifiedUserIds.isNotEmpty)
            'notified_user_ids': notifiedUserIds,
        })
        .select()
        .single();
    return FieldFormSubmission.fromRow(row);
  }

  Future<void> saveProgress({
    required String submissionId,
    required Map<String, dynamic> data,
    String? notes,
    List<String>? attachedPhotoIds,
    List<String>? notifiedUserIds,
  }) async {
    final updates = <String, dynamic>{'data': data};
    if (notes != null) updates['notes'] = notes;
    if (attachedPhotoIds != null) {
      updates['attached_photo_ids'] = attachedPhotoIds;
    }
    if (notifiedUserIds != null) {
      updates['notified_user_ids'] = notifiedUserIds;
    }
    await _supabase
        .from('field_form_submissions')
        .update(updates)
        .eq('id', submissionId);
  }

  Future<void> submitForm(String submissionId) async {
    await _supabase
        .from('field_form_submissions')
        .update({
          'status': FieldFormStatus.submitted.name,
          'submitted_at': DateTime.now().toIso8601String(),
        })
        .eq('id', submissionId);

    await _notifySubscribers(submissionId);
  }

  /// Fires an in-app notification to every user in `notified_user_ids` for the
  /// submitted form. Best-effort — failures are logged but don't break submit.
  Future<void> _notifySubscribers(String submissionId) async {
    try {
      final row = await _supabase
          .from('field_form_submissions')
          .select(
              'workspace_id, template_name, filled_by_name, notified_user_ids, filled_by_id, project_id')
          .eq('id', submissionId)
          .maybeSingle();
      if (row == null) return;
      final ids =
          (row['notified_user_ids'] as List?)?.cast<String>() ?? const [];
      if (ids.isEmpty) return;

      final workspaceId = row['workspace_id'] as String;
      final templateName = row['template_name'] as String? ?? 'un formulario';
      final filledByName = row['filled_by_name'] as String? ?? 'A teammate';
      final filledById = row['filled_by_id'] as String?;
      final projectId = row['project_id'] as String?;

      for (final userId in ids) {
        // Skip notifying the submitter themselves if they checked themselves.
        if (userId == filledById) continue;
        await _notificationService.createNotification(
          userId: userId,
          workspaceId: workspaceId,
          type: AppNotificationTypes.formSubmission,
          title: '$filledByName ha enviado $templateName',
          body: 'Toca para revisar el formulario enviado.',
          metadata: {
            'submissionId': submissionId,
            if (projectId != null) 'projectId': projectId,
          },
        );
      }
    } catch (e) {
      AppLogger.warning('Failed to dispatch form submission notifications',
          metadata: {'submissionId': submissionId, 'error': e.toString()});
    }
  }

  Future<void> approveSubmission(String submissionId) async {
    await _supabase
        .from('field_form_submissions')
        .update({'status': FieldFormStatus.approved.name})
        .eq('id', submissionId);
  }

  Future<void> rejectSubmission(String submissionId, {String? reason}) async {
    final updates = <String, dynamic>{'status': FieldFormStatus.rejected.name};
    if (reason != null) updates['notes'] = reason;
    await _supabase
        .from('field_form_submissions')
        .update(updates)
        .eq('id', submissionId);
  }

  Future<void> deleteSubmission(String submissionId) async {
    await _supabase
        .from('field_form_submissions')
        .delete()
        .eq('id', submissionId);
  }

  // =========================================================
  // Signing
  // =========================================================

  /// Sign as technician. Called internally when the tech submits the form.
  Future<void> signAsTechnician({
    required String submissionId,
    required String workspaceId,
    required Uint8List signatureBytes,
    required String name,
    required String email,
    String? ip,
  }) async {
    final url = await _storage.uploadSignature(
      signatureBytes: signatureBytes,
      workspaceId: workspaceId,
      documentId: submissionId,
    );
    await _supabase
        .from('field_form_submissions')
        .update({
          'tech_signature_url': url,
          'tech_signed_by_name': name,
          'tech_signed_by_email': email,
          'tech_signed_at': DateTime.now().toIso8601String(),
          if (ip != null) 'tech_signature_ip': ip,
        })
        .eq('id', submissionId);
  }

  /// Sign as supervisor. Called by a supervisor reviewing the submission.
  Future<void> signAsSupervisor({
    required String submissionId,
    required String workspaceId,
    required Uint8List signatureBytes,
    required String name,
    required String email,
    String? ip,
  }) async {
    final url = await _storage.uploadSignature(
      signatureBytes: signatureBytes,
      workspaceId: workspaceId,
      documentId: submissionId,
    );
    await _supabase
        .from('field_form_submissions')
        .update({
          'supervisor_signature_url': url,
          'supervisor_signed_by_name': name,
          'supervisor_signed_by_email': email,
          'supervisor_signed_at': DateTime.now().toIso8601String(),
          if (ip != null) 'supervisor_signature_ip': ip,
        })
        .eq('id', submissionId);
  }

  /// Creates a public sign link for customer signing.
  /// Returns the full URL the customer should visit.
  Future<String> createCustomerSignLink({
    required String submissionId,
    required String workspaceId,
    String? recipientEmail,
    Duration validity = const Duration(days: 30),
    required String createdBy,
  }) async {
    final token = _uuid.v4().replaceAll('-', '');
    final expiresAt = DateTime.now().add(validity);

    await _supabase.from('field_form_sign_links').insert({
      'workspace_id': workspaceId,
      'submission_id': submissionId,
      'token': token,
      'recipient_email': recipientEmail,
      'created_by': createdBy,
      'expires_at': expiresAt.toIso8601String(),
    });

    final siteUrl = SupabaseConfig.siteUrl;
    return '$siteUrl/sign-form/$token';
  }

  // =========================================================
  // Task integration
  // =========================================================

  Stream<List<TaskRequiredForm>> getTaskRequiredForms(String taskId) {
    return _supabase
        .from('task_required_forms')
        .stream(primaryKey: ['task_id', 'template_id'])
        .eq('task_id', taskId)
        .map((rows) => rows.map(TaskRequiredForm.fromRow).toList());
  }

  Future<void> addRequiredFormToTask({
    required String taskId,
    required String templateId,
    bool blocksCompletion = false,
  }) async {
    await _supabase.from('task_required_forms').upsert({
      'task_id': taskId,
      'template_id': templateId,
      'blocks_completion': blocksCompletion,
    });
  }

  Future<void> removeRequiredFormFromTask({
    required String taskId,
    required String templateId,
  }) async {
    await _supabase
        .from('task_required_forms')
        .delete()
        .eq('task_id', taskId)
        .eq('template_id', templateId);
  }

  Future<void> linkSubmissionToTaskForm({
    required String taskId,
    required String templateId,
    required String submissionId,
  }) async {
    await _supabase
        .from('task_required_forms')
        .update({'submission_id': submissionId})
        .eq('task_id', taskId)
        .eq('template_id', templateId);
  }

  // =========================================================
  // Default Templates
  // =========================================================



  /// Returns true if all blocking required forms for a task are completed.
  Future<bool> canCompleteTask(String taskId) async {
    final rows = await _supabase
        .from('task_required_forms')
        .select()
        .eq('task_id', taskId)
        .eq('blocks_completion', true);

    if (rows.isEmpty) return true;
    return rows.every((r) => r['submission_id'] != null);
  }
}
