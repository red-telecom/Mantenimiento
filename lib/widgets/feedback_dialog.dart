import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/service_locator.dart';
import '../utils/user_facing_error.dart';
import 'forms/stacked_field.dart';
import '../theme/theme.dart';

/// Shows the feedback dialog and returns true if feedback was submitted.
Future<bool> showFeedbackDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const _FeedbackDialog(),
  );
  return result ?? false;
}

class _FeedbackDialog extends StatefulWidget {
  const _FeedbackDialog();

  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  static const _categories = <String, String>{
    'bug': 'Informe de error',
    'feature_request': 'Petición de función',
    'improvement': 'Mejora',
    'general': 'Comentarios generales',
  };

  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();
  String _category = 'general';
  bool _submitting = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final userId = authProvider.currentUserId;
    final workspaceId = authProvider.appUser?.currentWorkspaceId;
    if (userId == null || workspaceId == null) return;

    setState(() => _submitting = true);

    try {
      await ServiceLocator.feedbackService.submitFeedback(
        workspaceId: workspaceId,
        userId: userId,
        category: _category,
        message: _messageController.text.trim(),
      );

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gracias por tus comentarios')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              UserFacingError.uiMessage(e, action: 'enviar los comentarios'),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enviar comentarios'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StackedField(
                label: 'Categoría',
                child: DropdownButtonFormField<String>(
                  borderRadius: AppRadius.cardRadius,
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 10,
                    ),
                  ),
                  items: _categories.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
              ),
              const SizedBox(height: 16),
              StackedField(
                label: 'Mensaje',
                child: TextFormField(
                  controller: _messageController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Cuéntanos qué opinas...',
                  ),
                  maxLines: 5,
                  minLines: 3,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Escribe tus comentarios';
                    }
                    if (v.trim().length < 10) {
                      return 'Escribe al menos 10 caracteres';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Enviar'),
        ),
      ],
    );
  }
}
