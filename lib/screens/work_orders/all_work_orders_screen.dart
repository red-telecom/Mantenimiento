/// Workspace-wide list of all work orders across projects.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/service_locator.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../theme/theme.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/common/list_skeleton.dart';
import '../settings/configuracion_comun.dart';
import 'orden_formulario.dart';

class AllWorkOrdersScreen extends StatefulWidget {
  const AllWorkOrdersScreen({super.key});

  @override
  State<AllWorkOrdersScreen> createState() => _AllWorkOrdersScreenState();
}

class _AllWorkOrdersScreenState extends State<AllWorkOrdersScreen> {
  final _dateFmt = DateFormat.MMMd();
  WorkOrderStatus? _statusFilter;
  IncidenciaService? _servicio;
  bool _gestiona = false;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa == null) return;
    _servicio = IncidenciaService(empresa);
    _servicio!.gestiona().then((v) {
      if (mounted) setState(() => _gestiona = v);
    }, onError: (_) {}); // sin respuesta no se ofrece crear
  }

  Future<void> _nueva() => aplicarCambio(context, () async {
        final catalogos = await _servicio!.catalogos();
        if (!mounted) return;
        await editarOrden(context,
            empresa: _servicio!.empresa,
            catalogos: catalogos,
            luego: () async {});
      }, 'abrir el formulario', luego: () async {});

  @override
  Widget build(BuildContext context) {
    final workspaceId =
        context.watch<AuthProvider>().appUser?.currentWorkspaceId;
    if (workspaceId == null) {
      return const Scaffold(
          body: Center(child: Text('No hay ningún espacio de trabajo seleccionado.')));
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Órdenes de trabajo'),
        actions: [
          if (_gestiona)
            IconButton(
              icon: const Icon(Icons.rule_outlined),
              tooltip: 'Revisión de oficina',
              onPressed: () => context.go('/work-orders/review'),
            ),
          IconButton(
            icon: const Icon(Icons.groups_outlined),
            tooltip: 'Cuadrillas',
            onPressed: () => context.go('/work-orders/crews'),
          ),
          PopupMenuButton<WorkOrderStatus?>(
            icon: const Icon(Icons.filter_alt_outlined),
            tooltip: 'Filtrar estado',
            onSelected: (s) => setState(() => _statusFilter = s),
            itemBuilder: (_) => [
              const PopupMenuItem(value: null, child: Text('Todas')),
              for (final s in WorkOrderStatus.values)
                PopupMenuItem(value: s, child: Text(s.label)),
            ],
          ),
        ],
      ),
      floatingActionButton: _gestiona
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('Orden'),
              onPressed: _nueva,
            )
          : null,
      body: StreamBuilder<List<WorkOrder>>(
        stream: ServiceLocator.workOrderService.watchByWorkspace(workspaceId),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(UserFacingError.uiMessage(snap.error,
                  action: 'cargar las órdenes de trabajo')),
              const SizedBox(height: 12),
              // Al redibujar se vuelve a pedir la lista.
              FilledButton(
                  onPressed: () => setState(() {}),
                  child: const Text('Reintentar')),
            ]));
          }
          if (!snap.hasData) {
            return const ListSkeleton();
          }
          final filtered = _statusFilter == null
              ? snap.data!
              : snap.data!.where((w) => w.status == _statusFilter).toList();
          final lista = filtered.isEmpty
              ? Center(
                  child: Text(
                      _statusFilter == null
                          ? 'Aún no hay órdenes de trabajo.'
                          : 'No hay órdenes en este estado.',
                      style: const TextStyle(color: AppColors.textTertiary)))
              : ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.base),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _row(filtered[i]),
          );
          if (_statusFilter == null) return lista;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: InputChip(
                  label: Text('Estado: ${_statusFilter!.label}'),
                  deleteButtonTooltipMessage: 'Quitar el filtro',
                  onDeleted: () => setState(() => _statusFilter = null)),
            ),
            Expanded(child: lista),
          ]);
        },
      ),
    );
  }

  Widget _row(WorkOrder w) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: () => context.go('/work-orders/${w.id}'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 40,
                decoration: BoxDecoration(
                  color: w.status.color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(w.number,
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: w.status.color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(w.status.label,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: w.status.color)),
                        ),
                        if (w.kind == 'rental') ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.info.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text('Alquiler',
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.info)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(w.title,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (w.scheduledStart != null)
                    Text(_dateFmt.format(w.scheduledStart!),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textTertiary)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
