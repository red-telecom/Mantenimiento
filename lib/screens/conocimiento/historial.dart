import 'package:csv/csv.dart';
import 'package:flutter/material.dart';

import '../../services/supabase/conocimiento_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/red_service.dart' show sinFormula;
import '../../services/supabase/zona_service.dart';
import '../../utils/budget_export_io.dart'
    if (dart.library.html) '../../utils/budget_export_web.dart' as descarga;
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';
import 'respuesta.dart';

/// Consultas hechas, con lo que se citó y las instrucciones que estaban en vigor.
/// La base entrega a cada persona las suyas, y todas a quien mantiene el conocimiento.
class Historial extends StatefulWidget {
  const Historial({
    super.key,
    required this.servicio,
    required this.catalogos,
    required this.versiones,
    required this.todas,
    required this.instrucciones,
  });

  final ConocimientoService servicio;
  final Catalogos catalogos;
  final List<Fila> versiones;
  final bool todas, instrucciones;

  @override
  State<Historial> createState() => _HistorialState();
}

class _HistorialState extends State<Historial>
    with AutomaticKeepAliveClientMixin {
  Object? _error;
  List<Fila>? _consultas;
  String? _persona, _resultado;
  bool _hayMas = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar({bool siguientes = false}) async {
    final persona = _persona, resultado = _resultado;
    final antes = siguientes ? _consultas! : const <Fila>[];
    try {
      final r = await widget.servicio.consultas(
          persona: persona, resultado: resultado, desde: antes.length);
      if (!mounted || (persona, resultado) != (_persona, _resultado)) return;
      setState(() {
        _error = null;
        _consultas = [...antes, ...r];
        _hayMas = r.length == ConocimientoService.pagina;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String _valoracion(Fila q) => switch (q['util']) {
        true => 'Sirvió',
        false => 'No sirvió',
        _ => 'Sin valorar',
      };

  String _fuentes(Fila q) => switch (hijas(q, 'fuentes').length) {
        0 => 'Sin fuentes',
        1 => '1 fuente',
        final n => '$n fuentes',
      };

  Future<void> _exportar() => aplicarCambio(
      context,
      () => descarga.exportCsv(
          '\uFEFF${const ListToCsvConverter(fieldDelimiter: ';').convert([
                [
                  'Fecha', 'Persona', 'Pregunta', 'Zona', 'Infraestructura',
                  'Fuentes citadas', 'Respuesta de IA', 'Modelo', 'Valoración',
                  'Comentario', //
                ],
                for (final q in _consultas!)
                  [
                    fechaHora(fechaDe(q['created_at'])!),
                    sinFormula(widget.catalogos.personas[q['autor_id']] ?? ''),
                    sinFormula(q['pregunta']),
                    sinFormula(q['zona_id'] == null
                        ? ''
                        : nombreDe(widget.catalogos.zonas, q['zona_id'])),
                    sinFormula(q['tipo_id'] == null
                        ? ''
                        : nombreDe(widget.catalogos.tipos, q['tipo_id'])),
                    sinFormula(hijas(q, 'fuentes').map(cita).join(' | ')),
                    sinFormula(q['respuesta'] ?? ''),
                    sinFormula(q['modelo'] ?? ''),
                    _valoracion(q),
                    sinFormula(q['comentario'] ?? ''),
                  ]
              ])}',
          'consultas-${fechaIso(DateTime.now())}.csv',
          'Consultas técnicas'),
      'exportar las consultas',
      luego: () async {});

  Future<void> _abrir(Fila q) => aplicarCambio(context, () async {
        final citadas = hijas(q, 'fuentes');
        final (textos, instrucciones) = await (
          widget.servicio.textos(
              [for (final f in citadas) f['fragmento'] as String?].nonNulls),
          widget.instrucciones
              ? widget.servicio.instrucciones()
              : Future.value(<Fila>[]),
        ).wait;
        if (!mounted) return;
        final estados = {
          for (final v in widget.versiones) v['id']: v['estado'] as String
        };
        final aplicadas = [
          for (final i in instrucciones)
            if ((q['instrucciones'] as List).contains(i['id'])) i
        ];
        final titulos = Theme.of(context).textTheme.titleSmall;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(q['pregunta'] as String),
            content: SizedBox(
              width: 720,
              child: SingleChildScrollView(
                child: SelectionArea(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text([
                          fechaHora(fechaDe(q['created_at'])!),
                          widget.catalogos.personas[q['autor_id']],
                          if (q['zona_id'] != null)
                            nombreDe(widget.catalogos.zonas, q['zona_id']),
                          if (q['tipo_id'] != null)
                            nombreDe(widget.catalogos.tipos, q['tipo_id']),
                          _valoracion(q),
                          q['comentario'],
                        ].nonNulls.join(' · ')),
                        const SizedBox(height: 16),
                        if (q['respuesta'] != null)
                          RespuestaIa(respuesta: q, fuentes: citadas),
                        if (citadas.isEmpty)
                          const Text(
                              'No había ninguna fuente publicada que tratara esto.'),
                        for (final (i, f) in citadas.indexed) ...[
                          Text('[${i + 1}] ${cita(f)}', style: titulos),
                          Text(
                              [
                                f['clase'] == 'pregunta'
                                    ? 'Pregunta frecuente'
                                    : 'Documento',
                                if (f['cubre'] is num)
                                  'Coincide el ${((f['cubre'] as num) * 100).round()} % de las palabras',
                                switch (estados[f['id']]) {
                                  'publicada' => 'Sigue en uso',
                                  'sustituida' => 'Después se sustituyó',
                                  'retirada' => 'Después se retiró',
                                  _ => 'Ya no está disponible',
                                },
                              ].join(' · '),
                              style: Theme.of(c).textTheme.bodySmall),
                          if (textos[f['fragmento']] case final texto?)
                            Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(texto)),
                          const SizedBox(height: 16),
                        ],
                        if (widget.instrucciones) ...[
                          Text('Instrucciones en vigor', style: titulos),
                          if (aplicadas.isEmpty) const Text('Ninguna.'),
                          for (final i in aplicadas)
                            Text(
                                '${i['tipo_id'] == null ? 'Generales' : nombreDe(widget.catalogos.tipos, i['tipo_id'])}, versión ${i['numero']}'),
                          if (q['reglas'] != null)
                            Text(
                                'Reglas protegidas: ${(q['reglas'] as String).substring(0, 8)}'),
                          if (q['respuesta'] == null)
                            const Text('No se generó texto con IA.'),
                        ],
                      ]),
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Cerrar')),
            ],
          ),
        );
      }, 'abrir la consulta', luego: () async {});

  void _filtrar(VoidCallback cambio) {
    setState(() {
      cambio();
      _consultas = null;
    });
    _cargar();
  }

  Widget _contenido() => listaConAcciones(
      [..._consultas!, if (_hayMas) const {}],
      (q) => q.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton(
                  onPressed: () => _cargar(siguientes: true),
                  child: const Text('Ver anteriores')))
          : ListTile(
              leading: Icon(switch (q['util']) {
                true => Icons.thumb_up_outlined,
                false => Icons.thumb_down_outlined,
                _ => hijas(q, 'fuentes').isEmpty
                    ? Icons.help_outline
                    : Icons.manage_search,
              }),
              title: Text(q['pregunta'] as String,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text([
                fechaHora(fechaDe(q['created_at'])!),
                if (widget.todas) widget.catalogos.personas[q['autor_id']],
                _fuentes(q),
                if (q['respuesta'] != null) 'Con respuesta de IA',
                _valoracion(q),
                if (q['resuelta_con'] != null) 'Convertida en pregunta frecuente',
              ].nonNulls.join(' · ')),
              onTap: () => _abrir(q)),
      'No hay consultas con estos filtros.',
      [
        SizedBox(
            width: 220,
            child: desplegable(
                'Resultado',
                _resultado,
                const {
                  null: 'Todos',
                  'sin_fuentes': 'Sin fuentes',
                  'util': 'Sirvió',
                  'no_util': 'No sirvió',
                  'sin_valorar': 'Sin valorar',
                },
                (v) => _filtrar(() => _resultado = v))),
        if (widget.todas) ...[
          SizedBox(
              width: 260,
              child: desplegable(
                  'Persona',
                  _persona,
                  {null: 'Todas', ...widget.catalogos.personas},
                  (v) => _filtrar(() => _persona = v))),
          OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'),
              onPressed: _consultas!.isEmpty ? null : _exportar),
        ],
      ]);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return cuerpoCargado(
        hayEmpresa: true,
        error: _error,
        cargado: _consultas != null,
        accion: 'cargar las consultas',
        reintentar: _cargar,
        cuerpo: _contenido);
  }
}
