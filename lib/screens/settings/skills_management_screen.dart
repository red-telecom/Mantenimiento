import 'package:flutter/material.dart';
import '../../services/service_locator.dart';
import '../../utils/user_facing_error.dart';
import 'package:provider/provider.dart';
import '../../models/skill.dart';

import '../../providers/auth_provider.dart';
import '../../theme/theme.dart';
import '../../widgets/skill_chip.dart';

import 'package:taskfleet_ops/widgets/forms/stacked_field.dart';
import 'package:taskfleet_ops/widgets/common/form_popup_footer.dart';
import 'package:taskfleet_ops/widgets/common/form_popup_scaffold.dart';

class SkillsManagementScreen extends StatefulWidget {
  final bool embedded;

  const SkillsManagementScreen({super.key, this.embedded = false});

  @override
  State<SkillsManagementScreen> createState() => _SkillsManagementScreenState();
}

class _SkillsManagementScreenState extends State<SkillsManagementScreen> {
  final dynamic _skillService = ServiceLocator.skillService;

  Future<void> _showCreateSkillDialog() async {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    Color selectedColor = Colors.blue;

    final result = await showFormPopup<Map<String, dynamic>>(
      context,
      icon: Icons.construction,
      title: 'Crear nueva competencia',
      width: 480,
      builder: (popupContext, scrollController) => StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StackedField(
                      label: 'Nombre de la competencia',
                      child: TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          hintText: 'p. ej., Electricidad, Fusión de fibra',
                        ),
                        autofocus: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    StackedField(
                      label: 'Descripción (opcional)',
                      child: TextField(
                        controller: descriptionController,
                        decoration: const InputDecoration(
                          hintText: 'Describe esta competencia',
                        ),
                        maxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Color:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          [
                            Colors.amber,
                            Colors.blue,
                            Colors.cyan,
                            Colors.brown,
                            Colors.grey,
                            Colors.purple,
                            Colors.orange,
                            Colors.blueGrey,
                            Colors.red,
                            Colors.green,
                            Colors.teal,
                            Colors.indigo,
                          ].map((color) {
                            return InkWell(
                              onTap: () {
                                setDialogState(() {
                                  selectedColor = color;
                                });
                              },
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selectedColor == color
                                        ? Colors.black
                                        : Colors.transparent,
                                    width: 3,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            FormPopupFooter(
              onSubmit: () {
                if (nameController.text.trim().isNotEmpty) {
                  Navigator.pop(context, {
                    'name': nameController.text.trim(),
                    'description': descriptionController.text.trim(),
                    'color': selectedColor,
                  });
                }
              },
              submitLabel: 'Crear',
            ),
          ],
        ),
      ),
    );

    if (result != null && mounted) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final workspaceId = authProvider.appUser?.currentWorkspaceId;

      if (workspaceId != null) {
        try {
          await _skillService.createSkill(
            workspaceId: workspaceId,
            name: result['name'],
            color: result['color'],
            description: result['description'].isEmpty
                ? null
                : result['description'],
          );

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Competencia creada')),
            );
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  UserFacingError.uiMessage(e, action: 'crear la competencia'),
                ),
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _showEditSkillDialog(Skill skill) async {
    final nameController = TextEditingController(text: skill.name);
    final descriptionController = TextEditingController(
      text: skill.description ?? '',
    );
    Color selectedColor = skill.color;

    final result = await showFormPopup<Map<String, dynamic>>(
      context,
      icon: Icons.edit,
      title: 'Editar competencia',
      width: 480,
      builder: (popupContext, scrollController) => StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StackedField(
                      label: 'Nombre de la competencia',
                      child: TextField(
                        controller: nameController,
                        decoration: const InputDecoration(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    StackedField(
                      label: 'Descripción (opcional)',
                      child: TextField(
                        controller: descriptionController,
                        decoration: const InputDecoration(),
                        maxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Color:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          [
                            Colors.amber,
                            Colors.blue,
                            Colors.cyan,
                            Colors.brown,
                            Colors.grey,
                            Colors.purple,
                            Colors.orange,
                            Colors.blueGrey,
                            Colors.red,
                            Colors.green,
                            Colors.teal,
                            Colors.indigo,
                          ].map((color) {
                            return InkWell(
                              onTap: () {
                                setDialogState(() {
                                  selectedColor = color;
                                });
                              },
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selectedColor == color
                                        ? Colors.black
                                        : Colors.transparent,
                                    width: 3,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            FormPopupFooter(
              onSubmit: () {
                if (nameController.text.trim().isNotEmpty) {
                  Navigator.pop(context, {
                    'name': nameController.text.trim(),
                    'description': descriptionController.text.trim(),
                    'color': selectedColor,
                  });
                }
              },
              submitLabel: 'Guardar',
            ),
          ],
        ),
      ),
    );

    if (result != null && mounted) {
      try {
        await _skillService.updateSkill(
          skillId: skill.id,
          name: result['name'],
          color: result['color'],
          description: result['description'].isEmpty
              ? null
              : result['description'],
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Competencia actualizada')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                UserFacingError.uiMessage(e, action: 'actualizar la competencia'),
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _deleteSkill(Skill skill) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final workspaceId = authProvider.appUser?.currentWorkspaceId;

    if (workspaceId == null) return;

    // Get usage count first
    final usage = await _skillService.getSkillUsage(skill.id, workspaceId);
    final totalUsage = (usage['members'] ?? 0) + (usage['tasks'] ?? 0);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar competencia'),
        content: Text(
          totalUsage > 0
              ? 'Esta competencia está asignada a ${usage['members']} miembros del equipo y ${usage['tasks']} tareas. ¿Seguro que quieres eliminarla? Se quitará de todos los miembros y tareas.'
              : '¿Seguro que quieres eliminar esta competencia?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _skillService.deleteSkill(skill.id, workspaceId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Competencia eliminada')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                UserFacingError.uiMessage(e, action: 'eliminar la competencia'),
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _seedDefaultSkills() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final workspaceId = authProvider.appUser?.currentWorkspaceId;

    if (workspaceId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Añadir competencias predeterminadas'),
        content: const Text(
          'Se añadirán competencias habituales de red: empalme de fibra, reflectometría, acometidas, tendido de cable, trabajos en altura, obra civil, equipos activos y electricidad.\n\nLas competencias existentes con el mismo nombre no se verán afectadas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Añadir competencias'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _skillService.seedDefaultSkills(workspaceId);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Competencias predeterminadas añadidas')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                UserFacingError.uiMessage(e, action: 'añadir las competencias predeterminadas'),
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final workspaceId = authProvider.appUser?.currentWorkspaceId;

    if (workspaceId == null) {
      if (widget.embedded) {
        return const Center(child: Text('No se ha encontrado ningún espacio de trabajo'));
      }
      return const Scaffold(body: Center(child: Text('No se ha encontrado ningún espacio de trabajo')));
    }

    final body = _buildSkillsList(workspaceId);

    if (widget.embedded) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gestionar las competencias del espacio de trabajo',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: ChromeColors.of(context).scaffoldText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Crea competencias para los miembros del equipo y los requisitos de las tareas.',
                        style: TextStyle(color: ChromeColors.of(context).scaffoldTextSecondary),
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _seedDefaultSkills,
                      icon: const Icon(Icons.auto_fix_high),
                      label: const Text('Añadir competencias predeterminadas'),
                    ),
                    FilledButton.icon(
                      onPressed: _showCreateSkillDialog,
                      icon: const Icon(Icons.add),
                      label: const Text('Nueva competencia'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: body),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestionar competencias'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'seed') {
                _seedDefaultSkills();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'seed',
                child: Row(
                  children: [
                    Icon(Icons.auto_fix_high),
                    SizedBox(width: 8),
                    Text('Añadir competencias predeterminadas'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateSkillDialog,
        icon: const Icon(Icons.add),
        label: const Text('Nueva competencia'),
      ),
    );
  }

  Widget _buildSkillsList(String workspaceId) {
    return StreamBuilder<List<Skill>>(
      stream: _skillService.getSkills(workspaceId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 48, color: AppColors.error),
                const SizedBox(height: 16),
                Text(
                  UserFacingError.uiMessage(
                    snapshot.error,
                    action: 'cargar los datos',
                  ),
                ),
              ],
            ),
          );
        }

        final skills = snapshot.data ?? [];

        if (skills.isEmpty) {
          final chrome = ChromeColors.of(context);
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.build_circle_outlined,
                  size: 64,
                  color: chrome.scaffoldTextSecondary,
                ),
                const SizedBox(height: 16),
                Text(
                  'Todavía no hay competencias',
                  style: TextStyle(
                    fontSize: 18,
                    color: chrome.scaffoldText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Crea competencias para registrar la especialización de los miembros del equipo',
                  style: TextStyle(color: chrome.scaffoldTextSecondary),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _seedDefaultSkills,
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Text('Añadir competencias predeterminadas'),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(AppSpacing.base),
          itemCount: skills.length,
          itemBuilder: (context, index) {
            final skill = skills[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: SkillChip(skill: skill),
                title: Text(skill.name),
                subtitle: skill.description != null
                    ? Text(skill.description!)
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FutureBuilder<Map<String, int>>(
                      future: _skillService.getSkillUsage(
                        skill.id,
                        workspaceId,
                      ),
                      builder: (context, snapshot) {
                        if (snapshot.hasData) {
                          final total =
                              (snapshot.data!['members'] ?? 0) +
                              (snapshot.data!['tasks'] ?? 0);
                          return Chip(
                            label: Text('$total usos'),
                            backgroundColor: AppColors.cardBorder,
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _showEditSkillDialog(skill),
                      tooltip: 'Editar competencia',
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete),
                      color: AppColors.error,
                      onPressed: () => _deleteSkill(skill),
                      tooltip: 'Eliminar competencia',
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
