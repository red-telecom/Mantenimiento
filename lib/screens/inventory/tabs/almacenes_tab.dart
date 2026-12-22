import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../../providers/auth_provider.dart';
import '../../../services/supabase/incidencia_service.dart';
import '../../../services/supabase/material_service.dart';
import '../../../services/supabase/zona_service.dart';
import '../../../utils/etiquetas.dart';
import '../../../widgets/forms/stacked_field.dart';
import '../../settings/configuracion_comun.dart';

String nombreAlmacen(List<Fila> almacenes, Object? id) => id == null
    ? 'Sin ubicar'
    : almacenes.where((a) => a['id'] == id).firstOrNull?['nombre'] as String? ??
        'Almacén no disponible';

/// Cantidad o, si el artículo los lleva, números de serie.
Widget campoCantidad(bool conSerie, TextEditingController cantidad,
        TextEditingController series, {String etiqueta = 'Cantidad'}) =>
    conSerie
        ? StackedField(
            label: 'Números de serie, uno por línea',
            child: TextField(controller: series, minLines: 3, maxLines: 8))
        : StackedField(
            label: etiqueta,
            child: TextField(
                controller: cantidad,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true)));

/// Qué hay en cada almacén y furgoneta, con sus entradas, traslados y recuentos.
class AlmacenesTab extends StatefulWidget {
  const AlmacenesTab({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  State<AlmacenesTab> createState() => _AlmacenesTabState();
}

class _AlmacenesTabState extends State<AlmacenesTab> {
  late final _servicio = MaterialService(widget.workspaceId);
  Object? _error;
  Catalogos? _catalogos;
  List<Fila> _almacenes = [],
      _articulos = [],
      _existencias = [],
      _series = [],
      _movimientos = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final (c, al, ar, e, s, m) = await (
        IncidenciaService(widget.workspaceId).catalogos(),
        _servicio.almacenes(),
        _servicio.articulos(),
        _servicio.existencias(),
        _servicio.seriesEnAlmacen(),
        _servicio.movimientosDeAlmacen(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _catalogos = c;
        _almacenes = al;
        _articulos = ar;
        _existencias = e;
        _series = s;
        _movimientos = m;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Fila? _articulo(Object? id) =>
      _articulos.where((a) => a['id'] == id).firstOrNull;

  String _nombre(Object? articulo) =>
      _articulo(articulo)?['name'] as String? ?? 'Artículo no disponible';

  String _conUnidad(num cantidad, Object? articulo) =>
      '${cantidadTexto(cantidad)} ${etiqueta(_articulo(articulo)?['unit_of_measure'] as String? ?? '')}'
          .trim();

  Future<void> _editar([Fila? almacen]) {
    final nombre = TextEditingController(text: almacen?['nombre'] as String?);
    String? clase = almacen?['clase'] as String? ?? 'almacen';
    var cuadrilla = almacen?['cuadrilla_id'] as String?;
    var activo = almacen?['activo'] as bool? ?? true;
    return mostrarFormulario(
      context,
      icono: Icons.warehouse_outlined,
      titulo: almacen == null ? 'Nuevo almacén' : 'Editar almacén',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        StackedField(label: 'Nombre', child: TextField(controller: nombre)),
        desplegable(
            'Tipo',
            clase,
            const {'almacen': 'Almacén', 'furgoneta': 'Furgoneta'},
            (v) => refrescar(() => clase = v)),
        if (clase == 'furgoneta')
          desplegable(
              'Cuadrilla que la lleva',
              cuadrilla,
              {
                null: 'Ninguna fija',
                for (final q in _catalogos!.cuadrillas)
                  if (q['activa'] == true || q['id'] == cuadrilla)
                    q['id'] as String: q['nombre'] as String,
              },
              (v) => refrescar(() => cuadrilla = v)),
        if (almacen != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('En uso'),
            subtitle: const Text(
                'Si lo quitas no podrá recibir material, pero sí vaciarse.'),
            value: activo,
            onChanged: (v) => refrescar(() => activo = v),
          ),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe un nombre.';
        await _servicio.guardarAlmacen({
          'nombre': nombre.text.trim(),
          'clase': clase,
          'cuadrilla_id': clase == 'furgoneta' ? cuadrilla : null,
          'activo': activo,
        }, almacen?['id'] as String?);
        return null;
      },
      luego: _cargar,
    );
  }

  Map<String?, String> _enUso([String? menos]) => {
        null: 'Elige un almacén',
        for (final a in _almacenes)
          if (a['activo'] == true && a['id'] != menos)
            a['id'] as String: a['nombre'] as String,
      };

  /// [tipo]: receive, traslado o adjust, como en la base de datos.
  Future<void> _mover(String tipo) {
    final clave = const Uuid().v4();
    final cantidad = TextEditingController();
    final series = TextEditingController();
    final referencia = TextEditingController();
    final notas = TextEditingController();
    String? articulo, destino;
    // «-» es «Sin ubicar».
    var almacen = tipo == 'traslado'
        ? null
        : _enUso().keys.whereType<String>().singleOrNull;
    bool conSerie() => _articulo(articulo)?['con_serie'] == true;
    final (icono, titulo, boton) = switch (tipo) {
      'receive' => (Icons.move_to_inbox_outlined, 'Entrada de material', 'Dar entrada'),
      'traslado' => (Icons.swap_horiz, 'Traslado entre almacenes', 'Trasladar'),
      _ => (Icons.fact_check_outlined, 'Recuento', 'Guardar recuento'),
    };
    return mostrarFormulario(
      context,
      icono: icono,
      titulo: titulo,
      boton: boton,
      campos: (_, refrescar) => [
        desplegable(
            'Material',
            articulo,
            {
              null: 'Elige un material',
              for (final a in _articulos)
                if (tipo == 'traslado'
                    ? (a['on_hand_qty'] as num) > 0
                    : a['is_active'] == true)
                  a['id'] as String: a['name'] as String,
            },
            (v) => refrescar(() {
                  articulo = v;
                  if (tipo == 'traslado') almacen = null;
                })),
        if (tipo == 'traslado') ...[
          desplegable(
              'Sale de',
              almacen,
              {
                null: 'Elige un almacén',
                for (final e in _existencias)
                  if (e['inventory_item_id'] == articulo)
                    e['almacen_id'] as String? ?? '-':
                        '${nombreAlmacen(_almacenes, e['almacen_id'])} (hay ${_conUnidad(e['cantidad'] as num, articulo)})',
              },
              (v) => refrescar(() {
                    almacen = v;
                    if (destino == v) destino = null;
                  })),
          desplegable('Va a', destino, _enUso(almacen),
              (v) => refrescar(() => destino = v)),
        ] else
          desplegable('Almacén', almacen, _enUso(),
              (v) => refrescar(() => almacen = v)),
        if (tipo == 'adjust')
          const Text(
              'Escribe lo que hay de verdad en ese almacén. Se anotará la diferencia con lo que constaba.'),
        campoCantidad(conSerie(), cantidad, series,
            etiqueta: tipo == 'adjust' ? 'Cantidad contada' : 'Cantidad'),
        if (tipo != 'adjust')
          StackedField(
              label: 'Albarán o referencia',
              child: TextField(controller: referencia)),
        StackedField(
            label: tipo == 'adjust' ? 'Notas (obligatorias si no cuadra)' : 'Notas',
            child: TextField(controller: notas, maxLines: 2)),
      ],
      enviar: () async {
        if (articulo == null) return 'Elige un material.';
        if (almacen == null) return 'Elige un almacén.';
        if (tipo == 'traslado' && destino == null) return 'Elige a dónde va.';
        final numeros = leerSeries(series.text);
        final cero = tipo == 'adjust' &&
            RegExp(r'^0+([.,]0+)?$').hasMatch(cantidad.text.trim());
        final n = cero ? 0.0 : leerCantidad(cantidad.text);
        if (!conSerie() && n == null) {
          return 'Escribe una cantidad válida, sin puntos de millar.';
        }
        if (conSerie() && numeros.isEmpty && tipo != 'adjust') {
          return 'Escribe los números de serie.';
        }
        await _servicio.moverAlmacen(clave, tipo,
            articulo: articulo!,
            almacen: almacen == '-' ? null : almacen,
            destino: destino,
            cantidad: conSerie() ? null : n,
            series: conSerie() ? numeros : null,
            referencia: oNulo(referencia),
            notas: oNulo(notas));
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _titulo(String texto, [Widget? accion]) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 8, 4),
        child: Row(children: [
          Expanded(
            child: Semantics(
                header: true,
                child: Text(texto,
                    style: Theme.of(context).textTheme.titleMedium)),
          ),
          if (accion != null) accion,
        ]),
      );

  List<Widget> _contenido(Object? almacen) {
    final hay = _existencias.where((e) => e['almacen_id'] == almacen).toList()
      ..sort((a, b) => _nombre(a['inventory_item_id'])
          .toLowerCase()
          .compareTo(_nombre(b['inventory_item_id']).toLowerCase()));
    return [
      if (hay.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Está vacío.')),
      for (final e in hay)
        ListTile(
          dense: true,
          leading: const Icon(Icons.inventory_2_outlined),
          title: Text(_nombre(e['inventory_item_id'])),
          subtitle: _articulo(e['inventory_item_id'])?['con_serie'] == true
              ? Text(_series
                  .where((s) =>
                      s['almacen_id'] == almacen &&
                      s['inventory_item_id'] == e['inventory_item_id'])
                  .map((s) => s['numero'])
                  .join(', '))
              : null,
          trailing: Text(
              _conUnidad(e['cantidad'] as num, e['inventory_item_id']),
              style: Theme.of(context).textTheme.titleSmall),
        ),
    ];
  }

  String _movimiento(Fila m) {
    final q = m['quantity'] as num;
    final cuanto = _conUnidad(q.abs(), m['inventory_item_id']);
    return '${switch (m['movement_type']) {
      'receive' => 'Entrada: $cuanto',
      'traslado' => 'Traslado: $cuanto',
      _ => q == 0
          ? 'Recuento sin diferencias'
          : 'Recuento: ${q < 0 ? 'faltan' : 'sobran'} $cuanto',
    }} · ${_nombre(m['inventory_item_id'])}';
  }

  @override
  Widget build(BuildContext context) {
    final puede = context
        .watch<AuthProvider>()
        .effectivePermissions
        .hasModuleAccess('inventory', 'write');
    return cuerpoCargado(
      hayEmpresa: widget.workspaceId.isNotEmpty,
      error: _error,
      cargado: _catalogos != null,
      accion: 'cargar los almacenes',
      reintentar: _cargar,
      cuerpo: () => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (puede)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (_almacenes.isNotEmpty) ...[
                  FilledButton.icon(
                      icon: const Icon(Icons.move_to_inbox_outlined),
                      label: const Text('Entrada'),
                      onPressed: () => _mover('receive')),
                  OutlinedButton.icon(
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('Traslado'),
                      onPressed: () => _mover('traslado')),
                  OutlinedButton.icon(
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('Recuento'),
                      onPressed: () => _mover('adjust')),
                ],
                OutlinedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo almacén'),
                    onPressed: _editar),
              ]),
            ),
          if (_almacenes.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'Todavía no hay almacenes. Crea el primero para dar entrada al material.')),
          for (final a in _almacenes) ...[
            _titulo(
              [
                a['nombre'] as String,
                if (a['clase'] == 'furgoneta') 'furgoneta',
                if (a['cuadrilla_id'] != null) textoAsignacion(a, _catalogos!),
                if (a['activo'] != true) 'fuera de uso',
              ].join(' · '),
              puede
                  ? IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'Editar ${a['nombre']}',
                      onPressed: () => _editar(a))
                  : null,
            ),
            ..._contenido(a['id']),
          ],
          if (_existencias.any((e) => e['almacen_id'] == null)) ...[
            _titulo('Sin ubicar'),
            ..._contenido(null),
          ],
          _titulo('Últimos movimientos'),
          if (_movimientos.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Todavía no hay movimientos.')),
          for (final m in _movimientos)
            ListTile(
              leading: Icon(switch (m['movement_type']) {
                'receive' => Icons.move_to_inbox_outlined,
                'traslado' => Icons.swap_horiz,
                _ => Icons.fact_check_outlined,
              }),
              title: Text(_movimiento(m)),
              subtitle: Text([
                fechaHora(fechaDe(m['occurred_at'])!),
                m['movement_type'] == 'traslado'
                    ? '${nombreAlmacen(_almacenes, m['almacen_id'])} → ${nombreAlmacen(_almacenes, m['almacen_destino_id'])}'
                    : nombreAlmacen(_almacenes, m['almacen_id']),
                if (m['referencia'] != null) 'Ref. ${m['referencia']}',
                if (m['notes'] != null) m['notes'] as String,
                if (_catalogos!.personas[m['created_by']] != null)
                  _catalogos!.personas[m['created_by']]!,
              ].join(' · ')),
            ),
        ],
      ),
    );
  }
}
