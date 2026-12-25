import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/planificacion_service.dart';
import '../../services/supabase/red_service.dart' show zonaYDentro;
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';

/// Tablero semanal: cuadrillas en filas, días en columnas y las órdenes sin planificar a un lado.
class PlanificacionScreen extends StatefulWidget {
  const PlanificacionScreen({super.key});

  @override
  State<PlanificacionScreen> createState() => _PlanificacionScreenState();
}

class _PlanificacionScreenState extends State<PlanificacionScreen> {
  PlanificacionService? _servicio;
  late IncidenciaService _incidencias;
  Object? _error;
  bool _gestiona = false;
  DateTime _lunes = lunesDe(DateTime.now());
  Catalogos? _catalogos;
  List<Fila> _ordenes = [], _pendientes = [], _disponibilidad = [];
  final _elegidas = <String>{};
  String? _zona;
  Set<Object?>? _zonas;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = PlanificacionService(empresa);
      _incidencias = IncidenciaService(empresa);
      _cargar();
    }
  }

  DateTime _dia(int n) => DateTime(_lunes.year, _lunes.month, _lunes.day + n);

  Future<void> _cargar() async {
    final lunes = _lunes;
    try {
      final (g, c, o, p, d) = await (
        _incidencias.gestiona(),
        _incidencias.catalogos(),
        _servicio!.semana(lunes),
        _servicio!.sinPlanificar(),
        _servicio!.disponibilidad(lunes, _dia(7)),
      ).wait;
      // Si mientras tanto se ha cambiado de semana, manda la última.
      if (!mounted || lunes != _lunes) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _catalogos = c;
        _ordenes = o;
        _pendientes = p;
        _disponibilidad = d;
        _elegidas.retainAll({for (final x in p) x['id']});
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _semana(DateTime lunes) {
    setState(() => _lunes = lunes);
    _cargar();
  }

  // Planificar --------------------------------------------------------------------

  Future<void> _planificar(List<Cambio> cambios) async {
    List<Fila> conflictos = const [];
    final bien = await aplicarCambio(context, () async {
      conflictos = await _servicio!.planificar(cambios);
    }, 'planificar', luego: () async {
      if (conflictos.isEmpty) await _cargar();
    });
    if (!mounted) return;
    if (!bien) return _cargar();
    if (conflictos.isEmpty) return;
    final numeros = {for (final c in cambios) c.orden['id']: c.orden['number']};
    final seguir = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hay conflictos'),
        content: SizedBox(
          width: 480,
          child: ListView(shrinkWrap: true, children: [
            for (final x in conflictos)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.warning_amber_outlined,
                    color: AppColors.warning),
                title: Text('${numeros[x['orden']]}'),
                subtitle:
                    Text('${conflictosPlan[x['clase']]}: ${x['detalle']}'),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Planificar igualmente')),
          FilledButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('No cambiar nada')),
        ],
      ),
    );
    if (seguir != true || !mounted) return;
    await aplicarCambio(
        context,
        () => _servicio!.planificar(cambios, aceptar: true),
        'planificar',
        luego: _cargar);
  }

  /// Soltar una orden en un día conserva su hora y su duración; si no tenía, empieza a las 8.
  void _soltar(Fila orden, String? cuadrilla, DateTime dia) {
    final antes = fechaDe(orden['scheduled_start']);
    final inicio = DateTime(
        dia.year, dia.month, dia.day, antes?.hour ?? 8, antes?.minute ?? 0);
    _planificar(encadenar([orden], cuadrilla, inicio));
  }

  Future<void> _dialogo(List<Fila> ordenes) async {
    final una = ordenes.length == 1 ? ordenes.single : null;
    var cuadrilla = una?['cuadrilla_id'] as String?;
    var inicio = fechaDe(una?['scheduled_start']) ??
        DateTime(_lunes.year, _lunes.month, _lunes.day, 8);
    if (una == null && inicio.isBefore(DateTime.now())) {
      final h = DateTime.now();
      inicio = DateTime(h.year, h.month, h.day + 1, 8);
    }
    var fin = una == null ? null : inicio.add(duracionDe(una));
    List<Cambio>? cambios;
    await mostrarFormulario(
      context,
      icono: Icons.calendar_view_week_outlined,
      titulo: una == null
          ? 'Planificar ${ordenes.length} órdenes'
          : 'Planificar ${una['number']}',
      boton: 'Planificar',
      campos: (contexto, refrescar) => [
        if (una == null)
          const Text(
              'Se colocan una detrás de otra a partir del inicio, según la duración de cada una.')
        else
          Row(children: [
            Expanded(child: Text(una['title'] as String)),
            TextButton(
                onPressed: () {
                  Navigator.pop(contexto);
                  context.go('/work-orders/${una['id']}');
                },
                child: const Text('Ver la orden')),
          ]),
        desplegable('Cuadrilla', cuadrilla, _opcionesCuadrilla(cuadrilla),
            (v) => cuadrilla = v),
        botonFechaHora(contexto, 'Inicio', inicio, (f) {
          refrescar(() {
            if (fin != null) fin = f.add(fin!.difference(inicio));
            inicio = f;
          });
        }),
        if (fin != null)
          botonFechaHora(
              contexto, 'Fin', fin, (f) => refrescar(() => fin = f)),
      ],
      enviar: () async {
        if (cuadrilla == null) return 'Elige una cuadrilla.';
        if (fin != null && !fin!.isAfter(inicio)) {
          return 'El fin tiene que ser posterior al inicio.';
        }
        cambios = una == null
            ? encadenar(ordenes, cuadrilla, inicio)
            : [(orden: una, cuadrilla: cuadrilla, inicio: inicio, fin: fin!)];
        return null;
      },
      luego: () async {},
    );
    if (cambios != null && mounted) await _planificar(cambios!);
  }

  Map<String?, String> _opcionesCuadrilla(String? actual) => {
        null: 'Elige una cuadrilla',
        for (final c in _catalogos!.cuadrillas)
          if (c['activa'] == true || c['id'] == actual)
            c['id'] as String: c['nombre'] as String,
      };

  Future<void> _anadirDisponibilidad() async {
    String? cuadrilla;
    var tipo = 'no_disponible';
    var desde = DateTime(_lunes.year, _lunes.month, _lunes.day, 8);
    var hasta = DateTime(_lunes.year, _lunes.month, _lunes.day, 18);
    final notas = TextEditingController();
    await mostrarFormulario(
      context,
      icono: Icons.event_busy_outlined,
      titulo: 'Guardia o ausencia',
      boton: 'Guardar',
      campos: (contexto, refrescar) => [
        desplegable('Cuadrilla', cuadrilla, _opcionesCuadrilla(null),
            (v) => cuadrilla = v),
        desplegable('Tipo', tipo, _tipos, (v) => tipo = v ?? tipo),
        botonFechaHora(
            contexto, 'Desde', desde, (f) => refrescar(() => desde = f)),
        botonFechaHora(
            contexto, 'Hasta', hasta, (f) => refrescar(() => hasta = f)),
        StackedField(label: 'Notas', child: TextField(controller: notas)),
      ],
      enviar: () async {
        if (cuadrilla == null) return 'Elige una cuadrilla.';
        if (!hasta.isAfter(desde)) return 'El final es anterior al comienzo.';
        await ZonaService(_servicio!.empresa)
            .guardar('cuadrilla_disponibilidad', {
          'cuadrilla_id': cuadrilla,
          'tipo': tipo,
          'desde': desde.toUtc().toIso8601String(),
          'hasta': hasta.toUtc().toIso8601String(),
          'notas': oNulo(notas),
        });
        return null;
      },
      luego: _cargar,
    );
  }

  static const _tipos = {
    'no_disponible': 'No disponible',
    'guardia': 'De guardia',
  };

  // Piezas ------------------------------------------------------------------------

  /// Órdenes de la zona elegida. La carga de cada cuadrilla se calcula siempre con todas.
  bool _enZona(Fila o) =>
      _zonas?.contains(o['zona_id']) ?? true;

  static final _hora = DateFormat('HH:mm');
  static final _nombreDia = DateFormat('EEE d MMM');

  List<Fila> _de(Object? cuadrilla, DateTime dia) => [
        for (final o in _ordenes)
          if (o['cuadrilla_id'] == cuadrilla &&
              DateUtils.isSameDay(fechaDe(o['scheduled_start']), dia))
            o
      ];

  Iterable<Fila> _ausencias(Object? cuadrilla, DateTime dia) =>
      _disponibilidad.where((d) =>
          d['cuadrilla_id'] == cuadrilla &&
          fechaDe(d['desde'])!
              .isBefore(DateTime(dia.year, dia.month, dia.day + 1)) &&
          fechaDe(d['hasta'])!.isAfter(dia));

  String _horas(double h) =>
      '${NumberFormat('0.#', 'es').format(h)} h';

  Widget _etiquetaDisponibilidad(Fila d) => Row(children: [
        Icon(
            d['tipo'] == 'guardia'
                ? Icons.notifications_active_outlined
                : Icons.event_busy_outlined,
            size: 16),
        const SizedBox(width: 4),
        Expanded(
          child: Tooltip(
            message: [
              '${fechaHora(fechaDe(d['desde'])!)} – ${fechaHora(fechaDe(d['hasta'])!)}',
              if (d['notas'] != null) d['notas'],
            ].join('\n'),
            child: Text(_tipos[d['tipo']]!,
                style: Theme.of(context).textTheme.labelMedium),
          ),
        ),
        if (_gestiona)
          IconButton(
            tooltip: 'Eliminar',
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            icon: const Icon(Icons.close),
            onPressed: () async {
              if (!await confirmarBorrado(context, _tipos[d['tipo']]!) ||
                  !mounted) {
                return;
              }
              await aplicarCambio(
                  context,
                  () => ZonaService(_servicio!.empresa)
                      .borrar('cuadrilla_disponibilidad', d['id'] as String),
                  'eliminar la guardia o ausencia',
                  luego: _cargar);
            },
          ),
      ]);

  bool _movible(Fila o) =>
      _gestiona && !const {'completed', 'cancelled'}.contains(o['status']);

  Widget _tarjeta(Fila o, {bool arrastrable = true}) {
    final desde = fechaDe(o['scheduled_start']);
    final hasta = fechaDe(o['scheduled_end']);
    final texto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
            [
              if (desde != null)
                '${_hora.format(desde)}${hasta == null ? '' : '–${_hora.format(hasta)}'}',
              o['number'],
            ].join(' · '),
            style: Theme.of(context).textTheme.labelSmall),
        Text(o['title'] as String,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        Text(
            [
              WorkOrderStatus.fromWire(o['status'] as String?).label,
              if (o['zona_id'] != null)
                nombreDe(_catalogos!.zonas, o['zona_id']),
            ].join(' · '),
            style: Theme.of(context).textTheme.labelSmall),
      ],
    );
    final tarjeta = Card(
      margin: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        onTap: () => _movible(o)
            ? _dialogo([o])
            : context.go('/work-orders/${o['id']}'),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: texto),
            // En el tablero no cabe: la ventana de planificar lleva a la orden.
            if (!arrastrable || !_movible(o))
              IconButton(
                tooltip: 'Abrir ${o['number']}',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.open_in_new, size: 16),
                onPressed: () => context.go('/work-orders/${o['id']}')),
          ]),
        ),
      ),
    );
    if (!arrastrable || !_movible(o)) return tarjeta;
    return Draggable<Fila>(
      data: o,
      feedback: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
              width: 200,
              child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('${o['number']} · ${o['title']}')))),
      childWhenDragging: Opacity(opacity: .4, child: tarjeta),
      child: tarjeta,
    );
  }

  Widget _celda(Fila? cuadrilla, DateTime dia) {
    final ordenes = _de(cuadrilla?['id'], dia);
    final horas = [
      for (final o in ordenes)
        (o['estimated_hours'] as num?)?.toDouble() ??
            duracionDe(o).inMinutes / 60
    ].fold(0.0, (a, b) => a + b);
    final jornada = (cuadrilla?['horas_dia'] as num?)?.toDouble();
    final pasada = jornada != null && horas > jornada;
    return DragTarget<Fila>(
      onWillAcceptWithDetails: (_) => cuadrilla != null,
      onAcceptWithDetails: (d) =>
          _soltar(d.data, cuadrilla!['id'] as String, dia),
      builder: (contexto, encima, _) => Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.all(4),
        color: encima.isEmpty
            ? null
            : Theme.of(contexto).colorScheme.primaryContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final d in _ausencias(cuadrilla?['id'], dia))
              _etiquetaDisponibilidad(d),
            for (final o in ordenes)
              if (_enZona(o)) _tarjeta(o),
            if (horas > 0 && jornada != null)
              Text('${_horas(horas)} de ${_horas(jornada)}',
                  textAlign: TextAlign.end,
                  style: Theme.of(contexto).textTheme.labelSmall?.copyWith(
                      color: pasada ? AppColors.error : null,
                      fontWeight: pasada ? FontWeight.w600 : null)),
          ],
        ),
      ),
    );
  }

  /// Cuadrillas activas y las que, sin estarlo, tienen algo esta semana. Nulo: órdenes sin cuadrilla.
  List<Fila?> get _filas => [
        for (final c in _catalogos!.cuadrillas)
          if (c['activa'] == true ||
              _ordenes.any((o) => o['cuadrilla_id'] == c['id']))
            c,
        if (_ordenes.any((o) => o['cuadrilla_id'] == null)) null,
      ];

  Widget _tablero() {
    final hoy = DateTime.now();
    Widget rotulo(String t, {bool fuerte = false}) => Padding(
        padding: const EdgeInsets.all(8),
        child: Text(t,
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: fuerte ? Theme.of(context).colorScheme.primary : null)));
    // Sin Table: sus filas y celdas accesibles fallan con tarjetas que se arrastran dentro.
    Widget fila(Widget cabecera, List<Widget> celdas) => DecoratedBox(
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: Theme.of(context).dividerColor))),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 120, child: cabecera),
                for (final c in celdas)
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          border: Border(
                              left: BorderSide(
                                  color: Theme.of(context).dividerColor))),
                      child: c,
                    ),
                  ),
              ],
            ),
          ),
        );
    return LayoutBuilder(
      builder: (_, espacio) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          // Por debajo de esto las tarjetas no se leen: se desplaza hacia los lados.
          width: espacio.maxWidth < 1170 ? 1170 : espacio.maxWidth,
          child: SingleChildScrollView(
            child: Column(children: [
              fila(rotulo('Cuadrilla'), [
                for (var n = 0; n < 7; n++)
                  rotulo(_nombreDia.format(_dia(n)),
                      fuerte: DateUtils.isSameDay(_dia(n), hoy)),
              ]),
              for (final c in _filas)
                fila(
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c?['nombre'] as String? ?? 'Sin cuadrilla',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          if (c?['vehiculo'] != null)
                            Text(c!['vehiculo'] as String,
                                style: Theme.of(context).textTheme.labelSmall),
                        ]),
                  ),
                  [for (var n = 0; n < 7; n++) _celda(c, _dia(n))],
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _listaPendientes({required bool arrastrable}) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text('Sin planificar (${_pendientes.length})',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_elegidas.isNotEmpty)
            FilledButton(
              onPressed: () => _dialogo([
                for (final o in _pendientes)
                  if (_elegidas.contains(o['id'])) o
              ]),
              child: Text('Planificar ${_elegidas.length}'),
            ),
          if (_pendientes.isEmpty) const Text('Todo tiene fecha.'),
          for (final o in _pendientes.where(_enZona))
            Row(children: [
              if (_gestiona)
                Semantics(
                  label: 'Elegir ${o['number']}',
                  child: Checkbox(
                    value: _elegidas.contains(o['id']),
                    onChanged: (v) => setState(() => v == true
                        ? _elegidas.add(o['id'] as String)
                        : _elegidas.remove(o['id'])),
                  ),
                ),
              Expanded(child: _tarjeta(o, arrastrable: arrastrable)),
            ]),
        ],
      );

  Widget _listaSemana() => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (var n = 0; n < 7; n++) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(_nombreDia.format(_dia(n)),
                  style: Theme.of(context).textTheme.titleSmall),
            ),
            for (final c in _filas)
              if (_de(c?['id'], _dia(n)).isNotEmpty ||
                  _ausencias(c?['id'], _dia(n)).isNotEmpty) ...[
                Text(c?['nombre'] as String? ?? 'Sin cuadrilla'),
                for (final d in _ausencias(c?['id'], _dia(n)))
                  _etiquetaDisponibilidad(d),
                for (final o in _de(c?['id'], _dia(n)).where(_enZona))
                  _tarjeta(o, arrastrable: false),
              ],
            if (_ordenes.every((o) =>
                !DateUtils.isSameDay(fechaDe(o['scheduled_start']), _dia(n))))
              const Text('Sin órdenes',
                  style: TextStyle(color: AppColors.textTertiary)),
          ],
        ],
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, espacio) {
        final ancho = espacio.maxWidth >= 1000;
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Planificación'),
              actions: [
                if (_gestiona)
                  IconButton(
                      tooltip: 'Guardia o ausencia',
                      icon: const Icon(Icons.event_busy_outlined),
                      onPressed: _anadirDisponibilidad),
                IconButton(
                    tooltip: 'Cuadrillas',
                    icon: const Icon(Icons.groups_outlined),
                    onPressed: () => context.go('/work-orders/crews')),
                IconButton(
                    tooltip: 'Actualizar',
                    icon: const Icon(Icons.refresh),
                    onPressed: _servicio == null ? null : _cargar),
              ],
              bottom: ancho
                  ? null
                  : TabBar(tabs: [
                      const Tab(text: 'Semana'),
                      Tab(text: 'Sin planificar (${_pendientes.length})'),
                    ]),
            ),
            body: Column(children: [
              if (_catalogos != null && _catalogos!.zonas.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 260,
                      child: desplegable(
                          'Zona',
                          _zona,
                          opcionesArbol(_catalogos!.zonas, 'Todas'),
                          (v) => setState(() {
                                _zona = v;
                                _zonas = v == null
                                    ? null
                                    : zonaYDentro(_catalogos!.zonas, v);
                              })),
                    ),
                  ),
                ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                    tooltip: 'Semana anterior',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _semana(_dia(-7))),
                TextButton(
                    onPressed: () => _semana(lunesDe(DateTime.now())),
                    child: Text(
                        '${fechaCorta(_lunes)} – ${fechaCorta(_dia(6))}')),
                IconButton(
                    tooltip: 'Semana siguiente',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _semana(_dia(7))),
              ]),
              Expanded(
                child: cuerpoCargado(
                  hayEmpresa: _servicio != null,
                  error: _error,
                  cargado: _catalogos != null,
                  accion: 'cargar la planificación',
                  reintentar: _cargar,
                  cuerpo: () => ancho
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                                width: 280,
                                child: _listaPendientes(arrastrable: true)),
                            const VerticalDivider(width: 1),
                            Expanded(child: _tablero()),
                          ],
                        )
                      : TabBarView(children: [
                          _listaSemana(),
                          _listaPendientes(arrastrable: false),
                        ]),
                ),
              ),
            ]),
          ),
        );
      });
}
