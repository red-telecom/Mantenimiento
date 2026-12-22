import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../models/asset.dart';
import '../../../models/inventory/equipment_rental.dart';
import '../../../models/project.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/workspace_provider.dart';
import '../../../services/service_locator.dart';
import '../../../theme/theme.dart';
import '../widgets/project_sub_tab.dart';
import '../../../utils/project_terminology.dart';
import '../../../utils/user_facing_error.dart';
import '../../inventory/forms/equipment_rental_form.dart';
import 'project_materials_tab.dart';
import '../../../utils/currency_utils.dart';

/// Combined Inventory tab for the project detail screen.
/// Houses two sub-tabs that mirror the sidebar Inventory module:
///   • Materials — stock issued from the warehouse to this job
///   • Assets    — owned equipment assigned to the job + equipment on site (rentals)
class ProjectInventoryTab extends StatefulWidget {
  final Project project;
  const ProjectInventoryTab({super.key, required this.project});

  @override
  State<ProjectInventoryTab> createState() => _ProjectInventoryTabState();
}

class _ProjectInventoryTabState extends State<ProjectInventoryTab>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              projectSubTab(icon: Icons.warehouse_outlined, label: 'Materiales'),
              projectSubTab(icon: Icons.handyman_outlined, label: 'Equipos'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              ProjectMaterialsTab(project: widget.project),
              _AssetsSubTab(project: widget.project),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Assets sub-tab — owned assets assigned to the job + equipment on site
// =============================================================================

class _AssetsSubTab extends StatefulWidget {
  final Project project;
  const _AssetsSubTab({required this.project});

  @override
  State<_AssetsSubTab> createState() => _AssetsSubTabState();
}

class _AssetsSubTabState extends State<_AssetsSubTab> {
  String get _wsId =>
      context.read<AuthProvider>().appUser?.activeWorkspaceId ??
      context.read<AuthProvider>().appUser?.workspaceId ??
      '';

  String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _openRentalDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: EquipmentRentalForm(
            workspaceId: _wsId,
            projectId: widget.project.id,
          ),
        ),
      ),
    );
  }

  Future<void> _closeRental(EquipmentRental r) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('¿Devolver el equipo?'),
        content: Text(
          'Cierra este alquiler a fecha de hoy. ${r.isBillable ? 'Se añadirá a las finanzas una partida de coste por ${r.daysBilled()} día(s).' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Devolver'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ServiceLocator.equipmentRentalServiceFor(_wsId).closeRental(r);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se ha podido cerrar: $e')),
        );
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'available':
        return AppColors.success;
      case 'assigned':
        return AppColors.info;
      case 'maintenance':
        return AppColors.secondary;
      case 'retired':
        return AppColors.textTertiary;
      default:
        return AppColors.textTertiary;
    }
  }

  Future<void> _showAssignDialog(
    BuildContext context, {
    required String workspaceId,
    required List<Asset> assignedAssets,
  }) async {
    final assetService = ServiceLocator.assetServiceFor(workspaceId);
    final assignedIds = assignedAssets.map((a) => a.id).toSet();

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final selectedIds = <String>{};
        String searchQuery = '';
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Asignar equipo'),
              content: SizedBox(
                width: 560,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Buscar equipos disponibles',
                      ),
                      onChanged: (v) => setDialogState(
                          () => searchQuery = v.trim().toLowerCase()),
                    ),
                    const SizedBox(height: 16),
                    Flexible(
                      child: StreamBuilder<List<Asset>>(
                        stream: assetService.getAssets(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                                child: CircularProgressIndicator());
                          }
                          if (snapshot.hasError) {
                            return Center(
                                child: Text(UserFacingError.uiMessage(
                                    snapshot.error,
                                    action: 'cargar los equipos')));
                          }
                          final available = (snapshot.data ?? []).where((a) {
                            if (assignedIds.contains(a.id)) return false;
                            if (a.status != 'available') return false;
                            if (a.assignedToProjectId != null ||
                                a.assignedToUserId != null) return false;
                            if (searchQuery.isEmpty) return true;
                            return a.name.toLowerCase().contains(searchQuery) ||
                                (a.description
                                        ?.toLowerCase()
                                        .contains(searchQuery) ??
                                    false) ||
                                (a.serialNumber
                                        ?.toLowerCase()
                                        .contains(searchQuery) ??
                                    false);
                          }).toList();
                          if (available.isEmpty) {
                            return const Center(
                                child: Text(
                                    'Ningún equipo disponible coincide con la búsqueda.'));
                          }
                          return ListView.separated(
                            shrinkWrap: true,
                            itemCount: available.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final a = available[i];
                              return CheckboxListTile(
                                value: selectedIds.contains(a.id),
                                onChanged: (v) => setDialogState(() {
                                  if (v == true) {
                                    selectedIds.add(a.id);
                                  } else {
                                    selectedIds.remove(a.id);
                                  }
                                }),
                                contentPadding: EdgeInsets.zero,
                                title: Text(a.name),
                                subtitle: Text(
                                    a.serialNumber?.isNotEmpty == true
                                        ? a.serialNumber!
                                        : 'Sin número de serie'),
                                secondary:
                                    const Icon(Icons.inventory_2_outlined),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: selectedIds.isEmpty
                      ? null
                      : () async {
                          try {
                            for (final id in selectedIds) {
                              await assetService.assignAssetToProject(
                                  id, widget.project.id);
                            }
                            if (!ctx.mounted) return;
                            Navigator.of(dialogCtx).pop();
                            final projTerm = ctx
                                .read<WorkspaceProvider>()
                                .projectTerminology;
                            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                              content: Text(selectedIds.length == 1
                                  ? 'Equipo asignado al ${singularProjectTerminology(projTerm).toLowerCase()}'
                                  : '${selectedIds.length} equipos asignados al ${singularProjectTerminology(projTerm).toLowerCase()}'),
                            ));
                          } catch (e) {
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                              content: Text(UserFacingError.uiMessage(e,
                                  action: 'asignar el equipo')),
                              backgroundColor: AppColors.error,
                            ));
                          }
                        },
                  child: Text(selectedIds.isEmpty
                      ? 'Asignar'
                      : 'Asignar (${selectedIds.length})'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspaceId =
        context.read<AuthProvider>().appUser?.currentWorkspaceId ?? '';
    final projTerm = context.watch<WorkspaceProvider>().projectTerminology;

    return StreamBuilder<List<Asset>>(
      stream: ServiceLocator.projectService
          .getProjectAssets(widget.project.id, widget.project.workspaceId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
              child: Text(UserFacingError.uiMessage(snapshot.error,
                  action: 'cargar los equipos')));
        }
        final assets = snapshot.data ?? [];

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Assigned assets header ──────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Equipos asignados',
                            style: Theme.of(context).textTheme.titleMedium),
                        Text(
                          'Equipos propios vinculados a este trabajo.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: workspaceId.isEmpty
                        ? null
                        : () => _showAssignDialog(context,
                            workspaceId: workspaceId, assignedAssets: assets),
                    icon: const Icon(Icons.add),
                    label: const Text('Asignar equipo'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (assets.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Row(
                      children: [
                        Icon(Icons.inventory_2_outlined,
                            color: Theme.of(context).colorScheme.outline),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Aún no hay equipos asignados a este ${singularProjectTerminology(projTerm).toLowerCase()}.',
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: () => context.push('/inventory'),
                          child: const Text('Ir a Inventario'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: assets.length,
                  itemBuilder: (context, i) {
                    final asset = assets[i];
                    final statusColor = _statusColor(asset.status);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: statusColor.withValues(alpha: 0.2),
                          child: Icon(Icons.inventory_2, color: statusColor),
                        ),
                        title: Text(asset.name),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (asset.description != null)
                              Text(asset.description!),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Chip(
                                  label: Text(asset.status[0].toUpperCase() +
                                      asset.status.substring(1)),
                                  backgroundColor:
                                      statusColor.withValues(alpha: 0.2),
                                  labelStyle: TextStyle(
                                      color: statusColor, fontSize: 12),
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                ),
                                if (asset.purchasePrice != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '${importe(asset.purchasePrice!)}',
                                    style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                        trailing: PopupMenuButton(
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              child: const Row(children: [
                                Icon(Icons.visibility, size: 20),
                                SizedBox(width: 8),
                                Text('Ver detalles'),
                              ]),
                              onTap: () => Future.delayed(Duration.zero,
                                  () => context.push('/equipment/${asset.id}')),
                            ),
                            PopupMenuItem(
                              child: const Row(children: [
                                Icon(Icons.close,
                                    size: 20, color: AppColors.errorDark),
                                SizedBox(width: 8),
                                Text('Desasignar',
                                    style:
                                        TextStyle(color: AppColors.errorDark)),
                              ]),
                              onTap: () async {
                                final wsId = context
                                        .read<AuthProvider>()
                                        .appUser
                                        ?.currentWorkspaceId ??
                                    '';
                                await ServiceLocator.assetServiceFor(wsId)
                                    .unassignAsset(asset.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(
                                            '${asset.name} desasignado del ${singularProjectTerminology(context.read<WorkspaceProvider>().projectTerminology).toLowerCase()}')),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),

              // ── Equipment on site (rentals) ─────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Equipos en el emplazamiento',
                            style: Theme.of(context).textTheme.titleMedium),
                        Text(
                          'Al cerrar un alquiler facturable, se anota en Finanzas su tarifa × días.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _openRentalDialog,
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir alquiler'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              StreamBuilder<List<EquipmentRental>>(
                stream: ServiceLocator.equipmentRentalServiceFor(_wsId)
                    .watchRentalsForProject(widget.project.id),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpacing.xl),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final rentals = [...snap.data!]..sort((a, b) {
                      if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
                      return b.startDate.compareTo(a.startDate);
                    });
                  if (rentals.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Row(
                          children: [
                            Icon(Icons.precision_manufacturing_outlined,
                                color: Theme.of(context).colorScheme.outline),
                            const SizedBox(width: 12),
                            const Expanded(
                                child:
                                    Text('No hay equipos alquilados en este trabajo.')),
                          ],
                        ),
                      ),
                    );
                  }
                  return Card(
                    child: Column(
                      children: rentals.map((r) {
                        final days = r.daysBilled();
                        final billed = r.billedAmount();
                        return ListTile(
                          leading: Icon(
                            r.isOpen
                                ? Icons.precision_manufacturing
                                : Icons.check_circle_outline,
                            color:
                                r.isOpen ? AppColors.info : AppColors.success,
                          ),
                          title: Text(
                            '${_d(r.startDate)} → ${r.endDate == null ? 'Open' : _d(r.endDate!)}',
                          ),
                          subtitle: Text(
                            '$days ${days == 1 ? 'día' : 'días'} · ${importe(r.dailyRate)}/día · ${r.isBillable ? 'Facturable' : 'Interno'}',
                          ),
                          trailing: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Text(
                                '${importe(billed)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              if (r.isOpen)
                                TextButton.icon(
                                  onPressed: () => _closeRental(r),
                                  icon: const Icon(Icons.exit_to_app, size: 18),
                                  label: const Text('Devolver'),
                                ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 24),

              // ── Asset costs summary ─────────────────────────────────────
              FutureBuilder<
                  ({double purchase, double maintenance, double total})>(
                future: ServiceLocator.projectService
                    .getAssetCosts(widget.project.id),
                builder: (context, snap) {
                  if (!snap.hasData || assets.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  final c = snap.data!;
                  return Card(
                    color: AppColors.infoLight,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.base),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Resumen de costes de equipos',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          const Divider(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Costes de compra:'),
                              Text('${importe(c.purchase)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Costes de mantenimiento:'),
                              Text('${importe(c.maintenance)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const Divider(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Coste total de equipos:',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16)),
                              Text('${importe(c.total)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: AppColors.infoDark)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
