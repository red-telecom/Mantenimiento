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

/// Material del almacén entregado a contratas y cuadrillas (MR-028). Las reglas las aplica la base de datos.
class MaterialService {
  MaterialService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  Future<List<Fila>> articulos() => _bd
      .from('inventory_items')
      .select('id, name, unit_of_measure, on_hand_qty, is_active')
      .eq('workspace_id', empresa)
      .order('name');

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
    required double cantidad,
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
      });

  Future<void> vincular(String movimiento, String? orden) =>
      _bd.rpc('material_vincular',
          params: {'p_movimiento': movimiento, 'p_orden': orden});
}
