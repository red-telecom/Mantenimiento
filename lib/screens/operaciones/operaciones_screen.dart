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
  Fila? _centro;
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
      final c = await _servicio!
          .centro(zona: zona, tipo: tipo, dias: int.parse(dias));
      if (!mounted || (zona, tipo, dias) != (_zona, _tipo, _dias)) return;
      setState(() {
        _error = null;
        _centro = c;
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

  Widget _cifra(String texto, int valor,
      {IconData? alerta, String? plazo, VoidCallback? alPulsar}) {
    final activa = alerta != null && valor > 0;
    final elegida = plazo != null && _plazo == plazo;
    return SizedBox(
      width: 168,
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
                color: elegida
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).dividerColor,
                width: elegida ? 2 : 1)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: plazo == null
              ? alPulsar
              : () => setState(() => _plazo = elegida ? null : plazo),
          child: Semantics(
            selected: plazo == null ? null : elegida,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text('$valor',
                          style: Theme.of(context).textTheme.headlineSmall),
                      const Spacer(),
                      if (activa) Icon(alerta, color: AppColors.error),
                    ]),
                    Text(texto),
                  ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bloque(String titulo, List<Widget> contenido) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...contenido,
          ],
        ),
      );

  Widget _incidencia(Fila i) {
    final vence = fechaDe(i['vence_en']);
    final urgente = i['plazo'] == 'vencida' || i['plazo'] == 'sin_plazo';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
          switch (i['plazo']) {
            'vencida' => Icons.error_outline,
            'sin_plazo' => Icons.help_outline,
            'en_pausa' => Icons.pause_circle_outline,
            'al_dia' => Icons.check_circle_outline,
            _ => Icons.timer_outlined,
          },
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

  Widget _cuadrilla(Fila c) {
    final jornada = (c['horas_dia'] as num).toDouble();
    final horas = (c['horas'] as num).toDouble();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(c['no_disponible'] == true
          ? Icons.event_busy_outlined
          : c['en_curso'] != null
              ? Icons.engineering_outlined
              : Icons.groups_outlined),
      title: Text(c['nombre'] as String),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([
          if (c['no_disponible'] == true) 'No disponible',
          if (c['guardia'] == true) 'De guardia',
          c['en_curso'] == null
              ? 'Sin orden en curso'
              : 'En curso: ${c['en_curso']}',
          'Hoy: ${c['ordenes']}',
          '${horas.toStringAsFixed(1).replaceFirst('.', ',')} h de ${jornada.toStringAsFixed(1).replaceFirst('.', ',')}',
        ].join(' · ')),
        const SizedBox(height: 4),
        LinearProgressIndicator(
            value: (horas / jornada).clamp(0, 1).toDouble(),
            semanticsLabel: 'Jornada ocupada'),
      ]),
    );
  }

  List<Widget> _cumplimiento() {
    final datos = _centro!['cumplimiento'] as Map;
    return [
      for (final o in objetivosSla.entries)
        if (datos[o.key] case final Map d)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  '${o.value}: ${textoCumplimiento(d['a_tiempo'] as int, d['medidos'] as int)}'),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                  value: (d['a_tiempo'] as int) / (d['medidos'] as int),
                  semanticsLabel: 'Cumplimiento de ${o.value.toLowerCase()}'),
            ]),
          ),
      if (datos.isEmpty)
        const Text('Todavía no hay plazos que medir en este periodo.'),
      Text(
          'Mediana hasta restablecer: ${textoMinutos(_centro!['restablecer_minutos'] as num?)}'),
      const SizedBox(height: 4),
      const Text(
          'Cuenta las incidencias abiertas en el periodo con el SLA que se les aplicó. No entran las anuladas ni los plazos que aún corren.',
          style: TextStyle(color: AppColors.textTertiary)),
    ];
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
    final total = (_centro!['plazos'] as Map)
        .values
        .fold<int>(0, (a, b) => a + (b as int));
    final cuadrillas = hijas(_centro!, 'cuadrillas');
    final repetidas = hijas(_centro!, 'repetidas');
    final zonas = hijas(_centro!, 'zonas');
    final principal = _bloque(
        _plazo == null
            ? 'Incidencias abiertas ($total)'
            : '${plazosCentro[_plazo]} (${atencion.length})',
        [
          if (atencion.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Nada que atender aquí.')),
          for (final i in atencion.take(50)) _incidencia(i),
          if (atencion.length > 50)
            TextButton(
                onPressed: () => context.go('/incidents'),
                child: Text('Ver las ${atencion.length}')),
        ]);
    final lateral = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _bloque('Cuadrillas hoy', [
        if (cuadrillas.isEmpty) const Text('No hay cuadrillas activas.'),
        for (final c in cuadrillas) _cuadrilla(c),
      ]),
      _bloque('Por zona', [
        if (zonas.isEmpty) const Text('Sin incidencias abiertas.'),
        for (final z in zonas)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
                '${nombreDe(_catalogos!.zonas, z['zona_id'])}: ${z['abiertas']}${z['vencidas'] == 0 ? '' : ', con plazo vencido ${z['vencidas']}'}'),
          ),
      ]),
      _bloque('Cumplimiento del SLA', _cumplimiento()),
      if (repetidas.isNotEmpty)
        _bloque('Averías repetidas', [
          for (final r in repetidas)
            Text('${r['codigo']} · ${r['nombre']}: ${r['incidencias']}'),
        ]),
    ]);
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          _filtro('Zona', _zona, opcionesArbol(_catalogos!.zonas, 'Todas'),
              (v) => _zona = v),
          _filtro('Tipo', _tipo, opcionesArbol(_catalogos!.tipos, 'Todos'),
              (v) => _tipo = v),
          _filtro(
              'Periodo del cumplimiento',
              _dias,
              const {
                '7': 'Últimos 7 días',
                '30': 'Últimos 30 días',
                '90': 'Últimos 90 días',
                '365': 'Último año',
              },
              (v) => _dias = v ?? _dias),
        ]),
      ),
      _bloque('Plazos', [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in plazosCentro.entries)
            if (_n('plazos', p.key) > 0 ||
                const {'vencida', 'una_hora', 'cuatro_horas', 'sin_plazo'}
                    .contains(p.key))
              _cifra(p.value, _n('plazos', p.key),
                  plazo: p.key,
                  alerta: switch (p.key) {
                    'vencida' || 'una_hora' => Icons.error_outline,
                    'sin_plazo' => Icons.help_outline,
                    _ => null,
                  }),
        ]),
      ]),
      _bloque('Trabajo', [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (clave, texto, alerta) in const [
            ('en_curso', 'Órdenes en curso', false),
            ('sin_asignar', 'Órdenes sin asignar', true),
            ('sin_responder', 'Asignadas sin responder', true),
            ('sin_planificar', 'Sin planificar', false),
            ('retrasadas', 'Pasada su hora de fin', true),
          ])
            _cifra(texto, _n('ordenes', clave),
                alerta: alerta ? Icons.warning_amber_outlined : null,
                alPulsar: () => context.go(clave == 'sin_planificar'
                    ? '/planning'
                    : '/work-orders')),
          _cifra('Preventivos vencidos', _n('preventivo', 'vencidas'),
              alerta: Icons.warning_amber_outlined,
              alPulsar: () => context.go('/preventive')),
        ]),
      ]),
      if (ancho)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: principal),
          Expanded(flex: 2, child: lateral),
        ])
      else ...[
        principal,
        lateral,
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Centro de operaciones'),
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
