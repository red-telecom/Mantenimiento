import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../models/project.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/supabase/incidencia_service.dart' show fechaDe;
import '../../../services/supabase/material_service.dart';
import '../../../services/supabase/zona_service.dart';
import '../../../utils/etiquetas.dart';
import '../../settings/configuracion_comun.dart';

/// Material entregado para las órdenes del proyecto. Se registra en Inventario, Material entregado.
class ProjectMaterialsTab extends StatefulWidget {
  const ProjectMaterialsTab({super.key, required this.project});

  final Project project;

  @override
  State<ProjectMaterialsTab> createState() => _ProjectMaterialsTabState();
}

class _ProjectMaterialsTabState extends State<ProjectMaterialsTab> {
  List<Fila>? _movimientos;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final u = context.read<AuthProvider>().appUser;
    try {
      final m = await MaterialService(
              u?.activeWorkspaceId ?? u?.workspaceId ?? widget.project.workspaceId)
          .movimientosDeProyecto(widget.project.id);
      if (mounted) {
        setState(() {
          _error = null;
          _movimientos = m;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => cuerpoCargado(
        hayEmpresa: true,
        error: _error,
        cargado: _movimientos != null,
        accion: 'cargar el material del proyecto',
        reintentar: _cargar,
        cuerpo: () => _movimientos!.isEmpty
            ? const Center(
                child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                    'Ninguna orden de este proyecto tiene material entregado.',
                    textAlign: TextAlign.center),
              ))
            : ListView(children: [
                for (final m in _movimientos!)
                  ListTile(
                    leading: Icon(switch (m['movement_type']) {
                        'entrega' => Icons.outbox_outlined,
                        'consumo' => Icons.construction_outlined,
                        _ => Icons.undo
                        }),
                    title: Text(
                        '${nombreMovimiento(m)}: ${cantidadTexto(m['quantity'] as num)} ${etiqueta(m['inventory_items']['unit_of_measure'] as String)} · ${m['inventory_items']['name']}'),
                    subtitle: Text([
                      fechaHora(fechaDe(m['occurred_at'])!),
                      m['work_orders']['number'] as String,
                      if (m['referencia'] != null) 'Ref. ${m['referencia']}',
                    ].join(' · ')),
                    onTap: () => context.go('/work-orders/${m['work_order_id']}'),
                  ),
              ]),
      );
}
