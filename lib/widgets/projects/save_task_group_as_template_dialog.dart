import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/task.dart';
import '../../providers/auth_provider.dart';
import '../../services/service_locator.dart';
import '../../theme/theme.dart';
import '../../utils/user_facing_error.dart';
import '../forms/stacked_field.dart';

/// Shows a dialog to save a task group (a phase and its subtree) as a reusable
/// template that can be imported into any project.
///
/// Returns true if a template was saved.
Future<bool> showSaveTaskGroupAsTemplateDialog(
  BuildContext context, {
  required Task rootTask,
  required String projectId,
  required String workspaceId,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => _SaveTaskGroupAsTemplateDialog(
      rootTask: rootTask,
      projectId: projectId,
      workspaceId: workspaceId,
    ),
  );
  return result ?? false;
}

class _SaveTaskGroupAsTemplateDialog extends StatefulWidget {
  final Task rootTask;
  final String projectId;
  final String workspaceId;

  const _SaveTaskGroupAsTemplateDialog({
    required this.rootTask,
    required this.projectId,
    required this.workspaceId,
  });

  @override
  State<_SaveTaskGroupAsTemplateDialog> createState() =>
      _SaveTaskGroupAsTemplateDialogState();
}

class _SaveTaskGroupAsTemplateDialogState
    extends State<_SaveTaskGroupAsTemplateDialog> {
  late final TextEditingController _nameController;
  final _descriptionController = TextEditingController();
  bool _includeAssignees = true;
  bool _includeChecklists = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.rootTask.title);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Introduce un nombre para la plantilla'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final userId = context.read<AuthProvider>().appUser?.id;
      if (userId == null) throw Exception('Usuario no autenticado');

      final template =
          await ServiceLocator.taskGroupTemplateService.createTemplateFromGroup(
        rootTaskId: widget.rootTask.id,
        projectId: widget.projectId,
        workspaceId: widget.workspaceId,
        name: name,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        createdBy: userId,
        includeAssignees: _includeAssignees,
        includeChecklists: _includeChecklists,
      );

      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop(true);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Se ha guardado «$name» (${template.taskCount} ${template.taskCount == 1 ? 'tarea' : 'tareas'})',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text(UserFacingError.uiMessage(e, action: 'guardar la plantilla')),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.bookmark_add,
              color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          const Expanded(child: Text('Guardar grupo como plantilla')),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Guarda «${widget.rootTask.title}» y todo lo que contiene como plantilla reutilizable. Podrás importarla después en cualquier proyecto.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 20),
              StackedField(
                label: 'Nombre de la plantilla',
                child: TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: 'p. ej., Despliegue de acometida',
                  ),
                  autofocus: true,
                  onSubmitted: (_) => _save(),
                ),
              ),
              const SizedBox(height: 16),
              StackedField(
                label: 'Descripción (opcional)',
                child: TextField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    hintText: 'Para qué sirve este conjunto de tareas',
                  ),
                  maxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _includeAssignees,
                onChanged: (v) =>
                    setState(() => _includeAssignees = v ?? true),
                title: const Text('Conservar responsables'),
                subtitle: Text(
                  'Mantener los usuarios asignados',
                  style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: _includeChecklists,
                onChanged: (v) =>
                    setState(() => _includeChecklists = v ?? true),
                title: const Text('Conservar listas de comprobación'),
                subtitle: Text(
                  'Mantener los elementos de la lista de comprobación (se desmarcan)',
                  style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          onPressed: _isSaving ? null : _save,
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save, size: 18),
          label: Text(_isSaving ? 'Guardando...' : 'Guardar plantilla'),
        ),
      ],
    );
  }
}
