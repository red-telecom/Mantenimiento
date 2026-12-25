import 'package:supabase_flutter/supabase_flutter.dart';

import 'zona_service.dart';

/// Cantidad con coma decimal y sin ceros sobrantes: `12,5`.
String cantidadTexto(num v) => v
    .toStringAsFixed(3)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceFirst('.', ',');

/// Lee «12,5» o «12.5». Nulo si no es una cantidad mayor que cero con tres decimales como mucho: «1.250,5» no
/// se interpreta, para no confundir miles con decimales.
double? leerCantidad(String texto) {
  final t = texto.trim();
  if (!RegExp(r'^\d{1,9}([.,]\d{1,3})?$').hasMatch(t)) return null;
  final v = double.parse(t.replaceFirst(',', '.'));
  return v > 0 ? v : null;
}

/// Números de serie escritos o leídos con el lector: uno por línea, o separados por comas.
List<String> leerSeries(String texto) => {
      for (final s in texto.split(RegExp(r'[\n,;]')))
        if (s.trim().isNotEmpty) s.trim().toUpperCase(),
    }.toList();

/// Cómo se llama un movimiento de entrega, devolución o consumo.
String nombreMovimiento(Map m) => switch (m['movement_type']) {
      'entrega' => 'Entregado',
      'devolucion' => 'Devuelto',
      'consumo' => m['origen'] == 'contrata'
          ? 'Consumido (material de la contrata)'
          : 'Consumido',
      _ => 'Consumo anulado',
    };

/// Material del almacén entregado a contratas y cuadrillas (MR-028). Las reglas las aplica la base de datos.
class MaterialService {
  MaterialService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  Future<List<Fila>> articulos() => _bd
      .from('inventory_items')
      .select('id, name, unit_of_measure, on_hand_qty, is_active, con_serie')
      .eq('workspace_id', empresa)
      .order('name');

  Future<List<Fila>> almacenes() => _bd
      .from('almacenes')
      .select()
      .eq('workspace_id', empresa)
      .order('nombre');

  /// Lo que hay de cada artículo en cada almacén. Sin almacén: todavía sin ubicar.
  Future<List<Fila>> existencias() => _bd
      .from('almacen_existencias')
      .select()
      .eq('workspace_id', empresa)
      .gt('cantidad', 0);

  /// shortcut: las 1000 primeras unidades en almacén; paginar cuando se queden cortas.
  Future<List<Fila>> seriesEnAlmacen() => _bd
      .from('material_series')
      .select('inventory_item_id, almacen_id, numero')
      .eq('workspace_id', empresa)
      .not('almacen_id', 'is', null)
      .order('numero')
      .limit(1000);

  /// shortcut: los 100 últimos; paginar cuando se queden cortos.
  Future<List<Fila>> movimientosDeAlmacen() => _bd
      .from('inventory_stock_movements')
      .select()
      .eq('workspace_id', empresa)
      .inFilter('movement_type', const ['receive', 'traslado', 'adjust'])
      .order('occurred_at', ascending: false)
      .limit(100);

  Future<List<Fila>> movimientosDeProyecto(String proyecto) => _bd
      .from('inventory_stock_movements')
      .select(
          '*, inventory_items(name, unit_of_measure), work_orders!inner(id, number, project_id)')
      .eq('workspace_id', empresa)
      .eq('work_orders.project_id', proyecto)
      .order('occurred_at', ascending: false)
      .limit(200);

  Future<void> guardarAlmacen(Fila datos, [String? id]) => id == null
      ? _bd.from('almacenes').insert({...datos, 'workspace_id': empresa})
      : _bd.from('almacenes').update(datos).eq('id', id);

  /// [tipo]: receive (entrada), traslado o adjust (recuento: [cantidad] o [series] dicen lo que hay de verdad).
  Future<void> moverAlmacen(
    String clave,
    String tipo, {
    required String articulo,
    String? almacen,
    String? destino,
    double? cantidad,
    List<String>? series,
    String? referencia,
    String? notas,
  }) =>
      _bd.rpc('almacen_mover', params: {
        'p_workspace': empresa,
        'p_clave': clave,
        'p_tipo': tipo,
        'p_articulo': articulo,
        'p_almacen': almacen,
        'p_cantidad': cantidad,
        'p_destino': destino,
        'p_series': series,
        'p_referencia': referencia,
        'p_notas': notas,
      });

  Future<List<Fila>> saldos() => _bd
      .from('material_saldos')
      .select()
      .eq('workspace_id', empresa)
      .gt('cantidad', 0);

  /// shortcut: los 200 últimos; paginar cuando se queden cortos.
  Future<List<Fila>> movimientos() => _bd
      .from('inventory_stock_movements')
      .select('*, work_orders(id, number)')
      .eq('workspace_id', empresa)
      .inFilter('movement_type', const ['entrega', 'devolucion'])
      .order('occurred_at', ascending: false)
      .limit(200);

  Future<List<Fila>> ordenes() => _bd
      .from('work_orders')
      .select('id, number, title, vendor_id')
      .eq('workspace_id', empresa)
      .neq('status', 'cancelled')
      .order('created_at', ascending: false)
      .limit(500);

  /// [clave] identifica el envío: repetirlo no repite el movimiento.
  Future<void> mover(
    String clave,
    String tipo, {
    required String articulo,
    required double? cantidad,
    String? almacen,
    List<String>? series,
    String? contrata,
    String? cuadrilla,
    String? orden,
    String? referencia,
    String? notas,
  }) =>
      _bd.rpc('material_mover', params: {
        'p_workspace': empresa,
        'p_clave': clave,
        'p_tipo': tipo,
        'p_articulo': articulo,
        'p_cantidad': cantidad,
        'p_vendor': contrata,
        'p_cuadrilla': cuadrilla,
        'p_orden': orden,
        'p_referencia': referencia,
        'p_notas': notas,
        'p_almacen': almacen,
        'p_series': series,
      });

  /// Gasto de material en una orden. [origen]: fibraport (sale de lo que tiene en su poder) o contrata (propio).
  Future<void> consumir(
    String clave,
    String orden,
    String origen, {
    required String articulo,
    double? cantidad,
    List<String>? series,
    String? contrata,
    String? cuadrilla,
    String? notas,
  }) =>
      _bd.rpc('material_consumir', params: {
        'p_workspace': empresa,
        'p_clave': clave,
        'p_orden': orden,
        'p_origen': origen,
        'p_articulo': articulo,
        'p_cantidad': cantidad,
        'p_vendor': contrata,
        'p_cuadrilla': cuadrilla,
        'p_series': series,
        'p_notas': notas,
      });

  /// Rectificar: compensa el consumo entero y conserva el original.
  Future<void> anularConsumo(String clave, String movimiento, String motivo) =>
      _bd.rpc('material_anular_consumo', params: {
        'p_clave': clave,
        'p_movimiento': movimiento,
        'p_motivo': motivo,
      });

  Future<void> vincular(String movimiento, String? orden) =>
      _bd.rpc('material_vincular',
          params: {'p_movimiento': movimiento, 'p_orden': orden});
}
