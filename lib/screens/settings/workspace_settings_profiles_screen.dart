import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/workspace_settings_profile.dart';
import '../../providers/auth_provider.dart';
import '../../services/service_locator.dart';
import '../../theme/theme.dart';

import 'package:taskfleet_ops/widgets/forms/stacked_field.dart';

class WorkspaceSettingsProfilesScreen extends StatefulWidget {
  const WorkspaceSettingsProfilesScreen({super.key});

  @override
  State<WorkspaceSettingsProfilesScreen> createState() =>
      _WorkspaceSettingsProfilesScreenState();
}

class _WorkspaceSettingsProfilesScreenState
    extends State<WorkspaceSettingsProfilesScreen> {
  final dynamic _profileService =
      ServiceLocator.workspaceSettingsProfileService;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _workspaceId;
  List<WorkspaceSettingsProfile> _profiles = const [];

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final workspaceId =
        context.read<AuthProvider>().appUser?.currentWorkspaceId ?? '';

    if (workspaceId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _workspaceId = null;
        _profiles = const [];
        _isLoading = false;
      });
      return;
    }

    setState(() {
      _workspaceId = workspaceId;
      _isLoading = true;
    });

    try {
      final profiles = await _profileService.getProfiles(
        workspaceId: workspaceId,
      );
      if (!mounted) return;
      setState(() {
        _profiles = List<WorkspaceSettingsProfile>.from(profiles);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se han podido cargar los perfiles: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _saveCurrentAsProfile() async {
    if (_workspaceId == null) return;

    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Guardar perfil con los ajustes actuales'),
        content: StackedField(
          label: 'Nombre del perfil',
          child: TextField(
            controller: controller,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            autofocus: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _profileService.createFromCurrentWorkspace(
        workspaceId: _workspaceId!,
        name: controller.text,
      );
      await _loadProfiles();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se ha podido guardar el perfil: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _renameProfile(WorkspaceSettingsProfile profile) async {
    final controller = TextEditingController(text: profile.name);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cambiar nombre del perfil'),
        content: StackedField(
          label: 'Nombre del perfil',
          child: TextField(
            controller: controller,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            autofocus: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _profileService.renameProfile(
        profileId: profile.id,
        name: controller.text,
      );
      await _loadProfiles();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se ha podido cambiar el nombre del perfil: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _applyProfile(WorkspaceSettingsProfile profile) async {
    if (_workspaceId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Aplicar perfil de ajustes?'),
        content: Text(
          '¿Aplicar «${profile.name}» a este espacio de trabajo ahora? Los ajustes del espacio de trabajo se actualizan de inmediato.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _profileService.applyProfile(
        workspaceId: _workspaceId!,
        profileId: profile.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Perfil aplicado: ${profile.name}')),
      );
      await _loadProfiles();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se ha podido aplicar el perfil: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _deleteProfile(WorkspaceSettingsProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar perfil?'),
        content: Text('¿Eliminar «${profile.name}» definitivamente?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      await _profileService.deleteProfile(profileId: profile.id);
      await _loadProfiles();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se ha podido eliminar el perfil: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String _summarize(WorkspaceSettingsProfile profile) {
    return '${profile.currencyCode} • ${profile.timezone} • Días laborables: ${profile.showBusinessDaysOnly ? 'Sí' : 'No'}';
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final canManageProfiles =
        authProvider.canManageUsers || authProvider.canAccessSettings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfiles de ajustes'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      floatingActionButton: canManageProfiles
          ? FloatingActionButton.extended(
              onPressed: _isSaving ? null : _saveCurrentAsProfile,
              icon: const Icon(Icons.save_as_outlined),
              label: const Text('Guardar actual'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : !canManageProfiles
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'Solo los administradores del espacio de trabajo pueden gestionar los perfiles de ajustes.',
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadProfiles,
              child: _profiles.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'Todavía no hay perfiles guardados. Guarda los ajustes actuales del espacio de trabajo para crear uno.',
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.base),
                      itemCount: _profiles.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final profile = _profiles[index];
                        return Card(
                          child: ListTile(
                            title: Text(profile.name),
                            subtitle: Text(_summarize(profile)),
                            trailing: Wrap(
                              spacing: 4,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.play_circle_outline),
                                  tooltip: 'Aplicar',
                                  onPressed: _isSaving
                                      ? null
                                      : () => _applyProfile(profile),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined),
                                  tooltip: 'Cambiar nombre',
                                  onPressed: _isSaving
                                      ? null
                                      : () => _renameProfile(profile),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Eliminar',
                                  onPressed: _isSaving
                                      ? null
                                      : () => _deleteProfile(profile),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
