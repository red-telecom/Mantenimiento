import 'package:flutter/material.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/partida_service.dart';
import '../../services/supabase/revision_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';

/// Partidas ejecutadas de una orden en la revisión de oficina: lo declarado, lo que propone el mapeo y lo que no encaja.
/// Solo para quien tiene el módulo de costes; la base de datos lo exige igual.
class PartidasOrden extends StatefulWidget {
  const PartidasOrden(
      {super.key,
      required this.servicio,
      required this.orden,
      required this.gestiona,
      required this.escribe,
      required this.alMostrar,
      required this.catalogos,
      required this.luego});

  final PartidaService servicio;

  /// La orden con su revisión, como la entrega `RevisionService.orden`.
  final Fila orden;
  final bool gestiona;

  /// Puede anotar: módulo de costes en escritura.
  final bool escribe;

  /// Se avisa solo cuando las partidas se han leído y están en pantalla: hasta entonces no se aprueba.
  final VoidCallback alMostrar;
  final Catalogos catalogos;
  final Future<void> Function() luego;

  @override
  State<PartidasOrden> createState() => _PartidasOrdenState();
}

class _PartidasOrdenState extends State<PartidasOrden> {
  List<Fila>? _versiones;
  List<Fila> _equivalencias = const [];
  Map<Object?, String> _nombres = const {};
  Object? _error;

  String get _id => widget.orden['id'] as String;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final s = widget.servicio;
    try {
      final (v, e, c) =
          await (s.ejecutadas(_id), s.equivalencias(), s.catalogos()).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _versiones = v;
        _equivalencias = e;
        _nombres = {for (final x in c) x['id']: x['nombre'] as String};
      });
      widget.alMostrar();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Las publicadas que valían el día en que se terminó la orden.
  Map<String?, String> _vigentes() {
    final terminada = fechaDe(widget.orden['completed_at'] ?? widget.orden['updated_at']) ??
        DateTime.now();
    final dia = fechaIso(terminada);
    return {
      for (final e in _equivalencias)
        if (e['publicada_en'] != null &&
            (e['vigente_desde'] as String).compareTo(dia) <= 0 &&
            (e['vigente_hasta'] == null ||
                (e['vigente_hasta'] as String).compareTo(dia) >= 0))
          e['id'] as String:
              '${_nombres[e['origen_id']]} → ${_nombres[e['destino_id']]} · versión ${e['numero']}',
    };
  }

  Future<void> _anotar() async {
    final actual = _versiones!.firstOrNull;
    final vigentes = _vigentes();
    if (vigentes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'No hay ninguna equivalencia publicada para el día en que se terminó la orden.')));
      return;
    }
    var equivalencia = vigentes.containsKey(actual?['equivalencia_id'])
        ? actual!['equivalencia_id'] as String
        : vigentes.keys.first!;
    final lineas = TextEditingController(
        text: actual == null ? null : escribirLado(actual['declaradas']));
    final motivo = TextEditingController();
    String? vista;

    Future<Fila> enviar({required bool guardar}) async {
      final l = leerLado(lineas.text);
      return widget.servicio.anotarEjecutadas(
          _id, equivalencia, l, (actual?['numero'] as int?) ?? 0,
          motivo: oNulo(motivo), guardar: guardar);
    }

    await mostrarFormulario(
      context,
      icono: Icons.compare_arrows,
      titulo: actual == null ? 'Anotar partidas' : 'Rectificar partidas',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        desplegable('Equivalencia', equivalencia, vigentes,
            (v) => refrescar(() => equivalencia = v!)),
        const Text(
            'Lo que declara la contrata, una partida por línea: código y cantidad. Por ejemplo, ABC;1,5. La unidad es la del catálogo.'),
        StackedField(
            label: 'Partidas ejecutadas',
            child: TextField(controller: lineas, minLines: 4, maxLines: 12)),
        if (actual != null)
          StackedField(
              label: 'Motivo del cambio',
              child: TextField(controller: motivo, maxLines: 2)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('Ver propuesta sin guardar'),
              onPressed: () async {
                String texto;
                try {
                  final r = await enviar(guardar: false);
                  texto = resumenDePropuesta(r['resultado'] as Map);
                } on FormatException catch (e) {
                  texto = e.message;
                } catch (e) {
                  texto = mensajeDeRechazo(e, 'calcular la propuesta');
                }
                refrescar(() => vista = texto);
              }),
        ),
        if (vista != null) Semantics(liveRegion: true, child: Text(vista!)),
      ],
      enviar: () async {
        if (actual != null && oNulo(motivo) == null) return 'Indica el motivo.';
        try {
          await enviar(guardar: true);
          return null;
        } on FormatException catch (e) {
          return e.message;
        }
      },
      luego: () async {
        await _cargar();
        await widget.luego();
      },
    );
  }

  Widget _apartado(String titulo, List<String> lineas) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (lineas.isEmpty) const Text('Nada'),
          for (final l in lineas) Text(l),
        ]),
      );

  String _cabecera(Fila v) => [
        'Versión ${v['numero']}',
        fechaHora(fechaDe(v['momento'])!),
        if (widget.catalogos.personas[v['autor_id']] != null)
          widget.catalogos.personas[v['autor_id']]!,
        if (v['motivo'] != null) v['motivo'] as String,
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final versiones = _versiones;
    final estado = revisionDe(widget.orden)?['estado'];
    final actual = versiones?.firstOrNull;
    final anterior = (versiones?.length ?? 0) > 1 ? versiones![1] : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding:
            const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.sm),
        child: Semantics(
            header: true,
            child: Text('Partidas ejecutadas',
                style: Theme.of(context).textTheme.titleMedium)),
      ),
      if (_error != null) ...[
        Text(mensajeDeRechazo(_error!, 'cargar las partidas')),
        TextButton(onPressed: _cargar, child: const Text('Reintentar')),
      ] else if (versiones == null)
        const Center(child: CircularProgressIndicator())
      else ...[
        if (widget.gestiona &&
            widget.escribe &&
            (estado == 'pendiente' || estado == 'devuelta'))
          OutlinedButton.icon(
              icon: const Icon(Icons.playlist_add_check),
              label: Text(
                  actual == null ? 'Anotar partidas' : 'Rectificar partidas'),
              onPressed: _anotar),
        if (actual == null)
          const Text('No se han anotado partidas.')
        else ...[
          Text(_cabecera(actual)),
          _apartado(
              'Declarado', [for (final l in actual['declaradas'] as List) lineaPartida(l as Map)]),
          _apartado('Propuesta según el mapeo', [
            for (final l in (actual['resultado'] as Map)['lineas'] as List)
              lineaPartida(l as Map)
          ]),
          _apartado('Sin correspondencia', [
            for (final l in (actual['resultado'] as Map)['excepciones'] as List)
              lineaPartida(l as Map)
          ]),
          if (anterior != null) ...[
            _apartado('Cambios en lo declarado',
                cambiosDePartidas(anterior['declaradas'], actual['declaradas'])),
            _apartado(
                'Cambios en la propuesta',
                cambiosDePartidas((anterior['resultado'] as Map)['lineas'],
                    (actual['resultado'] as Map)['lineas'])),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              expandedAlignment: Alignment.centerLeft,
              title: const Text('Versiones anteriores'),
              children: [
                for (final v in versiones.skip(1))
                  _apartado(_cabecera(v), [
                    for (final l in v['declaradas'] as List)
                      lineaPartida(l as Map)
                  ]),
              ],
            ),
          ],
        ],
      ],
    ]);
  }
}
