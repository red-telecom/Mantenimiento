import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/zona_service.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/common/form_popup_footer.dart';
import '../../widgets/common/form_popup_scaffold.dart';
import '../../widgets/forms/stacked_field.dart';

/// Configuración de zonas y tipos de infraestructura.
class ZonasScreen extends StatefulWidget {
  const ZonasScreen({super.key});

  @override
  State<ZonasScreen> createState() => _ZonasScreenState();
}

class _ZonasScreenState extends State<ZonasScreen> {
  static final _fecha = DateFormat('dd/MM/yyyy');
  ZonaService? _servicio;
  bool _puedeEditar = false;
  Object? _error;
  List<Fila>? _zonas;
  List<Fila> _tipos = [], _asignaciones = [], _agrupaciones = [];

  @override
  void initState() {
    super.initState();
    final acceso = context.read<AuthProvider>();
    final empresa = acceso.appUser?.currentWorkspaceId;
    _puedeEditar = acceso.effectivePermissions.hasModuleAccess('settings', 'write');
    if (empresa != null) {
      _servicio = ZonaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    try {
      final r = await Future.wait(
          [s.zonas(), s.tipos(), s.asignaciones(), s.agrupaciones()]);
      if (!mounted) return;
      setState(() {
        _error = null;
        _zonas = r[0];
        _tipos = r[1];
        _asignaciones = r[2];
        _agrupaciones = r[3];
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Ejecuta un cambio, recarga y explica el rechazo de la base de datos. Devuelve si se ha guardado.
  Future<bool> _aplicar(Future<void> Function() cambio, String accion) async {
    try {
      await cambio();
      await _cargar();
      return true;
    } catch (e) {
      if (!mounted) return false;
      final texto = switch (e is PostgrestException ? e.code : null) {
        '23505' => 'Ya existe uno con ese nombre.',
        '23503' => 'Está en uso y no se puede eliminar. Puedes desactivarlo.',
        '23P01' => 'Esa infraestructura ya está asignada a la zona en esas fechas.',
        '23514' => 'Las fechas o la relación entre zonas no son válidas.',
        '42501' => 'No tienes permiso para cambiar esta configuración.',
        _ => UserFacingError.uiMessage(e, action: accion),
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
      return false;
    }
  }

  Future<bool> _confirmar(String nombre) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Eliminar'),
          content: Text('¿Eliminar «$nombre»?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Eliminar')),
          ],
        ),
      ) ??
      false;

  /// Alta o edición de una zona o de un tipo: comparten nombre, texto libre y estado.
  Future<void> _editar({
    required String tabla,
    required String titulo,
    Fila? fila,
    Fila fijos = const {},
  }) async {
    final esZona = tabla == 'zonas';
    final estado = esZona ? 'activa' : 'activo';
    final libre = esZona ? 'notas' : 'descripcion';
    final nombre = TextEditingController(text: fila?['nombre'] as String?);
    final codigo = TextEditingController(text: fila?['codigo'] as String?);
    final notas = TextEditingController(text: fila?[libre] as String?);
    var activo = fila?[estado] as bool? ?? true;
    String? vacioANulo(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();

    final datos = await showFormPopup<Fila>(
      context,
      icon: esZona ? Icons.map_outlined : Icons.hub_outlined,
      title: titulo,
      width: 480,
      builder: (contexto, desplazamiento) => StatefulBuilder(
        builder: (contexto, refrescar) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                controller: desplazamiento,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StackedField(
                      label: 'Nombre',
                      child: TextField(controller: nombre, autofocus: true),
                    ),
                    if (esZona) ...[
                      const SizedBox(height: 16),
                      StackedField(
                        label: 'Código (opcional)',
                        child: TextField(controller: codigo),
                      ),
                    ],
                    const SizedBox(height: 16),
                    StackedField(
                      label: esZona ? 'Notas (opcional)' : 'Descripción (opcional)',
                      child: TextField(controller: notas, maxLines: 2),
                    ),
                    if (fila != null)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(esZona ? 'Activa' : 'Activo'),
                        subtitle: const Text(
                            'Al desactivar, deja de ofrecerse y se conserva el histórico.'),
                        value: activo,
                        onChanged: (v) => refrescar(() => activo = v),
                      ),
                  ],
                ),
              ),
            ),
            FormPopupFooter(
              submitLabel: fila == null ? 'Crear' : 'Guardar',
              onSubmit: () {
                if (nombre.text.trim().isEmpty) return;
                Navigator.pop(contexto, <String, dynamic>{
                  ...fijos,
                  'nombre': nombre.text.trim(),
                  if (esZona) 'codigo': vacioANulo(codigo),
                  libre: vacioANulo(notas),
                  estado: activo,
                });
              },
            ),
          ],
        ),
      ),
    );
    if (datos == null) return;
    await _aplicar(
        () => _servicio!.guardar(tabla, datos, id: fila?['id'] as String?),
        'guardar los cambios');
  }

  Future<void> _asignar(Fila zona) async {
    String? tipo;
    var desde = DateTime.now();
    final activos = _tipos.where((t) => t['activo'] == true).toList();
    final datos = await showFormPopup<Fila>(
      context,
      icon: Icons.hub_outlined,
      title: 'Asignar infraestructura a ${zona['nombre']}',
      width: 480,
      builder: (contexto, desplazamiento) => StatefulBuilder(
        builder: (contexto, refrescar) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  StackedField(
                    label: 'Infraestructura',
                    child: DropdownButtonFormField<String>(
                      initialValue: tipo,
                      items: [
                        for (final n in enArbol(activos))
                          DropdownMenuItem(
                            value: n.fila['id'] as String,
                            child: Text(
                                '${'   ' * n.profundidad}${n.fila['nombre']}'),
                          ),
                      ],
                      onChanged: (v) => refrescar(() => tipo = v),
                    ),
                  ),
                  const SizedBox(height: 16),
                  StackedField(
                    label: 'Vigente desde',
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.event_outlined),
                      label: Text(_fecha.format(desde)),
                      onPressed: () async {
                        final f = await _pedirFecha(contexto, desde);
                        if (f != null) refrescar(() => desde = f);
                      },
                    ),
                  ),
                ],
              ),
            ),
            FormPopupFooter(
              submitLabel: 'Asignar',
              onSubmit: tipo == null
                  ? null
                  : () => Navigator.pop(contexto, <String, dynamic>{
                        'zona_id': zona['id'],
                        'tipo_id': tipo,
                        'vigente_desde': _iso(desde),
                      }),
            ),
          ],
        ),
      ),
    );
    if (datos == null) return;
    await _aplicar(() => _servicio!.guardar('zona_infraestructuras', datos),
        'asignar la infraestructura');
  }

  static String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  Future<DateTime?> _pedirFecha(BuildContext c, DateTime inicial) =>
      showDatePicker(
        context: c,
        initialDate: inicial,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );

  Future<void> _finalizar(Fila asignacion) async {
    final hasta = await _pedirFecha(context, DateTime.now());
    if (hasta == null) return;
    await _aplicar(
        () => _servicio!.guardar(
            'zona_infraestructuras', {'vigente_hasta': _iso(hasta)},
            id: asignacion['id'] as String),
        'finalizar la asignación');
  }

  Future<void> _agrupar(Fila operativa) async {
    final elegidas = {
      for (final a in _agrupaciones)
        if (a['operativa_id'] == operativa['id']) a['zona_id'] as String
    };
    await showFormPopup<void>(
      context,
      icon: Icons.account_tree_outlined,
      title: 'Zonas de ${operativa['nombre']}',
      width: 480,
      builder: (contexto, desplazamiento) => StatefulBuilder(
        builder: (contexto, refrescar) => ListView(
          controller: desplazamiento,
          shrinkWrap: true,
          children: [
            for (final n in enArbol(
                _zonas!.where((z) => z['nivel'] != 'operativa').toList()))
              CheckboxListTile(
                contentPadding:
                    EdgeInsets.only(left: 20 + 20.0 * n.profundidad, right: 20),
                title: Text(n.fila['nombre'] as String),
                subtitle: Text(nivelesZona[n.fila['nivel']]!),
                value: elegidas.contains(n.fila['id']),
                onChanged: (v) async {
                  final id = n.fila['id'] as String;
                  final hecho = await _aplicar(
                      () => _servicio!
                          .agrupar(operativa['id'] as String, id, v ?? false),
                      'cambiar la agrupación');
                  if (!hecho || !contexto.mounted) return;
                  refrescar(
                      () => v == true ? elegidas.add(id) : elegidas.remove(id));
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _filaZona(Fila z, int profundidad) {
    final id = z['id'] as String;
    final nivel = z['nivel'] as String;
    final inferior = nivelInferior[nivel];
    final propias = _asignaciones.where((a) => a['zona_id'] == id).toList();
    final nombres = {
      for (final x in _zonas!) x['id']: x['nombre'] as String,
    };
    final agrupadas = [
      for (final a in _agrupaciones)
        if (a['operativa_id'] == id) nombres[a['zona_id']] ?? ''
    ];
    final hoy = _iso(DateTime.now());
    String periodo(Fila a) {
      final desde = _fecha.format(DateTime.parse(a['vigente_desde'] as String));
      final fin = a['vigente_hasta'] as String?;
      return fin == null
          ? 'Desde el $desde'
          : 'Del $desde al ${_fecha.format(DateTime.parse(fin))}';
    }

    return ExpansionTile(
      key: PageStorageKey(id),
      tilePadding: EdgeInsets.only(left: 16 + 24.0 * profundidad, right: 16),
      leading: Icon(nivel == 'operativa'
          ? Icons.account_tree_outlined
          : Icons.place_outlined),
      title: Text(z['nombre'] as String),
      subtitle: Text([
        nivelesZona[nivel]!,
        if (z['codigo'] != null) z['codigo'] as String,
        if (z['activa'] != true) 'Inactiva',
        for (final a in propias)
          if ((a['vigente_desde'] as String).compareTo(hoy) <= 0 &&
              (a['vigente_hasta'] as String? ?? '9999').compareTo(hoy) >= 0)
            _nombreTipo(a['tipo_id']),
      ].join(' · ')),
      childrenPadding:
          EdgeInsets.fromLTRB(40 + 24.0 * profundidad, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (z['notas'] != null) Text(z['notas'] as String),
        if (agrupadas.isNotEmpty) Text('Agrupa: ${agrupadas.join(', ')}'),
        if (propias.isEmpty) const Text('Sin infraestructura asignada'),
        for (final a in propias)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(_nombreTipo(a['tipo_id'])),
            subtitle: Text(periodo(a)),
            trailing: _puedeEditar && a['vigente_hasta'] == null
                ? TextButton(
                    onPressed: () => _finalizar(a),
                    child: const Text('Finalizar'))
                : null,
          ),
        if (_puedeEditar)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                  onPressed: () => _asignar(z),
                  child: const Text('Asignar infraestructura')),
              if (nivel == 'operativa')
                TextButton(
                    onPressed: () => _agrupar(z),
                    child: const Text('Elegir zonas')),
              if (inferior != null)
                TextButton(
                  onPressed: () => _editar(
                    tabla: 'zonas',
                    titulo: 'Nueva ${nivelesZona[inferior]!.toLowerCase()}',
                    fijos: {'nivel': inferior, 'superior_id': id},
                  ),
                  child:
                      Text('Añadir ${nivelesZona[inferior]!.toLowerCase()}'),
                ),
              TextButton(
                onPressed: () => _editar(
                    tabla: 'zonas', titulo: 'Editar zona', fila: z),
                child: const Text('Editar'),
              ),
              TextButton(
                onPressed: () async {
                  if (await _confirmar(z['nombre'] as String)) {
                    await _aplicar(() => _servicio!.borrar('zonas', id),
                        'eliminar la zona');
                  }
                },
                child: const Text('Eliminar'),
              ),
            ],
          ),
      ],
    );
  }

  String _nombreTipo(Object? id) {
    for (final t in _tipos) {
      if (t['id'] == id) return t['nombre'] as String;
    }
    return 'Tipo no disponible';
  }

  Widget _filaTipo(Fila t, int profundidad) => ListTile(
        contentPadding: EdgeInsets.only(left: 16 + 24.0 * profundidad, right: 8),
        leading: const Icon(Icons.hub_outlined),
        title: Text(t['nombre'] as String),
        subtitle: Text([
          if (profundidad > 0) 'Subtipo',
          if (t['activo'] != true) 'Inactivo',
          if (t['descripcion'] != null) t['descripcion'] as String,
        ].join(' · ')),
        trailing: !_puedeEditar
            ? null
            : PopupMenuButton<String>(
                tooltip: 'Acciones',
                onSelected: (accion) async {
                  switch (accion) {
                    case 'subtipo':
                      await _editar(
                          tabla: 'tipos_infraestructura',
                          titulo: 'Nuevo subtipo de ${t['nombre']}',
                          fijos: {'superior_id': t['id']});
                    case 'editar':
                      await _editar(
                          tabla: 'tipos_infraestructura',
                          titulo: 'Editar infraestructura',
                          fila: t);
                    case 'eliminar':
                      if (await _confirmar(t['nombre'] as String)) {
                        await _aplicar(
                            () => _servicio!.borrar(
                                'tipos_infraestructura', t['id'] as String),
                            'eliminar el tipo');
                      }
                  }
                },
                itemBuilder: (_) => [
                  if (profundidad == 0)
                    const PopupMenuItem(
                        value: 'subtipo', child: Text('Añadir subtipo')),
                  const PopupMenuItem(value: 'editar', child: Text('Editar')),
                  const PopupMenuItem(
                      value: 'eliminar', child: Text('Eliminar')),
                ],
              ),
      );

  Widget _lista(List<Fila> filas, Widget Function(Fila, int) fila,
          String vacio, List<Widget> acciones) =>
      ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_puedeEditar)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(spacing: 8, runSpacing: 8, children: acciones),
            ),
          if (filas.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(vacio, textAlign: TextAlign.center),
            ),
          for (final n in enArbol(filas)) fila(n.fila, n.profundidad),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final Widget cuerpo;
    if (_servicio == null) {
      cuerpo = const Center(
          child: Text('No se ha encontrado ningún espacio de trabajo'));
    } else if (_error != null) {
      cuerpo = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(UserFacingError.uiMessage(_error, action: 'cargar las zonas')),
            const SizedBox(height: 12),
            FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
          ],
        ),
      );
    } else if (_zonas == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else {
      cuerpo = TabBarView(
        children: [
          _lista(
            _zonas!,
            _filaZona,
            'Todavía no hay zonas. Empieza por una comunidad autónoma o por una zona operativa.',
            [
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Comunidad autónoma'),
                onPressed: () => _editar(
                    tabla: 'zonas',
                    titulo: 'Nueva comunidad autónoma',
                    fijos: {'nivel': 'comunidad'}),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Zona operativa'),
                onPressed: () => _editar(
                    tabla: 'zonas',
                    titulo: 'Nueva zona operativa',
                    fijos: {'nivel': 'operativa'}),
              ),
            ],
          ),
          _lista(_tipos, _filaTipo, 'Todavía no hay tipos de infraestructura', [
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Tipo de infraestructura'),
              onPressed: () => _editar(
                  tabla: 'tipos_infraestructura',
                  titulo: 'Nuevo tipo de infraestructura'),
            ),
          ]),
        ],
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Zonas e infraestructura'),
          bottom: const TabBar(
            tabs: [Tab(text: 'Zonas'), Tab(text: 'Infraestructura')],
          ),
        ),
        body: cuerpo,
      ),
    );
  }
}
