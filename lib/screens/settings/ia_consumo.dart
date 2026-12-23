import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/supabase/ia_service.dart';
import '../../services/supabase/incidencia_service.dart' show fechaDe, hijas;
import '../../services/supabase/red_service.dart' show sinFormula;
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/budget_export_io.dart'
    if (dart.library.html) '../../utils/budget_export_web.dart' as descarga;
import '../../widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart';
import 'ia_screen.dart' show numeroDe;

String _csv(List<List<Object?>> filas) =>
    '\uFEFF${const ListToCsvConverter(fieldDelimiter: ';').convert(filas)}';

DateTime _inicioDeMes([DateTime? d]) {
  final x = d ?? DateTime.now();
  return DateTime(x.year, x.month);
}

String _mes(DateTime d) {
  final t = DateFormat('MMMM yyyy', 'es').format(d);
  return t[0].toUpperCase() + t.substring(1);
}

/// Tabla que se desplaza de lado si no cabe.
Widget _tabla(List<String> columnas, List<List<String>> filas) =>
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: [
          for (final (i, c) in columnas.indexed)
            DataColumn(label: Text(c), numeric: i > 0)
        ],
        rows: [
          for (final f in filas)
            DataRow(cells: [for (final c in f) DataCell(Text(c))])
        ],
      ),
    );

/// Carga algo que depende de un periodo y lo vuelve a pedir al cambiarlo.
mixin _Periodo<T extends StatefulWidget> on State<T> {
  DateTime desde = _inicioDeMes();
  DateTime hasta = DateTime.now();
  Fila? datos;
  Object? error;

  Future<Fila> pedir();

  @override
  void initState() {
    super.initState();
    cargar();
  }

  Future<void> cargar() async {
    final pedido = (desde, hasta);
    try {
      final r = await pedir();
      if (mounted && pedido == (desde, hasta)) {
        setState(() {
          datos = r;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void periodo(DateTime a, DateTime b) {
    setState(() {
      desde = a.isAfter(b) ? b : a;
      hasta = b;
      datos = null;
    });
    cargar();
  }

  Widget fechas() => Wrap(spacing: 8, runSpacing: 8, children: [
        SizedBox(
            width: 180,
            child: botonFecha(
                context, 'Desde', desde, (d) => periodo(d, hasta))),
        SizedBox(
            width: 180,
            child: botonFecha(
                context, 'Hasta', hasta, (d) => periodo(desde, d))),
      ]);

  Widget cifra(String titulo, String valor, [String? nota]) => SizedBox(
        width: 220,
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: Theme.of(context).textTheme.bodySmall),
              Text(valor, style: Theme.of(context).textTheme.headlineSmall),
              if (nota != null)
                Text(nota, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );

  Widget cargado(List<Widget> Function() hijos) => cuerpoCargado(
      hayEmpresa: true,
      error: error,
      cargado: datos != null,
      accion: 'cargar los datos',
      reintentar: cargar,
      cuerpo: () => ListView(padding: const EdgeInsets.all(16), children: [
            for (final h in hijos())
              Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                      padding: const EdgeInsets.only(bottom: 16), child: h))
          ]));
}

/// Consumo por día, mes, modelo, persona y función.
class IaConsumo extends StatefulWidget {
  const IaConsumo({super.key, required this.servicio});

  final IaService servicio;

  @override
  State<IaConsumo> createState() => _IaConsumoState();
}

class _IaConsumoState extends State<IaConsumo>
    with _Periodo, AutomaticKeepAliveClientMixin {
  String _vista = 'dia';

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Fila> pedir() => widget.servicio.consumo(desde, hasta);

  String _clave(Fila f) {
    final c = f['clave'] as String?;
    return switch (_vista) {
      'dia' => fechaCorta(DateTime.parse(c!)),
      'mes' => _mes(DateTime.parse(c!)),
      'funcion' => funcionesIa[c] ?? '$c',
      'canal' => canalesIa[c] ?? '$c',
      'modelo' => () {
          final i = c!.indexOf(' · ');
          return '${proveedoresIa[c.substring(0, i)]}${c.substring(i)}';
        }(),
      _ => c ?? 'Servidor',
    };
  }

  /// Importe de cada día, contando los días sin consumo.
  Widget _barras() {
    final porDia = {
      for (final f in hijas(datos!, 'dia')) f['clave']: f,
    };
    final dias = [
      for (var d = DateTime.utc(desde.year, desde.month, desde.day);
          !d.isAfter(DateTime.utc(hasta.year, hasta.month, hasta.day));
          d = d.add(const Duration(days: 1)))
        d
    ];
    if (dias.length < 2 || dias.length > 92) return const SizedBox.shrink();
    num valor(DateTime d) =>
        porDia[fechaIso(d)]?['importe'] as num? ?? 0;
    final maximo = dias.map(valor).reduce((a, b) => a > b ? a : b);
    if (maximo == 0) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Importe facturable por día. Máximo: ${euros(maximo)}',
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      SizedBox(
        height: 140,
        width: 760,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in dias)
            Expanded(
              child: Tooltip(
                message: '${fechaCorta(d)}: ${euros(valor(d))}',
                child: Container(
                  color: Colors.transparent,
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: Container(
                    height: valor(d) == 0 ? 0 : 4 + 134 * (valor(d) / maximo),
                    constraints: const BoxConstraints(maxWidth: 24),
                    decoration: const BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(4))),
                  ),
                ),
              ),
            ),
        ]),
      ),
      SizedBox(
        width: 760,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(fechaCorta(dias.first),
              style: Theme.of(context).textTheme.bodySmall),
          Text(fechaCorta(dias.last),
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    ]);
  }

  Future<void> _exportar() => aplicarCambio(
      context,
      () async => descarga.exportCsv(
          _csv(filasConsumo(await widget.servicio.detalle(desde, hasta),
              economia: false, seguro: sinFormula)),
          'consumo-ia-${fechaIso(desde)}-${fechaIso(hasta)}.csv',
          'Consumo de inteligencia artificial'),
      'exportar el consumo',
      luego: () async {});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return cargado(() {
      final t = hijas(datos!, 'total').firstOrNull ?? const <String, dynamic>{};
      final operaciones = t['operaciones'] as num? ?? 0,
          gratuitas = t['gratuitas'] as num? ?? 0,
          pendientes = t['pendientes'] as num? ?? 0;
      return [
        fechas(),
        Wrap(spacing: 12, runSpacing: 12, children: [
          cifra('Importe facturable', euros(t['importe'] as num? ?? 0),
              pendientes == 0 ? null : 'Faltan $pendientes por conocer su coste'),
          cifra('Peticiones', entero(operaciones),
              '${entero(gratuitas)} gratuitas, ${entero(operaciones - gratuitas)} de pago'),
          if ((t['estimado'] as num? ?? 0) > 0)
            cifra('Con clave propia', euros(t['estimado'] as num),
                'Estimación: lo factura el proveedor'),
        ]),
        _barras(),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
          SizedBox(
              width: 260,
              child: desplegable(
                  'Agrupar por',
                  _vista,
                  const {
                    'dia': 'Día',
                    'mes': 'Mes',
                    'modelo': 'Proveedor y modelo',
                    'persona': 'Persona',
                    'funcion': 'Función',
                    'canal': 'Canal',
                  },
                  (v) => setState(() => _vista = v!))),
          OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'),
              onPressed: operaciones == 0 ? null : _exportar),
        ]),
        if (operaciones == 0)
          const Text('No hay consumo en este periodo.')
        else
          _tabla([
            'Concepto', 'Peticiones', 'Gratuitas', 'Fallidas',
            'Tokens de entrada', 'Tokens de salida', 'Importe', 'Pendientes', //
          ], [
            for (final f in hijas(datos!, _vista))
              [
                _clave(f),
                entero(f['operaciones'] as num),
                entero(f['gratuitas'] as num),
                entero(f['fallidas'] as num),
                entero(f['entrada'] as num),
                entero(f['salida'] as num),
                euros(f['importe'] as num),
                entero(f['pendientes'] as num),
              ]
          ]),
      ];
    });
  }
}

/// Lo que se factura de un mes por el consumo del servicio.
class IaInforme extends StatefulWidget {
  const IaInforme({super.key, required this.servicio});

  final IaService servicio;

  @override
  State<IaInforme> createState() => _IaInformeState();
}

class _IaInformeState extends State<IaInforme>
    with _Periodo, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Fila> pedir() => widget.servicio.informe(desde);

  Future<void> _exportar() => aplicarCambio(
      context,
      () => descarga.exportCsv(
          _csv([
            ['Mes', 'Estado', 'Proveedor', 'Modelo', 'Función', 'Peticiones', 'Tokens de entrada', 'Tokens de salida', 'Importe (€)'],
            for (final l in hijas(datos!, 'lineas'))
              [
                _mes(desde),
                datos!['definitivo'] == true ? 'Definitivo' : 'Provisional',
                proveedoresIa[l['tipo']], sinFormula(l['modelo']),
                funcionesIa[l['funcion']], l['operaciones'], l['entrada'],
                l['salida'], '${l['importe']}'.replaceAll('.', ','), //
              ],
            ['Total', '', '', '', '', '', '', '', '${datos!['total']}'.replaceAll('.', ',')],
          ]),
          'informe-ia-${DateFormat('yyyy-MM').format(desde)}.csv',
          'Informe facturable de inteligencia artificial'),
      'exportar el informe',
      luego: () async {});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return cargado(() {
      final lineas = hijas(datos!, 'lineas'),
          pendientes = datos!['pendientes'] as int;
      return [
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
              tooltip: 'Mes anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: () {
                final m = DateTime(desde.year, desde.month - 1);
                periodo(m, m);
              }),
          Text(_mes(desde), style: Theme.of(context).textTheme.titleMedium),
          IconButton(
              tooltip: 'Mes siguiente',
              icon: const Icon(Icons.chevron_right),
              onPressed: !desde.isBefore(_inicioDeMes())
                  ? null
                  : () {
                      final m = DateTime(desde.year, desde.month + 1);
                      periodo(m, m);
                    }),
        ]),
        cifra('Total facturable', euros(datos!['total'] as num),
            datos!['definitivo'] == true ? 'Definitivo' : 'Provisional'),
        Text(pendientes > 0
            ? 'Provisional: quedan $pendientes operaciones por conocer su coste.'
            : datos!['definitivo'] == true
                ? 'El mes ha terminado y todos los costes son definitivos.'
                : 'Provisional: el mes no ha terminado.'),
        const Text(
            'Importes según la tarifa del servicio, sin impuestos. No incluye lo que un proveedor factura directamente con claves propias.'),
        if (lineas.isEmpty)
          const Text('No hay consumo facturable en este mes.')
        else ...[
          _tabla([
            'Modelo', 'Peticiones', 'Tokens de entrada', 'Tokens de salida',
            'Importe', //
          ], [
            for (final l in lineas)
              [
                '${proveedoresIa[l['tipo']]} · ${l['modelo']} · ${funcionesIa[l['funcion']]}',
                entero(l['operaciones'] as num),
                entero(l['entrada'] as num),
                entero(l['salida'] as num),
                euros(l['importe'] as num),
              ]
          ]),
          OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'),
              onPressed: _exportar),
        ],
      ];
    });
  }
}

/// Coste, tarifa y margen. Solo la ve quien presta el servicio: la base rechaza a los demás.
class IaEconomia extends StatefulWidget {
  const IaEconomia({super.key, required this.servicio});

  final IaService servicio;

  @override
  State<IaEconomia> createState() => _IaEconomiaState();
}

class _IaEconomiaState extends State<IaEconomia>
    with _Periodo, AutomaticKeepAliveClientMixin {
  List<Fila> _pendientes = const [];

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Fila> pedir() async {
    final (e, d) = await (
      widget.servicio.economia(desde, hasta),
      widget.servicio.detalle(desde, hasta, economia: true),
    ).wait;
    _pendientes = [
      for (final o in d)
        if (o['coste_estado'] == 'pendiente' && o['estado'] != 'en_curso') o
    ];
    return e;
  }

  Future<void> _tarifa() async {
    final n = TextEditingController(), nota = TextEditingController();
    await mostrarFormulario(
      context,
      icono: Icons.percent,
      titulo: 'Tarifa del servicio',
      boton: 'Aplicar desde ahora',
      campos: (_, __) => [
        const Text(
            'Multiplica el coste cobrado por el proveedor. Solo vale para las peticiones que empiecen a partir de ahora.'),
        StackedField(label: 'Multiplicador', child: TextField(controller: n)),
        StackedField(
            label: 'Nota (opcional)', child: TextField(controller: nota)),
      ],
      enviar: () async {
        final x = numeroDe(n);
        if (x == null || x < 0 || x > 100) return 'Escribe un número de 0 a 100.';
        await widget.servicio.fijarTarifa(x, oNulo(nota));
        return null;
      },
      luego: cargar,
    );
  }

  Future<void> _conciliar(Fila o) async {
    final coste = TextEditingController();
    var moneda = 'USD';
    await mostrarFormulario(
      context,
      icono: Icons.receipt_long_outlined,
      titulo: 'Coste cobrado',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        const Text(
            'Copia lo que el proveedor ha cobrado por esta operación. No se puede cambiar después.'),
        Text('${o['modelo']} · ${o['id_externo'] ?? 'sin identificador del proveedor'}'),
        StackedField(label: 'Coste', child: TextField(controller: coste)),
        desplegable('Moneda', moneda, const {'USD': 'Dólares', 'EUR': 'Euros'},
            (v) => refrescar(() => moneda = v!)),
      ],
      enviar: () async {
        final x = numeroDe(coste);
        if (x == null || x < 0) return 'Escribe el coste cobrado.';
        await widget.servicio.conciliar(o['id'] as String, x, moneda);
        return null;
      },
      luego: cargar,
    );
  }

  Future<void> _exportar() => aplicarCambio(
      context,
      () async => descarga.exportCsv(
          _csv(filasConsumo(
              await widget.servicio.detalle(desde, hasta, economia: true),
              economia: true,
              seguro: sinFormula)),
          'economia-ia-${fechaIso(desde)}-${fechaIso(hasta)}.csv',
          'Economía del servicio'),
      'exportar la economía',
      luego: () async {});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return cargado(() {
      final e = datos!, coste = e['coste'] as num, importe = e['importe'] as num;
      return [
        const Text(
            'Esta vista es privada: quien administra la plataforma no la ve.'),
        fechas(),
        Wrap(spacing: 12, runSpacing: 12, children: [
          cifra('Coste de adquisición', euros(coste)),
          cifra('Importe facturable', euros(importe)),
          cifra('Margen', euros(importe - coste)),
          cifra(
              'Tarifa vigente',
              e['multiplicador'] == null
                  ? 'Sin fijar'
                  : '× ${'${e['multiplicador']}'.replaceAll('.', ',')}'),
        ]),
        Wrap(spacing: 8, children: [
          FilledButton.icon(
              icon: const Icon(Icons.percent),
              label: const Text('Cambiar tarifa'),
              onPressed: _tarifa),
          OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'),
              onPressed: _exportar),
        ]),
        if (hijas(e, 'modelos').isNotEmpty)
          _tabla([
            'Modelo', 'Peticiones', 'Coste', 'Importe', //
          ], [
            for (final m in hijas(e, 'modelos'))
              [
                '${proveedoresIa[m['tipo']]} · ${m['modelo']}',
                entero(m['operaciones'] as num),
                euros(m['coste'] as num),
                euros(m['importe'] as num),
              ]
          ]),
        if (_pendientes.isNotEmpty) ...[
          Text('Pendientes de coste (${_pendientes.length})',
              style: Theme.of(context).textTheme.titleMedium),
          const Text(
              'El servidor pregunta a OpenRouter cada pocos minutos. El resto se anota a mano.'),
          for (final o in _pendientes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${proveedoresIa[o['tipo']]} · ${o['modelo']}'),
              subtitle: Text(
                  '${fechaHora(fechaDe(o['fecha'])!)} · ${funcionesIa[o['funcion']]}'),
              trailing: TextButton(
                  onPressed: () => _conciliar(o),
                  child: const Text('Anotar coste')),
            ),
        ],
        Text('Historial de tarifas',
            style: Theme.of(context).textTheme.titleMedium),
        if (hijas(e, 'tarifas').isEmpty)
          const Text('Sin tarifa no se pueden usar modelos de pago del servicio.'),
        for (final t in hijas(e, 'tarifas'))
          Text(
              '× ${'${t['multiplicador']}'.replaceAll('.', ',')} desde el ${fechaHora(fechaDe(t['desde'])!)}${t['nota'] == null ? '' : ' · ${t['nota']}'}'),
      ];
    });
  }
}
