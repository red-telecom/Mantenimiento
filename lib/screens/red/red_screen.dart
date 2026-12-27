import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/red_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/budget_export_io.dart'
    if (dart.library.html) '../../utils/budget_export_web.dart' as descarga;
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';
import 'activo_formulario.dart';
import 'mapa_red.dart';

IconData iconoActivo(Object? clase) => switch (clase) {
      'nodo' => Icons.hub_outlined,
      'tramo' => Icons.timeline,
      _ => Icons.settings_input_component_outlined,
    };

/// Inventario de la red: mapa, lista, importación y exportación.
class RedScreen extends StatefulWidget {
  const RedScreen({super.key});

  @override
  State<RedScreen> createState() => _RedScreenState();
}

class _RedScreenState extends State<RedScreen> {
  RedService? _servicio;
  late IncidenciaService _incidencias;
  late ZonaService _tablas;
  Object? _error;
  bool _gestiona = false, _soloIncidencias = false;
  Catalogos? _catalogos;
  Map<String, List<Fila>> _abiertas = {};
  String _busqueda = '';
  String? _tipo, _zona, _estado;
  late final Map<String, Object?> _memoria;

  @override
  void initState() {
    super.initState();
    final persona = context.read<AuthProvider>().appUser;
    final empresa = persona?.currentWorkspaceId;
    _memoria = memoriaDeLista('red', persona?.id, empresa);
    _busqueda = _memoria['busqueda'] as String? ?? '';
    _tipo = _memoria['tipo'] as String?;
    _zona = _memoria['zona'] as String?;
    _estado = _memoria['estado'] as String?;
    _soloIncidencias = _memoria['incidencias'] == true;
    if (empresa != null) {
      _servicio = RedService(empresa);
      _incidencias = IncidenciaService(empresa);
      _tablas = ZonaService(empresa);
      _cargar();
    }
  }

  @override
  void dispose() {
    _memoria.addAll({
      'busqueda': _busqueda,
      'tipo': _tipo,
      'zona': _zona,
      'estado': _estado,
      'incidencias': _soloIncidencias,
    });
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final (g, c, i) = await (
        _incidencias.gestiona(),
        _incidencias.catalogos(),
        _servicio!.incidenciasAbiertas(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _catalogos = c;
        _abiertas = i;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Fila> get _visibles {
    final c = _catalogos!;
    final zonas = _zona == null ? null : zonaYDentro(c.zonas, _zona!);
    return [
      for (final a in c.activos)
        if ((_estado == null
                ? a['estado'] != 'retirado'
                : a['estado'] == _estado) &&
            (_tipo == null || a['tipo_id'] == _tipo) &&
            (zonas == null || zonas.contains(a['zona_id'])) &&
            (!_soloIncidencias || _abiertas.containsKey(a['id'])) &&
            coincide(_busqueda,
                [a['codigo'], a['nombre'], a['ubicacion'], a['notas']]))
          a
    ];
  }

  Future<void> _editar([Fila? a]) => editarActivo(context,
      tablas: _tablas, catalogos: _catalogos!, luego: _cargar, a: a);

  Future<void> _borrar(Fila a) async {
    if (!await confirmarBorrado(context, a['nombre'] as String) || !mounted) {
      return;
    }
    await aplicarCambio(
        context,
        () => _tablas.borrar('activos_red', a['id'] as String),
        'eliminar la infraestructura',
        luego: _cargar);
  }

  String _descripcion(Fila a) => [
        clasesActivo[a['clase']],
        nombreDe(_catalogos!.tipos, a['tipo_id']),
        if (a['zona_id'] != null) nombreDe(_catalogos!.zonas, a['zona_id']),
        estadosActivo[a['estado']],
        if (a['cabecera'] == true) 'Cabecera',
      ].join(' · ');

  // Ficha -----------------------------------------------------------------------

  Future<void> _ficha(Fila a) {
    final afecta = _servicio!.afectacion(a['id'] as String);
    final porId = {for (final x in _catalogos!.activos) x['id']: x};
    final hayCabecera = _catalogos!.activos.any((x) => x['cabecera'] == true);
    String codigo(Object? id) => porId[id]?['codigo'] as String? ?? 'Sin indicar';
    return showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${a['codigo']} · ${a['nombre']}'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_descripcion(a)),
                if (a['clase'] == 'tramo')
                  Text('Entre ${codigo(a['origen_id'])} y ${codigo(a['destino_id'])}'),
                if (a['superior_id'] != null)
                  Text('Situado en ${codigo(a['superior_id'])}'),
                if (a['ubicacion'] != null) Text(a['ubicacion'] as String),
                if (a['latitud'] != null)
                  SelectableText('${a['latitud']}, ${a['longitud']}'),
                if (a['precision_m'] != null)
                  Text('Posición con un margen de ${a['precision_m']} m'),
                for (final c in atributosDe(_catalogos!.tipos, a['tipo_id']))
                  if ((a['atributos'] as Map?)?[c['clave']] case final Object v)
                    Text('${c['texto']}: ${textoRespuesta(c, v)}'),
                if (a['notas'] != null) Text(a['notas'] as String),
                for (final i in _abiertas[a['id']] ?? const <Fila>[])
                  TextButton.icon(
                    icon: const Icon(Icons.report_problem_outlined,
                        color: AppColors.error),
                    label: Text('${i['numero']} · ${i['titulo']}'),
                    onPressed: () {
                      Navigator.pop(c);
                      context.go('/incidents/${i['id']}');
                    },
                  ),
                const SizedBox(height: 16),
                const Text('Si falla',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                FutureBuilder(
                  future: afecta,
                  builder: (_, r) {
                    if (r.hasError) {
                      return Text(mensajeDeRechazo(
                          r.error!, 'calcular la afectación'));
                    }
                    if (!r.hasData) return const LinearProgressIndicator();
                    if (!hayCabecera) {
                      return const Text(
                          'No se puede calcular: marca antes qué nodos son cabecera.');
                    }
                    final codigos = [for (final id in r.data!) codigo(id)]
                      ..sort();
                    return Text(codigos.isEmpty
                        ? 'Nada de lo registrado se queda sin camino hasta una cabecera.'
                        : 'Se quedan sin camino hasta una cabecera (${codigos.length}): ${codigos.take(40).join(', ')}${codigos.length > 40 ? '…' : ''}');
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (_gestiona) ...[
            TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  _borrar(a);
                },
                child: const Text('Eliminar')),
            TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  _editar(a);
                },
                child: const Text('Editar')),
          ],
          FilledButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  // Importar y exportar ---------------------------------------------------------

  Future<void> _exportar(bool geo) {
    final c = _catalogos!;
    final filas = filasDeRed(_visibles, c.activos, c.zonas, c.tipos);
    final nombre = 'red-${fechaIso(DateTime.now())}.${geo ? 'geojson' : 'csv'}';
    return aplicarCambio(
        context,
        () => descarga.exportCsv(
            geo ? escribirGeoJsonRed(filas) : escribirCsvRed(filas),
            nombre,
            'Inventario de red'),
        'exportar el inventario',
        luego: () async {});
  }

  Future<void> _importar() async {
    final elegido = await FilePicker.platform.pickFiles(
        withData: true,
        type: FileType.custom,
        allowedExtensions: const ['csv', 'geojson', 'json']);
    final fichero = elegido?.files.firstOrNull;
    if (fichero?.bytes == null || !mounted) return;
    final avisos = ScaffoldMessenger.of(context);
    final List<Fila> filas, resultado;
    try {
      final texto = utf8.decode(fichero!.bytes!);
      filas = fichero.name.toLowerCase().endsWith('.csv')
          ? leerCsvRed(texto)
          : leerGeoJsonRed(texto);
      resultado = await _servicio!.importar(filas, aplicar: false);
    } on FormatException catch (e) {
      avisos.showSnackBar(SnackBar(
          content: Text(e.source == null
              ? e.message
              : 'El fichero no está en UTF-8. Guárdalo como «CSV UTF-8».')));
      return;
    } catch (e) {
      avisos.showSnackBar(
          SnackBar(content: Text(mensajeDeRechazo(e, 'leer el fichero'))));
      return;
    }
    if (!mounted) return;
    int cuenta(String accion) =>
        resultado.where((r) => r['accion'] == accion).length;
    final errores = cuenta('error');
    final conMensaje = [
      for (final r in resultado)
        if (r['mensaje'] != null) r
    ];
    final aplicar = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Revisar la importación'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nuevos: ${cuenta('nuevo')} · Con cambios: ${cuenta('cambia')}'
                  ' · Iguales: ${cuenta('igual')} · Con errores: $errores'),
              const SizedBox(height: 8),
              Text(errores > 0
                  ? 'Corrige las filas con errores: no se importa nada mientras quede alguna.'
                  : 'No se elimina ningún activo, y una celda vacía conserva el dato que había.'),
              if (conMensaje.isNotEmpty)
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    for (final r in conMensaje.take(100))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: r['accion'] == 'error'
                            ? const Icon(Icons.error_outline,
                                color: AppColors.error)
                            : const Icon(Icons.info_outline),
                        title: Text(
                            'Fila ${r['linea']}${r['codigo'] == null ? '' : ' · ${r['codigo']}'}'),
                        subtitle: Text(r['mensaje'] as String),
                      ),
                    if (conMensaje.length > 100)
                      Text('Y ${conMensaje.length - 100} más.'),
                  ]),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: errores > 0 || cuenta('nuevo') + cuenta('cambia') == 0
                  ? null
                  : () => Navigator.pop(c, true),
              child: const Text('Importar')),
        ],
      ),
    );
    if (aplicar != true || !mounted) return;
    await aplicarCambio(context, () async {
      final r = await _servicio!.importar(filas, aplicar: true);
      final malas = r.where((x) => x['accion'] == 'error').length;
      avisos.showSnackBar(SnackBar(
          content: Text(malas > 0
              ? 'Los datos han cambiado desde la revisión y no se ha importado nada. Vuelve a intentarlo.'
              : 'Inventario importado.')));
    }, 'importar el inventario', luego: _cargar);
  }

  // Pantalla ----------------------------------------------------------------------

  Widget _filtro(String etiqueta, String? valor, Map<String?, String> opciones,
          ValueChanged<String?> alCambiar) =>
      SizedBox(
          width: 200,
          child: desplegable(etiqueta, valor, opciones,
              (v) => setState(() => alCambiar(v))));

  List<Widget> _filtros() => [
        SizedBox(
          width: 240,
          child: TextFormField(
            initialValue: _busqueda,
            decoration: const InputDecoration(
                labelText: 'Buscar', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _busqueda = v),
          ),
        ),
        _filtro('Tipo', _tipo, opcionesArbol(_catalogos!.tipos, 'Todos'),
            (v) => _tipo = v),
        _filtro('Zona', _zona, opcionesArbol(_catalogos!.zonas, 'Todas'),
            (v) => _zona = v),
        _filtro('Estado', _estado,
            {null: 'Todos menos retirados', ...estadosActivo}, (v) => _estado = v),
        FilterChip(
            label: const Text('Con incidencias'),
            selected: _soloIncidencias,
            onSelected: (v) => setState(() => _soloIncidencias = v)),
      ];

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Red'),
            actions: [
              IconButton(
                  tooltip: 'Actualizar',
                  icon: const Icon(Icons.refresh),
                  onPressed: _servicio == null ? null : _cargar),
              if (_catalogos != null)
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Más opciones',
                  onSelected: (accion) => accion(),
                  itemBuilder: (_) => [
                    if (_gestiona)
                      PopupMenuItem(
                          value: _importar,
                          child: const Text('Importar CSV o GeoJSON')),
                    PopupMenuItem(
                        value: () => _exportar(false),
                        child: const Text('Exportar CSV')),
                    PopupMenuItem(
                        value: () => _exportar(true),
                        child: const Text('Exportar GeoJSON')),
                  ],
                ),
            ],
            bottom: const TabBar(
                tabs: [Tab(text: 'Mapa'), Tab(text: 'Inventario')]),
          ),
          body: cuerpoCargado(
            hayEmpresa: _servicio != null,
            error: _error,
            cargado: _catalogos != null,
            accion: 'cargar la red',
            reintentar: _cargar,
            cuerpo: () {
              final visibles = _visibles;
              return TabBarView(
                // Arrastrar mueve el mapa, no cambia de pestaña.
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  MapaRed(
                    activos: visibles,
                    todos: _catalogos!.activos,
                    conIncidencia: _abiertas.keys.toSet(),
                    filtros: _filtros(),
                    alElegir: _ficha,
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: visibles.isEmpty ? 2 : visibles.length + 1,
                    itemBuilder: (_, n) {
                      if (n == 0) {
                        return Padding(
                          padding: const EdgeInsets.all(16),
                          child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.end,
                              children: [
                                if (_gestiona)
                                  FilledButton.icon(
                                      icon: const Icon(Icons.add),
                                      label: const Text('Infraestructura'),
                                      onPressed: _editar),
                                ..._filtros(),
                              ]),
                        );
                      }
                      if (visibles.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                              _catalogos!.activos.isEmpty
                                  ? 'Todavía no hay infraestructura dada de alta. Puedes crearla o importarla: exporta para obtener la plantilla.'
                                  : 'Nada coincide con los filtros.',
                              textAlign: TextAlign.center),
                        );
                      }
                      final a = visibles[n - 1];
                      final abiertas = _abiertas[a['id']]?.length ?? 0;
                      return ListTile(
                        leading: Icon(iconoActivo(a['clase'])),
                        title: Text('${a['codigo']} · ${a['nombre']}'),
                        subtitle: Text([
                          _descripcion(a),
                          if (abiertas > 0) 'Incidencias abiertas: $abiertas',
                        ].join(' · ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _ficha(a),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ),
      );
}
