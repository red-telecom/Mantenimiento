import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/partida_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/budget_export_io.dart'
    if (dart.library.html) '../../utils/budget_export_web.dart' as descarga;
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';

String _vigencia(Fila v) => [
      'Versión ${v['numero']}',
      v['publicada_en'] == null ? 'En preparación' : 'Publicada',
      v['vigente_hasta'] == null
          ? 'desde el ${fechaCorta(DateTime.parse(v['vigente_desde'] as String))}'
          : 'del ${fechaCorta(DateTime.parse(v['vigente_desde'] as String))} al ${fechaCorta(DateTime.parse(v['vigente_hasta'] as String))}',
    ].join(' · ');

/// Catálogos de partidas y equivalencias entre el de la contrata y el de destino.
class PartidasScreen extends StatefulWidget {
  const PartidasScreen({super.key});

  @override
  State<PartidasScreen> createState() => _PartidasScreenState();
}

class _PartidasScreenState extends State<PartidasScreen> {
  PartidaService? _servicio;
  late final bool _escribe;
  late Catalogos _datos;
  Object? _error;
  List<Fila>? _catalogos;
  List<Fila> _equivalencias = const [];
  String? _origen, _destino;

  @override
  void initState() {
    super.initState();
    final acceso = context.read<AuthProvider>();
    _escribe = acceso.effectivePermissions.hasModuleAccess('budget', 'write');
    final empresa = acceso.appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = PartidaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final s = _servicio!;
      final (d, c, e) = await (
        IncidenciaService(s.empresa).catalogos(),
        s.catalogos(),
        s.equivalencias(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _datos = d;
        _catalogos = c;
        _equivalencias = e;
        _origen ??= _de('origen').keys.nonNulls.firstOrNull;
        _destino ??= _de('destino').keys.nonNulls.firstOrNull;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Map<String?, String> _de(String lado) => {
        for (final c in _catalogos!)
          if (c['lado'] == lado) c['id'] as String: c['nombre'] as String,
      };

  Future<bool> _hacer(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: _cargar);

  /// Pide desde cuándo vale una versión nueva.
  Future<void> _nueva(Future<void> Function(String desde) crear) async {
    final hoy = DateTime.now();
    final desde = await showDatePicker(
        context: context,
        helpText: 'Vigente desde',
        initialDate: hoy,
        firstDate: DateTime(hoy.year - 10),
        lastDate: DateTime(hoy.year + 10));
    if (desde == null || !mounted) return;
    await _hacer(() => crear(fechaIso(desde)), 'crear la versión');
  }

  // Catálogos ---------------------------------------------------------------------

  Future<void> _nuevoCatalogo() async {
    final nombre = TextEditingController();
    var lado = 'origen';
    String? contrata;
    await mostrarFormulario(
      context,
      icono: Icons.playlist_add,
      titulo: 'Catálogo',
      boton: 'Crear',
      campos: (_, refrescar) => [
        StackedField(label: 'Nombre', child: TextField(controller: nombre)),
        desplegable(
            'Se usa como',
            lado,
            const {
              'origen': 'Origen: lo que declara la contrata',
              'destino': 'Destino: lo que se entrega',
            },
            (v) => refrescar(() => lado = v!)),
        if (lado == 'origen')
          desplegable('Contrata', contrata,
              {null: 'Común a todas', ..._datos.contratas},
              (v) => refrescar(() => contrata = v)),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe el nombre.';
        await _servicio!.crearCatalogo(
            nombre.text.trim(), lado, lado == 'origen' ? contrata : null);
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _importar(Fila version) async {
    final elegido = await FilePicker.platform.pickFiles(
        withData: true,
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt']);
    final bytes = elegido?.files.firstOrNull?.bytes;
    if (bytes == null || !mounted) return;
    final avisos = ScaffoldMessenger.of(context);
    final id = version['id'] as String;
    final List<Fila> filas;
    final Fila revision;
    try {
      filas = leerCatalogo(utf8.decode(bytes));
      revision = await _servicio!.importar(id, filas, aplicar: false);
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
    final resultado = hijas(revision, 'filas');
    int cuenta(String r) => resultado.where((f) => f['resultado'] == r).length;
    final errores = resultado.where((f) => f['resultado'] == 'error').toList();
    final ausentes = (revision['ausentes'] as List).cast<String>();
    final aplicar = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Revisar la carga'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Nuevas: ${cuenta('nueva')} · Con cambios: ${cuenta('cambia')} · Iguales: ${cuenta('igual')} · Con errores: ${errores.length}'),
                  if (errores.isNotEmpty)
                    const Text(
                        'Corrige las filas con errores: no se carga nada mientras quede alguna.'),
                  for (final f in errores.take(100))
                    Text('Fila ${f['fila']}: ${f['motivo']}'),
                  if (ausentes.isNotEmpty)
                    Text(
                        'No vienen en el fichero y se conservan (${ausentes.length}): ${ausentes.take(20).join(', ')}${ausentes.length > 20 ? '…' : ''}'),
                ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: errores.isNotEmpty ||
                      cuenta('nueva') + cuenta('cambia') == 0
                  ? null
                  : () => Navigator.pop(c, true),
              child: const Text('Cargar')),
        ],
      ),
    );
    if (aplicar != true || !mounted) return;
    await _hacer(
        () => _servicio!.importar(id, filas, aplicar: true), 'cargar el catálogo');
  }

  Future<void> _ver(Fila catalogo, Fila version) async {
    List<Fila>? partidas;
    await aplicarCambio(context, () async {
      partidas = await _servicio!.partidas(version['id'] as String);
    }, 'leer las partidas', luego: () async {});
    if (partidas == null || !mounted) return;
    var busca = '';
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, refrescar) {
        final visibles = [
          for (final p in partidas!)
            if ('${p['codigo']} ${p['descripcion']}'.toLowerCase().contains(busca))
              p
        ];
        return AlertDialog(
          title: Text('${catalogo['nombre']} · versión ${version['numero']}'),
          content: SizedBox(
            width: 640,
            height: 520,
            child: Column(children: [
              TextField(
                  decoration: const InputDecoration(
                      labelText: 'Buscar', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => refrescar(() => busca = v.toLowerCase())),
              Expanded(
                child: ListView.builder(
                  itemCount: visibles.length,
                  itemBuilder: (_, i) {
                    final p = visibles[i];
                    return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${p['codigo']} · ${p['descripcion']}'),
                        subtitle: Text([
                          'Unidad: ${p['unidad']}',
                          p['precio'] == null
                              ? 'Sin precio'
                              : '${numeroTexto(p['precio'] as num)} € por unidad',
                        ].join(' · ')));
                  },
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => aplicarCambio(
                    c,
                    () => descarga.exportCsv(
                        escribirCatalogo(partidas!),
                        'partidas-v${version['numero']}.csv',
                        'Catálogo de partidas'),
                    'exportar el catálogo',
                    luego: () async {}),
                child: const Text('Exportar')),
            FilledButton(
                onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
          ],
        );
      }),
    );
  }

  Widget _catalogo(Fila c) {
    final versiones = hijas(c, 'partida_versiones');
    final enCurso = versiones.any((v) => v['publicada_en'] == null);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c['nombre'] as String,
              style: Theme.of(context).textTheme.titleMedium),
          Text([
            c['lado'] == 'origen' ? 'Origen' : 'Destino',
            if (c['vendor_id'] != null)
              _datos.contratas[c['vendor_id']] ?? 'Contrata no disponible',
          ].join(' · ')),
          const SizedBox(height: 8),
          if (versiones.isEmpty) const Text('Todavía no tiene partidas.'),
          for (final v in versiones) ...[
            Text(
                '${_vigencia(v)} · Partidas: ${hijas(v, 'partidas').firstOrNull?['count'] ?? 0}'),
            Wrap(children: [
              TextButton(
                  onPressed: () => _ver(c, v), child: const Text('Ver')),
              if (_escribe && v['publicada_en'] == null) ...[
                TextButton(
                    onPressed: () => _importar(v),
                    child: const Text('Cargar CSV')),
                TextButton(
                    onPressed: () => _hacer(
                        () => _servicio!.publicar(v['id'] as String),
                        'publicar el catálogo'),
                    child: const Text('Publicar')),
                TextButton(
                    onPressed: () => _descartar('partida_versiones', v),
                    child: const Text('Descartar')),
              ],
            ]),
          ],
          if (_escribe && !enCurso)
            OutlinedButton(
                onPressed: () => _nueva((d) =>
                    _servicio!.nuevaVersion(c['id'] as String, d)),
                child: const Text('Preparar versión')),
        ]),
      ),
    );
  }

  Future<void> _descartar(String tabla, Fila v) async {
    if (await confirmarBorrado(context, 'la versión ${v['numero']}')) {
      await _hacer(() => _servicio!.descartar(tabla, v['id'] as String),
          'descartar la versión');
    }
  }

  Widget _pestanaCatalogos() => ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
        children: [
          const Text(
              'El fichero CSV lleva las columnas codigo, descripcion, unidad y precio. El precio puede quedar vacío.'),
          if (_escribe)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo catálogo'),
                    onPressed: _nuevoCatalogo),
              ),
            ),
          if (_catalogos!.isEmpty) const Text('No hay catálogos.'),
          for (final c in _catalogos!) _catalogo(c),
        ],
      );

  // Equivalencias -----------------------------------------------------------------

  Future<void> _editarRegla(Fila version, Fila? regla) async {
    final reglas = hijas(version, 'equivalencia_reglas');
    final orden = TextEditingController(
        text:
            '${regla?['orden'] ?? reglas.fold(0, (m, r) => (r['orden'] as int) > m ? r['orden'] as int : m) + 1}');
    final origen = TextEditingController(
        text: regla == null ? null : escribirLado(regla['origen']));
    final destino = TextEditingController(
        text: regla == null ? null : escribirLado(regla['destino']));
    String? texto(String clave) => regla?[clave] == null
        ? null
        : numeroTexto(regla![clave] as num);
    final minimo = TextEditingController(text: texto('minimo'));
    final maximo = TextEditingController(text: texto('maximo'));
    final nota = TextEditingController(text: regla?['nota'] as String?);
    var enteros = regla?['enteros'] as bool? ?? false;
    var tipo = regla?['tipo_id'] as String?, zona = regla?['zona_id'] as String?;
    await mostrarFormulario(
      context,
      icono: Icons.compare_arrows,
      titulo: 'Regla',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        const Text(
            'Una partida por línea: código y cantidad. Por ejemplo, ABC;1,5. Las reglas se aplican en orden y lo que sobra pasa a la siguiente.'),
        StackedField(
            label: 'Orden',
            child: TextField(
                controller: orden, keyboardType: TextInputType.number)),
        StackedField(
            label: 'Por cada conjunto de origen',
            child: TextField(controller: origen, minLines: 2, maxLines: 8)),
        StackedField(
            label: 'Se entrega',
            child: TextField(controller: destino, minLines: 2, maxLines: 8)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Solo conjuntos completos'),
            value: enteros,
            onChanged: (v) => refrescar(() => enteros = v)),
        desplegable('Solo en la infraestructura', tipo,
            opcionesArbol(_datos.tipos, 'Cualquiera'),
            (v) => refrescar(() => tipo = v)),
        desplegable('Solo en la zona', zona,
            opcionesArbol(_datos.zonas, 'Cualquiera'),
            (v) => refrescar(() => zona = v)),
        StackedField(
            label: 'Mínimo de conjuntos', child: TextField(controller: minimo)),
        StackedField(
            label: 'Máximo de conjuntos', child: TextField(controller: maximo)),
        StackedField(label: 'Nota', child: TextField(controller: nota)),
      ],
      enviar: () async {
        final n = int.tryParse(orden.text.trim());
        if (n == null || n < 1) return 'El orden es un número a partir de 1.';
        final topes = <String, num?>{};
        for (final (clave, campo) in [('minimo', minimo), ('maximo', maximo)]) {
          final t = campo.text.trim();
          topes[clave] = t.isEmpty ? null : numero(t);
          if (t.isNotEmpty && (topes[clave] ?? 0) <= 0) {
            return 'El mínimo y el máximo son números mayores que cero.';
          }
        }
        final List<Fila> o, d;
        try {
          o = leerLado(origen.text);
          d = leerLado(destino.text);
        } on FormatException catch (e) {
          return e.message;
        }
        if (o.isEmpty || d.isEmpty) return 'Faltan partidas en algún lado.';
        await _servicio!.guardarRegla(regla?['id'] as String?, {
          'equivalencia_id': version['id'],
          'orden': n,
          'origen': o,
          'destino': d,
          'enteros': enteros,
          'tipo_id': tipo,
          'zona_id': zona,
          ...topes,
          'nota': oNulo(nota),
        });
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _probar(Fila version) async {
    final lineas = TextEditingController(text: 'codigo;unidad;cantidad\n');
    final desde = DateTime.parse(version['vigente_desde'] as String);
    var fecha = desde.isAfter(DateTime.now()) || version['vigente_hasta'] != null
        ? desde
        : DateTime.now();
    String? tipo, zona;
    Fila? resultado;
    await mostrarFormulario(
      context,
      icono: Icons.science_outlined,
      titulo: 'Probar la versión ${version['numero']}',
      boton: 'Calcular',
      campos: (c, refrescar) => [
        const Text('No guarda nada: enseña qué saldría de estas líneas.'),
        StackedField(
            label: 'Líneas',
            child: TextField(controller: lineas, minLines: 4, maxLines: 10)),
        botonFecha(c, 'Fecha del trabajo', fecha,
            (f) => refrescar(() => fecha = f)),
        desplegable('Infraestructura', tipo,
            opcionesArbol(_datos.tipos, 'Sin indicar'),
            (v) => refrescar(() => tipo = v)),
        desplegable('Zona', zona, opcionesArbol(_datos.zonas, 'Sin indicar'),
            (v) => refrescar(() => zona = v)),
      ],
      enviar: () async {
        try {
          resultado = await _servicio!.aplicar(version['id'] as String,
              leerLineas(lineas.text), fechaIso(fecha), tipo, zona);
          return null;
        } on FormatException catch (e) {
          return e.message;
        }
      },
      luego: () async {},
    );
    final r = resultado;
    if (r == null || !mounted) return;
    final titulos = Theme.of(context).textTheme.titleSmall;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Resultado'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Partidas de destino', style: titulos),
                  if (hijas(r, 'lineas').isEmpty) const Text('Ninguna.'),
                  for (final l in hijas(r, 'lineas'))
                    Text(
                        '${l['codigo']} · ${l['descripcion']}: ${numeroTexto(l['cantidad'] as num)} ${l['unidad']} (regla ${l['regla']}, líneas ${{
                      for (final o in hijas(l, 'origen')) o['linea']
                    }.join(', ')})'),
                  const SizedBox(height: 16),
                  Text('Por revisar', style: titulos),
                  if (hijas(r, 'excepciones').isEmpty) const Text('Nada.'),
                  for (final x in hijas(r, 'excepciones'))
                    Text([
                      if (x['linea'] != null) 'Línea ${x['linea']}',
                      '${x['codigo']}',
                      if (x['cantidad'] != null)
                        numeroTexto(x['cantidad'] as num),
                      motivosExcepcion[x['motivo']] ?? 'Sin clasificar',
                      if (x['esperada'] != null) 'se esperaba ${x['esperada']}',
                    ].join(' · ')),
                ]),
          ),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  Widget _version(Fila e) {
    final editable = _escribe && e['publicada_en'] == null;
    final reglas = [...hijas(e, 'equivalencia_reglas')]
      ..sort((a, b) => (a['orden'] as int).compareTo(b['orden'] as int));
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: e == _equivalenciasVisibles().firstOrNull,
        title: Text(_vigencia(e)),
        subtitle: Text('Reglas: ${reglas.length}'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                icon: const Icon(Icons.science_outlined),
                label: const Text('Probar'),
                onPressed: () => _probar(e)),
            if (editable) ...[
              OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Añadir regla'),
                  onPressed: () => _editarRegla(e, null)),
              FilledButton(
                  onPressed: () => _hacer(
                      () => _servicio!.publicarEquivalencia(e['id'] as String),
                      'publicar las reglas'),
                  child: const Text('Publicar')),
              TextButton(
                  onPressed: () => _descartar('equivalencias', e),
                  child: const Text('Descartar')),
            ],
          ]),
          for (final r in reglas)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Text('${r['orden']}'),
              title: Text(
                  '${escribirLado(r['origen'], entre: ' + ')} → ${escribirLado(r['destino'], entre: ' + ')}'),
              subtitle: Text([
                if (r['enteros'] == true) 'Solo conjuntos completos',
                if (r['tipo_id'] != null) nombreDe(_datos.tipos, r['tipo_id']),
                if (r['zona_id'] != null) nombreDe(_datos.zonas, r['zona_id']),
                if (r['minimo'] != null)
                  'Mínimo ${numeroTexto(r['minimo'] as num)}',
                if (r['maximo'] != null)
                  'Máximo ${numeroTexto(r['maximo'] as num)}',
                if (r['nota'] != null) r['nota'],
              ].join(' · ')),
              trailing: editable
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          tooltip: 'Editar la regla',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _editarRegla(e, r)),
                      IconButton(
                          tooltip: 'Eliminar la regla',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _hacer(
                              () => _servicio!.descartar(
                                  'equivalencia_reglas', r['id'] as String),
                              'eliminar la regla')),
                    ])
                  : null,
            ),
        ],
      ),
    );
  }

  List<Fila> _equivalenciasVisibles() => [
        for (final e in _equivalencias)
          if (e['origen_id'] == _origen && e['destino_id'] == _destino) e
      ];

  Widget _pestanaEquivalencias() {
    final versiones = _equivalenciasVisibles();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(
              width: 280,
              child: desplegable('De', _origen,
                  {if (_origen == null) null: 'Sin catálogos', ..._de('origen')},
                  (v) => setState(() => _origen = v))),
          SizedBox(
              width: 280,
              child: desplegable('A', _destino,
                  {if (_destino == null) null: 'Sin catálogos', ..._de('destino')},
                  (v) => setState(() => _destino = v))),
        ]),
        const SizedBox(height: 12),
        if (_origen == null || _destino == null)
          const Text(
              'Crea antes un catálogo de origen y otro de destino.')
        else if (_escribe && !versiones.any((e) => e['publicada_en'] == null))
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilledButton.tonal(
                  onPressed: () => _nueva((d) =>
                      _servicio!.nuevaEquivalencia(_origen!, _destino!, d)),
                  child: const Text('Preparar versión')),
            ),
          ),
        for (final e in versiones) _version(e),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Partidas'),
            actions: [
              IconButton(
                  tooltip: 'Actualizar',
                  icon: const Icon(Icons.refresh),
                  onPressed: _servicio == null ? null : _cargar),
            ],
            bottom: const TabBar(
                tabs: [Tab(text: 'Catálogos'), Tab(text: 'Equivalencias')]),
          ),
          body: cuerpoCargado(
            hayEmpresa: _servicio != null,
            error: _error,
            cargado: _catalogos != null,
            accion: 'cargar las partidas',
            reintentar: _cargar,
            cuerpo: () => TabBarView(
                children: [_pestanaCatalogos(), _pestanaEquivalencias()]),
          ),
        ),
      );
}
