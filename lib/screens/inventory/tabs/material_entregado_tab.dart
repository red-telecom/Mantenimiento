import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../providers/auth_provider.dart';
import '../../../services/supabase/incidencia_service.dart';
import '../../../services/supabase/material_service.dart';
import '../../../services/supabase/zona_service.dart';
import '../../../utils/etiquetas.dart';
import '../../../utils/user_facing_error.dart';
import '../../../widgets/forms/stacked_field.dart';
import '../../settings/configuracion_comun.dart';

/// Material que tienen las contratas y las cuadrillas, con sus entregas y devoluciones.
class MaterialEntregadoTab extends StatefulWidget {
  const MaterialEntregadoTab({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  State<MaterialEntregadoTab> createState() => _MaterialEntregadoTabState();
}

class _MaterialEntregadoTabState extends State<MaterialEntregadoTab> {
  late final _servicio = MaterialService(widget.workspaceId);
  Object? _error;
  Catalogos? _catalogos;
  List<Fila> _articulos = [], _saldos = [], _movimientos = [], _ordenes = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final (c, a, s, m, o) = await (
        IncidenciaService(widget.workspaceId).catalogos(),
        _servicio.articulos(),
        _servicio.saldos(),
        _servicio.movimientos(),
        _servicio.ordenes(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _catalogos = c;
        _articulos = a;
        _saldos = s;
        _movimientos = m;
        _ordenes = o;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Fila? _articulo(Object? id) =>
      _articulos.where((a) => a['id'] == id).firstOrNull;

  String _conUnidad(num cantidad, Fila? articulo) =>
      '${cantidadTexto(cantidad)} ${etiqueta(articulo?['unit_of_measure'] as String? ?? '')}'
          .trim();

  Map<String?, String> _ordenesPara(String? contrata) => {
        null: 'Sin orden todavía',
        for (final o in _ordenes)
          if (o['vendor_id'] == null || o['vendor_id'] == contrata)
            o['id'] as String: '${o['number']} · ${o['title']}',
      };

  /// Con [saldo], devuelve material de ese saldo; sin él, entrega material del almacén.
  Future<void> _mover([Fila? saldo]) {
    final clave = const Uuid().v4();
    final cantidad = TextEditingController();
    final referencia = TextEditingController();
    final notas = TextEditingController();
    final devuelve = saldo != null;
    var articulo = saldo?['inventory_item_id'] as String?;
    // «c» contrata, «q» cuadrilla.
    String? destino;
    String? orden;
    String? contrataDe(String? d) => d == null
        ? null
        : d.startsWith('c')
            ? d.substring(1)
            : _catalogos!.cuadrillas.firstWhere(
                (q) => q['id'] == d.substring(1))['vendor_id'] as String?;
    return mostrarFormulario(
      context,
      icono: devuelve ? Icons.undo : Icons.outbox_outlined,
      titulo: devuelve ? 'Devolución al almacén' : 'Entregar material',
      boton: devuelve ? 'Devolver' : 'Entregar',
      campos: (_, refrescar) => [
        if (devuelve)
          Text('${_articulo(articulo)?['name'] ?? 'Artículo no disponible'}: '
              '${_conUnidad(saldo['cantidad'] as num, _articulo(articulo))} '
              'en poder de ${textoAsignacion(saldo, _catalogos!)}.')
        else ...[
          desplegable(
              'Material',
              articulo,
              {
                null: 'Elige un material',
                for (final a in _articulos)
                  if (a['is_active'] == true && (a['on_hand_qty'] as num) > 0)
                    a['id'] as String:
                        '${a['name']} (hay ${_conUnidad(a['on_hand_qty'] as num, a)})',
              },
              (v) => articulo = v),
          desplegable(
              'Se entrega a',
              destino,
              {
                null: 'Elige contrata o cuadrilla',
                for (final c in _catalogos!.contratas.entries)
                  'c${c.key}': c.value,
                for (final q in _catalogos!.cuadrillas)
                  if (q['activa'] == true)
                    'q${q['id']}': 'Cuadrilla ${q['nombre']}',
              },
              (v) => refrescar(() {
                    destino = v;
                    orden = null;
                  })),
        ],
        StackedField(
            label: 'Cantidad',
            child: TextField(
                controller: cantidad,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true))),
        if (!devuelve)
          desplegable('Orden de trabajo', orden,
              _ordenesPara(contrataDe(destino)), (v) => orden = v),
        StackedField(
            label: 'Albarán o referencia',
            child: TextField(controller: referencia)),
        StackedField(
            label: 'Notas', child: TextField(controller: notas, maxLines: 2)),
      ],
      enviar: () async {
        final n = leerCantidad(cantidad.text);
        if (articulo == null) return 'Elige un material.';
        if (!devuelve && destino == null) return 'Elige a quién se entrega.';
        if (n == null) {
          return 'Escribe una cantidad mayor que cero, sin puntos de millar.';
        }
        await _servicio.mover(
          clave,
          devuelve ? 'devolucion' : 'entrega',
          articulo: articulo!,
          cantidad: n,
          contrata:
              devuelve ? saldo['vendor_id'] as String? : contrataDe(destino),
          cuadrilla: devuelve
              ? saldo['cuadrilla_id'] as String?
              : destino!.startsWith('q')
                  ? destino!.substring(1)
                  : null,
          orden: orden,
          referencia: oNulo(referencia),
          notas: oNulo(notas),
        );
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _vincular(Fila m) {
    var orden = m['work_order_id'] as String?;
    return mostrarFormulario(
      context,
      icono: Icons.link,
      titulo: 'Vincular a una orden',
      boton: 'Guardar',
      campos: (_, __) => [
        const Text('No mueve material: solo anota para qué trabajo fue.'),
        desplegable('Orden de trabajo', orden,
            _ordenesPara(m['vendor_id'] as String?), (v) => orden = v),
      ],
      enviar: () async {
        await _servicio.vincular(m['id'] as String, orden);
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _titulo(String texto) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
        child: Semantics(
            header: true,
            child:
                Text(texto, style: Theme.of(context).textTheme.titleMedium)),
      );

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(UserFacingError.uiMessage(_error,
              action: 'cargar el material entregado')),
          const SizedBox(height: 12),
          FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
        ]),
      );
    }
    if (_catalogos == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final puede = context
        .watch<AuthProvider>()
        .effectivePermissions
        .hasModuleAccess('inventory', 'write');
    final saldos = [..._saldos]..sort((a, b) =>
        textoAsignacion(a, _catalogos!)
            .compareTo(textoAsignacion(b, _catalogos!)));
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (puede)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                  icon: const Icon(Icons.outbox_outlined),
                  label: const Text('Entregar material'),
                  onPressed: _mover),
            ),
          ),
        _titulo('En su poder'),
        if (saldos.isEmpty)
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('Nadie tiene material pendiente.')),
        for (final s in saldos)
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(
                '${_conUnidad(s['cantidad'] as num, _articulo(s['inventory_item_id']))} · ${_articulo(s['inventory_item_id'])?['name'] ?? 'Artículo no disponible'}'),
            subtitle: Text(textoAsignacion(s, _catalogos!)),
            trailing: puede
                ? TextButton(
                    onPressed: () => _mover(s), child: const Text('Devolver'))
                : null,
          ),
        _titulo('Entregas y devoluciones'),
        if (_movimientos.isEmpty)
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('Todavía no hay movimientos.')),
        for (final m in _movimientos)
          ListTile(
            leading: Icon(m['movement_type'] == 'entrega'
                ? Icons.outbox_outlined
                : Icons.undo),
            title: Text(
                '${m['movement_type'] == 'entrega' ? 'Entrega' : 'Devolución'}: ${_conUnidad(m['quantity'] as num, _articulo(m['inventory_item_id']))} · ${_articulo(m['inventory_item_id'])?['name'] ?? 'Artículo no disponible'}'),
            subtitle: Text([
              fechaHora(fechaDe(m['occurred_at'])!),
              textoAsignacion(m, _catalogos!),
              if (m['referencia'] != null) 'Ref. ${m['referencia']}',
              m['work_orders'] == null
                  ? 'Sin orden'
                  : (m['work_orders'] as Map)['number'] as String,
              if (m['notes'] != null) m['notes'] as String,
            ].join(' · ')),
            trailing: puede
                ? IconButton(
                    icon: const Icon(Icons.link),
                    tooltip: 'Vincular a una orden',
                    onPressed: () => _vincular(m))
                : null,
          ),
      ],
    );
  }
}
