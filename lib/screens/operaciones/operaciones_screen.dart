import 'dart:async';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/operaciones_service.dart';
import '../../services/supabase/red_service.dart' show sinFormula;
import '../../services/supabase/sla_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/budget_export_io.dart'
    if (dart.library.html) '../../utils/budget_export_web.dart' as descarga;
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';
import 'graficas.dart';

/// Centro de operaciones: qué corre prisa, quién está en ello y cómo se cumplen los plazos.
class OperacionesScreen extends StatefulWidget {
  const OperacionesScreen({super.key});

  @override
  State<OperacionesScreen> createState() => _OperacionesScreenState();
}

class _OperacionesScreenState extends State<OperacionesScreen> {
  OperacionesService? _servicio;
  late IncidenciaService _incidencias;
  Timer? _reloj;
  Object? _error;
  Catalogos? _catalogos;
  Fila? _centro, _evolucion;
  bool _enTabla = false;
  String? _zona, _tipo, _plazo;
  String _dias = '30';

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = OperacionesService(empresa);
      _incidencias = IncidenciaService(empresa);
      _cargar();
      _reloj = Timer.periodic(const Duration(minutes: 1), (_) => _cargar());
    }
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    final (zona, tipo, dias) = (_zona, _tipo, _dias);
    try {
      _catalogos ??= await _incidencias.catalogos();
      final [c, e] = await Future.wait([
        _servicio!.centro(zona: zona, tipo: tipo, dias: int.parse(dias)),
        _servicio!.tendencia(zona: zona, tipo: tipo, dias: int.parse(dias)),
      ]);
      if (!mounted || (zona, tipo, dias) != (_zona, _tipo, _dias)) return;
      setState(() {
        _error = null;
        _centro = c;
        _evolucion = e;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  int _n(String grupo, String clave) =>
      ((_centro![grupo] as Map)[clave] as num?)?.toInt() ?? 0;

  Future<void> _exportar() => aplicarCambio(
      context,
      () => descarga.exportCsv(
          '\uFEFF${const ListToCsvConverter(fieldDelimiter: ';').convert([
                [
                  'Número', 'Título', 'Estado', 'Prioridad', 'Zona', 'Tipo',
                  'Situación del plazo', 'Objetivo', 'Vence', //
                ],
                for (final i in hijas(_centro!, 'atencion'))
                  [
                    i['numero'],
                    sinFormula(i['titulo']),
                    estadosIncidencia[i['estado']],
                    WorkOrderPriority.fromWire(i['prioridad'] as String?).label,
                    sinFormula(nombreDe(_catalogos!.zonas, i['zona_id'])),
                    sinFormula(nombreDe(_catalogos!.tipos, i['tipo_id'])),
                    plazosCentro[i['plazo']],
                    objetivosSla[i['objetivo']] ?? '',
                    i['vence_en'] == null
                        ? ''
                        : fechaHora(fechaDe(i['vence_en'])!),
                  ]
              ])}',
          'incidencias-${fechaIso(DateTime.now())}.csv',
          'Incidencias abiertas'),
      'exportar las incidencias',
      luego: () async {});

  // Piezas --------------------------------------------------------------------------

  Map _periodo(String cual) => (_evolucion!['periodos'] as Map)[cual] as Map;

  void _filtrar(String plazo) =>
      setState(() => _plazo = _plazo == plazo ? null : plazo);

  List<Periodo> _tramos() => [
        for (final t in hijas(_evolucion!, 'tramos'))
          if (DateTime.parse(t['dia'] as String) case final dia)
            (
              eje: _evolucion!['unidad'] == 'month'
                  ? fechaCorta(dia).substring(3)
                  : fechaCorta(dia).substring(0, 5),
              nombre: switch (_evolucion!['unidad']) {
                'day' => fechaCorta(dia),
                'week' => 'Semana del ${fechaCorta(dia)}',
                _ => 'Mes de ${fechaCorta(dia).substring(3)}',
              },
              entradas: t['entradas'] as int,
              restablecidas: t['restablecidas'] as int,
              pendientes: t['pendientes'] as int,
            ),
      ];

  // Contadores ----------------------------------------------------------------------

  List<Widget> _contadores(List<Periodo> tramos) {
    final ahora = _periodo('ahora'), antes = _periodo('antes');
    final pendientes = ahora['pendientes'] as int;
    final mas = pendientes - (antes['pendientes'] as int);
    final abiertas = _abiertas, vencidas = _n('plazos', 'vencida');
    final prontas = _n('plazos', 'una_hora') + _n('plazos', 'cuatro_horas');
    final (bien, medidos) = (ahora['a_tiempo'] as int, ahora['medidos'] as int);
    final (bienAntes, medidosAntes) =
        (antes['a_tiempo'] as int, antes['medidos'] as int);
    final puntos = medidos == 0 || medidosAntes == 0
        ? null
        : (100 * bien / medidos).floor() -
            (100 * bienAntes / medidosAntes).floor();
    final minutos = ahora['restablecer_minutos'] as num?,
        minutosAntes = antes['restablecer_minutos'] as num?;
    return [
      Tarjeta(
        titulo: 'Averías sin restablecer',
        alPulsar: () => context.go('/incidents'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cifra('$pendientes'),
          Diferencia(
              mas == 0
                  ? 'Igual que hace $_dias días'
                  : '${mas.abs()} ${mas > 0 ? 'más' : 'menos'} que hace $_dias días',
              sube: mas == 0 ? null : mas > 0,
              mejora: mas < 0),
          const SizedBox(height: AppSpacing.sm),
          Tendencia([for (final t in tramos) t.pendientes]),
        ]),
      ),
      Tarjeta(
        titulo: 'Con el plazo vencido',
        elegida: _plazo == 'vencida',
        alPulsar: () => _filtrar('vencida'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cifra('$vencidas', alerta: vencidas > 0),
          Diferencia('de $abiertas incidencias abiertas'),
          const SizedBox(height: AppSpacing.sm),
          Barra(
              nombre: 'Vencen en menos de 4 h',
              cifra: '$prontas',
              partes: [(vencidas, AppColors.error), (prontas, AppColors.warning)],
              tope: abiertas),
        ]),
      ),
      Tarjeta(
        titulo: 'Plazos cumplidos',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Medidor(medidos == 0 ? null : bien / medidos,
              centro: medidos == 0 ? '–' : '${(100 * bien / medidos).floor()} %'),
          const SizedBox(height: AppSpacing.xs),
          Diferencia(
              [
                medidos == 0 ? 'Sin plazos medidos' : '$bien de $medidos',
                if (puntos == 0) 'igual que en el periodo anterior',
                if (puntos != null && puntos != 0)
                  '${puntos.abs()} ${puntos.abs() == 1 ? 'punto' : 'puntos'} ${puntos > 0 ? 'más' : 'menos'} que en el periodo anterior',
              ].join(', '),
              sube: puntos == null || puntos == 0 ? null : puntos > 0,
              mejora: (puntos ?? 0) > 0),
        ]),
      ),
      Tarjeta(
        titulo: 'Tiempo hasta restablecer',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cifra(textoMinutos(minutos)),
          const Diferencia('Mediana: la mitad tarda menos'),
          const SizedBox(height: AppSpacing.sm),
          for (final (nombre, valor, color) in [
            ('Este periodo', minutos, colorEntradas),
            ('Periodo anterior', minutosAntes, AppColors.textTertiary),
          ])
            Barra(
                nombre: nombre,
                cifra: textoMinutos(valor),
                partes: [(valor ?? 0, color)],
                tope: [minutos ?? 0, minutosAntes ?? 0, 1]
                    .reduce((a, b) => a > b ? a : b)),
        ]),
      ),
    ];
  }

  // Gráficas ------------------------------------------------------------------------

  Widget _graficaEvolucion(List<Periodo> tramos) {
    final vacia = tramos.every((t) => t.entradas + t.restablecidas == 0);
    final entradas = tramos.fold(0, (a, t) => a + t.entradas),
        restablecidas = tramos.fold(0, (a, t) => a + t.restablecidas);
    return Tarjeta(
      titulo: 'Entradas y restablecidas',
      extra: IconButton(
          tooltip: _enTabla ? 'Ver la gráfica' : 'Ver las cifras en una tabla',
          icon: Icon(_enTabla ? Icons.bar_chart : Icons.table_rows_outlined),
          onPressed: () => setState(() => _enTabla = !_enTabla)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Leyenda({
          'Entradas: $entradas': colorEntradas,
          'Restablecidas: $restablecidas': colorRestablecidas,
        }),
        const SizedBox(height: AppSpacing.sm),
        if (_enTabla)
          SizedBox(
            height: 220,
            width: double.infinity,
            child: SingleChildScrollView(
              child: Table(children: [
                for (final fila in [
                  const ['Fecha', 'Entradas', 'Restablecidas', 'Pendientes'],
                  for (final t in tramos.reversed)
                    [
                      t.nombre,
                      '${t.entradas}',
                      '${t.restablecidas}',
                      '${t.pendientes}',
                    ],
                ])
                  TableRow(children: [
                    for (final c in fila)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(c)),
                  ]),
              ]),
            ),
          )
        else if (vacia)
          const SizedBox(
              height: 220,
              width: double.infinity,
              child: Center(child: Text('Sin incidencias en este periodo.')))
        else
          Columnas(tramos),
      ]),
    );
  }

  Widget _graficaPlazos() => Tarjeta(
        titulo: 'Plazos de lo que está abierto',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pulsa una barra para ver solo esas incidencias.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: AppSpacing.xs),
          for (final p in plazosCentro.entries)
            if (_n('plazos', p.key) > 0 ||
                const {'vencida', 'una_hora', 'cuatro_horas', 'sin_plazo'}
                    .contains(p.key))
              Barra(
                  nombre: p.value,
                  cifra: '${_n('plazos', p.key)}',
                  partes: [(_n('plazos', p.key), _color(p.key))],
                  tope: _abiertas,
                  icono: _icono(p.key),
                  colorIcono: _n('plazos', p.key) > 0 &&
                          const {'vencida', 'una_hora', 'sin_plazo'}
                              .contains(p.key)
                      ? AppColors.error
                      : null,
                  elegida: _plazo == p.key,
                  alPulsar: () => _filtrar(p.key)),
        ]),
      );

  Widget _graficaTrabajo() => Tarjeta(
        titulo: 'Órdenes abiertas: ${_n('ordenes', 'abiertas')}',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (clave, texto, alerta) in const [
            ('en_curso', 'En curso', false),
            ('sin_asignar', 'Sin asignar', true),
            ('sin_responder', 'Asignadas sin responder', true),
            ('sin_planificar', 'Sin planificar', false),
            ('retrasadas', 'Pasada su hora de fin', true),
          ])
            Barra(
                nombre: texto,
                cifra: '${_n('ordenes', clave)}',
                partes: [
                  (
                    _n('ordenes', clave),
                    alerta ? AppColors.warning : colorEntradas
                  )
                ],
                tope: _n('ordenes', 'abiertas'),
                icono: alerta && _n('ordenes', clave) > 0
                    ? Icons.warning_amber_outlined
                    : null,
                alPulsar: () => context.go(
                    clave == 'sin_planificar' ? '/planning' : '/work-orders')),
          Barra(
              nombre: 'Preventivos vencidos',
              cifra:
                  '${_n('preventivo', 'vencidas')} de ${_n('preventivo', 'pendientes')}',
              partes: [(_n('preventivo', 'vencidas'), AppColors.warning)],
              tope: _n('preventivo', 'pendientes'),
              icono: _n('preventivo', 'vencidas') > 0
                  ? Icons.warning_amber_outlined
                  : null,
              alPulsar: () => context.go('/preventive')),
        ]),
      );

  Widget _graficaZonas() {
    final zonas = hijas(_centro!, 'zonas');
    final tope = zonas.fold<int>(
        0, (m, z) => (z['abiertas'] as int) > m ? z['abiertas'] as int : m);
    return Tarjeta(
      titulo: 'Incidencias por zona',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (zonas.isEmpty)
          const Text('Sin incidencias abiertas.')
        else
          const Leyenda({
            'Plazo vencido': AppColors.error,
            'Resto': colorEntradas,
          }),
        for (final z in zonas.take(8))
          Barra(
              nombre: nombreDe(_catalogos!.zonas, z['zona_id']),
              cifra: z['vencidas'] == 0
                  ? '${z['abiertas']}'
                  : '${z['abiertas']}, vencidas ${z['vencidas']}',
              partes: [
                (z['vencidas'] as int, AppColors.error),
                ((z['abiertas'] as int) - (z['vencidas'] as int), colorEntradas),
              ],
              tope: tope),
        if (zonas.length > 8) Text('Y ${zonas.length - 8} zonas más.'),
      ]),
    );
  }

  Widget _graficaCuadrillas() {
    final cuadrillas = hijas(_centro!, 'cuadrillas');
    String horas(num h) => h.toStringAsFixed(1).replaceFirst('.', ',');
    return Tarjeta(
      titulo: 'Jornada de las cuadrillas hoy',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (cuadrillas.isEmpty) const Text('No hay cuadrillas activas.'),
        for (final c in cuadrillas)
          Barra(
              nombre: c['nombre'] as String,
              cifra: '${horas(c['horas'] as num)} de ${horas(c['horas_dia'] as num)} h',
              partes: [
                (
                  c['horas'] as num,
                  (c['horas'] as num) > (c['horas_dia'] as num)
                      ? AppColors.warning
                      : colorEntradas
                )
              ],
              tope: c['horas_dia'] as num,
              icono: c['no_disponible'] == true
                  ? Icons.event_busy_outlined
                  : c['en_curso'] != null
                      ? Icons.engineering_outlined
                      : Icons.groups_outlined,
              detalle: [
                if (c['no_disponible'] == true) 'No disponible',
                if (c['guardia'] == true) 'De guardia',
                c['en_curso'] == null
                    ? 'Sin orden en curso'
                    : 'En curso: ${c['en_curso']}',
                'Órdenes hoy: ${c['ordenes']}',
              ].join(' · ')),
      ]),
    );
  }

  Widget _graficaCumplimiento() {
    final datos = _centro!['cumplimiento'] as Map;
    return Tarjeta(
      titulo: 'Cumplimiento por objetivo',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (datos.isEmpty)
          const Text('Todavía no hay plazos que medir en este periodo.'),
        for (final o in objetivosSla.entries)
          if (datos[o.key] case final Map d)
            Barra(
                nombre: o.value,
                cifra: textoCumplimiento(d['a_tiempo'] as int, d['medidos'] as int),
                partes: [(d['a_tiempo'] as int, colorEntradas)],
                tope: d['medidos'] as int),
        const SizedBox(height: AppSpacing.xs),
        Text(
            'Cuenta las incidencias abiertas en el periodo con el SLA que se les aplicó. No entran las anuladas ni los plazos que aún corren.',
            style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  Widget _graficaRepetidas(List<Fila> repetidas) => Tarjeta(
        titulo: 'Averías repetidas',
        child: Column(children: [
          for (final r in repetidas)
            Barra(
                nombre: '${r['codigo']} · ${r['nombre']}',
                cifra: '${r['incidencias']}',
                partes: [(r['incidencias'] as int, colorEntradas)],
                tope: repetidas.first['incidencias'] as int),
        ]),
      );

  // Lista ---------------------------------------------------------------------------

  int get _abiertas => (_centro!['plazos'] as Map)
      .values
      .fold<int>(0, (a, b) => a + (b as int));

  static IconData _icono(Object? plazo) => switch (plazo) {
        'vencida' => Icons.error_outline,
        'sin_plazo' => Icons.help_outline,
        'en_pausa' => Icons.pause_circle_outline,
        'al_dia' => Icons.check_circle_outline,
        _ => Icons.timer_outlined,
      };

  static Color _color(String plazo) => switch (plazo) {
        'vencida' => AppColors.error,
        'una_hora' || 'cuatro_horas' => AppColors.warning,
        'al_dia' => AppColors.success,
        'sin_plazo' || 'en_pausa' => AppColors.textTertiary,
        _ => colorEntradas,
      };

  Widget _incidencia(Fila i) {
    final vence = fechaDe(i['vence_en']);
    final urgente = i['plazo'] == 'vencida' || i['plazo'] == 'sin_plazo';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(_icono(i['plazo']),
          color: urgente ? AppColors.error : AppColors.textSecondary),
      title: Text('${i['numero']} · ${i['titulo']}'),
      subtitle: Text([
        if (vence != null && i['plazo'] != 'en_pausa')
          '${objetivosSla[i['objetivo']]}: ${textoVencimiento(vence, DateTime.now())}'
        else
          plazosCentro[i['plazo']],
        estadosIncidencia[i['estado']],
        'Prioridad ${WorkOrderPriority.fromWire(i['prioridad'] as String?).label.toLowerCase()}',
        if (i['zona_id'] != null) nombreDe(_catalogos!.zonas, i['zona_id']),
        i['responsable_id'] == null
            ? 'Sin responsable'
            : _catalogos!.personas[i['responsable_id']] ??
                'Responsable no disponible',
      ].join(' · ')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go('/incidents/${i['id']}'),
    );
  }

  Widget _filtro(String etiqueta, String? valor, Map<String?, String> opciones,
          ValueChanged<String?> alCambiar) =>
      SizedBox(
        width: 220,
        child: desplegable(etiqueta, valor, opciones, (v) {
          setState(() => alCambiar(v));
          _cargar();
        }),
      );

  Widget _cuerpo(bool ancho) {
    final atencion = [
      for (final i in hijas(_centro!, 'atencion'))
        if (_plazo == null || i['plazo'] == _plazo) i
    ];
    final repetidas = hijas(_centro!, 'repetidas');
    final tramos = _tramos();
    final contadores = _contadores(tramos);
    final lista = Tarjeta(
        titulo: _plazo == null
            ? 'Incidencias abiertas ($_abiertas)'
            : '${plazosCentro[_plazo]} (${atencion.length})',
        extra: _plazo == null
            ? null
            : TextButton(
                onPressed: () => setState(() => _plazo = null),
                child: const Text('Quitar el filtro')),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (atencion.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Nada que atender aquí.')),
          for (final i in atencion.take(50)) _incidencia(i),
          if (atencion.length > 50)
            TextButton(
                onPressed: () => context.go('/incidents'),
                child: Text('Ver las ${atencion.length}')),
        ]));
    // En ancho, tarjetas de la misma altura en cada fila; en estrecho, una debajo de otra.
    Widget fila(Map<Widget, int> tarjetas, {bool siempre = false}) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ancho || siempre
              ? IntrinsicHeight(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (n, t) in tarjetas.entries.indexed) ...[
                          if (n > 0) const SizedBox(width: 12),
                          Expanded(flex: t.value, child: t.key),
                        ],
                      ]))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      for (final (n, t) in tarjetas.keys.indexed) ...[
                        if (n > 0) const SizedBox(height: 12),
                        t,
                      ],
                    ]),
        );
    final zonas = opcionesArbol(_catalogos!.zonas, 'Todas');
    final tipos = opcionesArbol(_catalogos!.tipos, 'Todos');
    const periodos = {
      '7': 'Últimos 7 días',
      '30': 'Últimos 30 días',
      '90': 'Últimos 90 días',
      '365': 'Último año',
    };
    final filtros = Wrap(spacing: 8, runSpacing: 8, children: [
      _filtro('Zona', _zona, zonas, (v) => _zona = v),
      _filtro('Tipo', _tipo, tipos, (v) => _tipo = v),
      _filtro('Periodo', _dias, periodos, (v) => _dias = v ?? _dias),
    ]);
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      if (ancho)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: filtros)
      else
        ExpansionTile(
          title: const Text('Filtros'),
          subtitle: Text([
            if (_zona != null) zonas[_zona]?.trim(),
            if (_tipo != null) tipos[_tipo]?.trim(),
            periodos[_dias],
          ].nonNulls.join(' · ')),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [filtros],
        ),
      if (ancho)
        fila({for (final c in contadores) c: 1})
      else ...[
        fila({contadores[0]: 1, contadores[1]: 1}, siempre: true),
        fila({contadores[2]: 1, contadores[3]: 1}, siempre: true),
      ],
      fila({_graficaEvolucion(tramos): 3, _graficaPlazos(): 2}),
      fila({
        _graficaTrabajo(): 1,
        _graficaCuadrillas(): 1,
        _graficaZonas(): 1,
      }),
      if (ancho)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 3, child: lista),
            const SizedBox(width: 12),
            Expanded(
                flex: 2,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _graficaCumplimiento(),
                      if (repetidas.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _graficaRepetidas(repetidas),
                      ],
                    ])),
          ]),
        )
      else
        fila({
          lista: 1,
          _graficaCumplimiento(): 1,
          if (repetidas.isNotEmpty) _graficaRepetidas(repetidas): 1,
        }),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const TituloPantalla('Centro de operaciones'),
          actions: [
            IconButton(
                tooltip: 'Exportar las incidencias abiertas',
                icon: const Icon(Icons.download_outlined),
                onPressed: _centro == null ? null : _exportar),
            IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _servicio == null ? null : _cargar),
          ],
        ),
        body: cuerpoCargado(
          hayEmpresa: _servicio != null,
          // Un fallo pasajero no borra lo que ya se ve; lo avisa.
          error: _centro == null ? _error : null,
          cargado: _centro != null,
          accion: 'cargar el centro de operaciones',
          reintentar: _cargar,
          cuerpo: () => Column(children: [
            if (_error != null)
              MaterialBanner(
                content: Text(
                    'No se ha podido actualizar. Datos de las ${fechaHora(fechaDe(_centro!['calculado_en'])!)}.'),
                actions: [
                  TextButton(
                      onPressed: _cargar, child: const Text('Reintentar'))
                ],
              ),
            Expanded(
              child: LayoutBuilder(
                  builder: (_, e) => _cuerpo(e.maxWidth >= 1000)),
            ),
          ]),
        ),
      );
}
