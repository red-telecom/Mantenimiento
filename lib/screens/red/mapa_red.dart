import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';

import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/red_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';

const _colores = {
  'previsto': AppColors.info,
  'en_servicio': AppColors.successDark,
  'fuera_de_servicio': AppColors.error,
  'retirado': AppColors.textTertiary,
};

/// Los elementos se dibujan solo de cerca: a escala de provincia taparían la red.
const _zoomElementos = 13.0;

class MapaRed extends StatefulWidget {
  const MapaRed({
    super.key,
    required this.activos,
    required this.todos,
    required this.conIncidencia,
    required this.filtros,
    required this.alElegir,
  });

  final List<Fila> activos, todos;
  final Set<String> conIncidencia;
  final List<Widget> filtros;
  final ValueChanged<Fila> alElegir;

  @override
  State<MapaRed> createState() => _MapaRedState();
}

class _MapaRedState extends State<MapaRed> {
  final _toque = ValueNotifier<LayerHitResult<Fila>?>(null);

  // Apagado de entrada: el mapa de fondo pide imágenes a un servidor externo y revela qué zona se mira.
  bool _fondo = false;

  @override
  void dispose() {
    _toque.dispose();
    super.dispose();
  }

  void _elegir() {
    final a = _toque.value?.hitValues.firstOrNull;
    if (a != null) widget.alElegir(a);
  }

  Widget _leyenda(Color color, String texto, {bool aro = false}) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: aro ? null : color,
              border: aro ? Border.all(color: color, width: 3) : null),
        ),
        const SizedBox(width: 4),
        Text(texto),
      ]);

  @override
  Widget build(BuildContext context) {
    final porId = {for (final a in widget.todos) a['id']: a};
    final dibujo = <({Fila a, List<LatLng> puntos})>[];
    for (final a in widget.activos) {
      final puntos = [for (final p in puntosDe(a, porId)) LatLng(p[0], p[1])];
      if (puntos.isNotEmpty) dibujo.add((a: a, puntos: puntos));
    }
    final sinSitio = widget.activos.length - dibujo.length;
    final puntos = [for (final d in dibujo) ...d.puntos];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final f in widget.filtros)
                  Padding(padding: const EdgeInsets.only(right: 8), child: f),
                FilterChip(
                    label: const Text('Mapa de fondo'),
                    tooltip:
                        'Pide las imágenes al Instituto Geográfico Nacional, que recibe la zona que se está viendo',
                    selected: _fondo,
                    onSelected: (v) => setState(() => _fondo = v)),
              ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Wrap(spacing: 16, runSpacing: 4, children: [
          for (final e in estadosActivo.entries)
            _leyenda(_colores[e.key]!, e.value),
          _leyenda(AppColors.warning, 'Con incidencia abierta', aro: true),
          const Text('Línea discontinua: sin trazado real'),
          if (sinSitio > 0) Text('Sin posición: $sinSitio'),
        ]),
      ),
      Expanded(
        child: dibujo.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                      sinSitio == 0
                          ? 'No hay infraestructura que mostrar.'
                          : 'Nada de lo filtrado tiene posición. Escribe sus coordenadas en Inventario.',
                      textAlign: TextAlign.center),
                ),
              )
            : Semantics(
                label:
                    'Mapa de la red con ${dibujo.length} activos. La pestaña Inventario ofrece los mismos datos en una lista.',
                child: FlutterMap(
                  options: MapOptions(
                    initialCameraFit: CameraFit.coordinates(
                        coordinates: puntos,
                        padding: const EdgeInsets.all(48),
                        maxZoom: 16),
                    minZoom: 4,
                    maxZoom: 19,
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceContainerLow,
                    interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                  ),
                  children: [
                    if (_fondo)
                      TileLayer(
                        urlTemplate:
                            'https://tms-ign-base.idee.es/1.0.0/IGNBaseTodo/{z}/{x}/{y}.jpeg',
                        tms: true,
                        maxNativeZoom: 17,
                        tileProvider: CancellableNetworkTileProvider(),
                        userAgentPackageName: 'es.mantenimientored.app',
                      ),
                    Builder(builder: (c) {
                      final cerca = MapCamera.of(c).zoom >= _zoomElementos;
                      final lineas = <Polyline<Fila>>[];
                      final circulos = <CircleMarker<Fila>>[];
                      for (final d in dibujo) {
                        final color =
                            _colores[d.a['estado']] ?? AppColors.textTertiary;
                        final alerta = widget.conIncidencia.contains(d.a['id']);
                        if (d.puntos.length > 1) {
                          lineas.add(Polyline(
                            points: d.puntos,
                            strokeWidth: 4,
                            color: color,
                            borderStrokeWidth: alerta ? 4 : 0,
                            borderColor: AppColors.warning,
                            // Sin trazado real, la línea es solo la unión de los extremos.
                            pattern: d.a['trazado'] == null
                                ? StrokePattern.dashed(segments: const [10, 8])
                                : const StrokePattern.solid(),
                            hitValue: d.a,
                          ));
                        } else if (d.a['clase'] == 'nodo' || cerca || alerta) {
                          circulos.add(CircleMarker(
                            point: d.puntos.single,
                            radius: d.a['cabecera'] == true
                                ? 11
                                : d.a['clase'] == 'nodo'
                                    ? 8
                                    : 5,
                            color: color,
                            borderColor:
                                alerta ? AppColors.warning : Colors.white,
                            borderStrokeWidth: alerta ? 4 : 1.5,
                            hitValue: d.a,
                          ));
                        }
                      }
                      return MouseRegion(
                        hitTestBehavior: HitTestBehavior.deferToChild,
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _elegir,
                          child: Stack(children: [
                            PolylineLayer(
                                polylines: lineas, hitNotifier: _toque),
                            CircleLayer(circles: circulos, hitNotifier: _toque),
                          ]),
                        ),
                      );
                    }),
                    if (_fondo)
                      const SimpleAttributionWidget(
                          source: Text('CC BY 4.0 Instituto Geográfico Nacional')),
                  ],
                ),
              ),
      ),
    ]);
  }
}
