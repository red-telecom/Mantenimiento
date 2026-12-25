import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/material_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/etiquetas.dart';
import '../../widgets/forms/stacked_field.dart';
import '../inventory/tabs/almacenes_tab.dart' show campoCantidad;
import '../settings/configuracion_comun.dart';

/// Lo que hay que pedir de los movimientos de una orden para pintar [MaterialOrden].
const camposMaterialOrden =
    'inventory_stock_movements(id, movement_type, quantity, origen, anula_id, notes, occurred_at, inventory_item_id, '
    'inventory_items(name, unit_of_measure))';

/// Material de una orden: lo entregado, devuelto y consumido, con anotación y anulación de consumos (MR-031).
class MaterialOrden extends StatelessWidget {
  const MaterialOrden({
    super.key,
    required this.orden,
    required this.catalogos,
    required this.luego,
  });

  /// La orden, con [camposMaterialOrden].
  final Fila orden;
  final Catalogos catalogos;
  final Future<void> Function() luego;

  Future<void> _consumir(BuildContext context, bool almacen) async {
    final servicio = MaterialService(orden['workspace_id'] as String);
    final List<Fila> articulos, saldos;
    try {
      (articulos, saldos) =
          await (servicio.articulos(), servicio.saldos()).wait;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(mensajeDeRechazo(e, 'cargar el material'))));
      }
      return;
    }
    if (!context.mounted) return;
    Fila? articulo(Object? id) =>
        articulos.where((a) => a['id'] == id).firstOrNull;
    // La base de datos decide; esto solo evita ofrecer lo que rechazaría seguro.
    final suyos = saldos
        .where((s) =>
            (orden['vendor_id'] == null ||
                s['vendor_id'] == orden['vendor_id']) &&
            (almacen ||
                s['cuadrilla_id'] != null ||
                s['vendor_id'] == orden['vendor_id']))
        .toList();
    final clave = const Uuid().v4();
    final cantidad = TextEditingController();
    final series = TextEditingController();
    final notas = TextEditingController();
    var origen = 'fibraport';
    int? linea;
    String? propio;
    return mostrarFormulario(
      context,
      icono: Icons.construction_outlined,
      titulo: 'Material gastado en el trabajo',
      boton: 'Anotar',
      campos: (_, refrescar) => [
        if (orden['vendor_id'] != null)
          desplegable(
              'De quién es',
              origen,
              const {
                'fibraport': 'Entregado por Fibraport',
                'contrata': 'Propio de la contrata',
              },
              (v) => refrescar(() => origen = v!)),
        if (origen == 'contrata')
          desplegable(
              'Material',
              propio,
              {
                null: 'Elige un material',
                for (final a in articulos)
                  if (a['is_active'] == true)
                    a['id'] as String: a['name'] as String,
              },
              (v) => refrescar(() => propio = v))
        else if (suyos.isEmpty)
          const Text('No consta material entregado para esta orden. '
              'Pide en el almacén que anoten la entrega.')
        else
          desplegable(
              'Material en su poder',
              linea?.toString(),
              {
                null: 'Elige un material',
                for (final (i, s) in suyos.indexed)
                  '$i': '${articulo(s['inventory_item_id'])?['name'] ?? 'Artículo no disponible'}: '
                      '${cantidadTexto(s['cantidad'] as num)} ${etiqueta(articulo(s['inventory_item_id'])?['unit_of_measure'] as String? ?? '')} '
                      '· ${textoAsignacion(s, catalogos)}',
              },
              (v) => refrescar(
                  () => linea = v == null ? null : int.parse(v))),
        campoCantidad(
            origen == 'fibraport' &&
                linea != null &&
                articulo(suyos[linea!]['inventory_item_id'])?['con_serie'] ==
                    true,
            cantidad,
            series),
        StackedField(
            label: 'Notas', child: TextField(controller: notas, maxLines: 2)),
      ],
      enviar: () async {
        final saldo =
            origen == 'fibraport' && linea != null ? suyos[linea!] : null;
        final id = origen == 'contrata'
            ? propio
            : saldo?['inventory_item_id'] as String?;
        if (id == null) return 'Elige un material.';
        final conSerie =
            origen == 'fibraport' && articulo(id)?['con_serie'] == true;
        final numeros = leerSeries(series.text);
        final n = leerCantidad(cantidad.text);
        if (conSerie && numeros.isEmpty) return 'Escribe los números de serie.';
        if (!conSerie && n == null) {
          return 'Escribe una cantidad mayor que cero, sin puntos de millar.';
        }
        await servicio.consumir(
          clave,
          orden['id'] as String,
          origen,
          articulo: id,
          cantidad: conSerie ? null : n,
          series: conSerie ? numeros : null,
          contrata: saldo?['vendor_id'] as String?,
          cuadrilla: saldo?['cuadrilla_id'] as String?,
          notas: oNulo(notas),
        );
        return null;
      },
      luego: luego,
    );
  }

  Future<void> _anular(BuildContext context, String movimiento) async {
    final clave = const Uuid().v4();
    final motivo = await pedirTexto(context, 'Anular el consumo', 'Motivo',
        boton: 'Anular');
    if (motivo == null || !context.mounted) return;
    await aplicarCambio(
        context,
        () => MaterialService(orden['workspace_id'] as String)
            .anularConsumo(clave, movimiento, motivo),
        'anular el consumo',
        luego: luego);
  }

  @override
  Widget build(BuildContext context) {
    final permisos = context.watch<AuthProvider>().effectivePermissions;
    final movimientos = hijas(orden, 'inventory_stock_movements')
      ..sort((a, b) =>
          fechaDe(a['occurred_at'])!.compareTo(fechaDe(b['occurred_at'])!));
    final puede = permisos.hasModuleAccess('work_orders', 'write') &&
        permisos.hasModuleAccess('inventory', 'read') &&
        !const {'draft', 'cancelled'}.contains(orden['status']);
    if (movimientos.isEmpty && !puede) return const SizedBox.shrink();
    final anulados = {for (final m in movimientos) m['anula_id']};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(height: AppSpacing.xxl),
      Semantics(
          header: true,
          child:
              Text('Material', style: Theme.of(context).textTheme.titleMedium)),
      const SizedBox(height: AppSpacing.sm),
      if (puede)
        OutlinedButton.icon(
            icon: const Icon(Icons.construction_outlined),
            label: const Text('Anotar consumo'),
            onPressed: () => _consumir(
                context, permisos.hasModuleAccess('inventory', 'write'))),
      for (final m in movimientos)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
              '${nombreMovimiento(m)}: ${cantidadTexto(m['quantity'] as num)} ${etiqueta(m['inventory_items']['unit_of_measure'] as String)} · ${m['inventory_items']['name']}'),
          subtitle: Text([
            fechaHora(fechaDe(m['occurred_at'])!),
            if (anulados.contains(m['id'])) 'Anulado',
            if (m['notes'] != null) m['notes'] as String,
          ].join(' · ')),
          trailing: puede &&
                  m['movement_type'] == 'consumo' &&
                  !anulados.contains(m['id'])
              ? IconButton(
                  icon: const Icon(Icons.undo),
                  tooltip: 'Anular el consumo',
                  onPressed: () => _anular(context, m['id'] as String))
              : null,
        ),
    ]);
  }
}
