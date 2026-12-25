import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart';
import 'editor_datos.dart';

/// Qué se mide y se fotografía en cada trabajo, según la infraestructura (MR-030).
class FichasScreen extends StatefulWidget {
  const FichasScreen({super.key});

  @override
  State<FichasScreen> createState() => _FichasScreenState();
}

class _FichasScreenState extends State<FichasScreen> {
  String? _empresa;
  late ZonaService _zonas;
  Object? _error;
  bool _gestiona = false;
  List<Fila>? _fichas;
  List<Fila> _tipos = const [];

  @override
  void initState() {
    super.initState();
    _empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (_empresa != null) {
      _zonas = ZonaService(_empresa!);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final (g, f, t) = await (
        IncidenciaService(_empresa!).gestiona(),
        FichaService().definiciones(_empresa!),
        _zonas.tipos(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _fichas = f;
        _tipos = t;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _editar([Fila? f]) async {
    final nombre = TextEditingController(text: f?['nombre'] as String?);
    var tipo = f?['tipo_id'] as String?;
    var obligatoria = f?['obligatoria'] as bool? ?? true;
    var activa = f?['activa'] as bool? ?? true;
    var parte = f?['uso'] == 'parte';
    final datos = [...?(f?['campos'] as List?)?.cast<Fila>()];
    await mostrarFormulario(
      context,
      icono: Icons.fact_check_outlined,
      titulo: f == null ? 'Nueva ficha' : 'Editar ficha',
      boton: f == null ? 'Crear' : 'Guardar',
      campos: (_, refrescar) => [
        StackedField(label: 'Nombre', child: TextField(controller: nombre)),
        desplegable(
            'Infraestructura',
            tipo,
            opcionesArbol(_tipos, 'Cualquier orden'),
            (v) => refrescar(() => tipo = v)),
        ...editorDatos(context, datos, refrescar),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Es el parte de ejecución'),
            subtitle: const Text(
                'Lo que se ha hecho en el trabajo. La oficina lo revisa antes de aprobar la orden.'),
            value: parte,
            onChanged: (v) => refrescar(() => parte = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Obligatoria'),
            subtitle:
                const Text('La orden no se puede terminar sin entregarla.'),
            value: obligatoria,
            onChanged: (v) => refrescar(() => obligatoria = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('En uso'),
            subtitle: const Text(
                'Los cambios valen para las órdenes nuevas. Las que ya existen conservan su ficha.'),
            value: activa,
            onChanged: (v) => refrescar(() => activa = v)),
      ],
      enviar: () async {
        if (oNulo(nombre) == null) return 'Escribe un nombre.';
        if (datos.isEmpty) return 'Añade al menos un dato.';
        await _zonas.guardar(
            'fichas_tecnicas',
            {
              'nombre': nombre.text.trim(),
              'tipo_id': tipo,
              'uso': parte ? 'parte' : 'ficha',
              'obligatoria': obligatoria,
              'activa': activa,
              'campos': datos,
            },
            id: f?['id'] as String?);
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _versiones(Fila f) => aplicarCambio(context, () async {
        final versiones = await FichaService().versiones(f['id'] as String);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('Versiones de «${f['nombre']}»'),
            content: SizedBox(
              width: 480,
              child: ListView(shrinkWrap: true, children: [
                for (final v in versiones)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        'Versión ${v['version']} · ${fechaHora(fechaDe(v['momento'])!)}'),
                    subtitle: Text((v['campos'] as List)
                        .map((x) => (x as Map)['texto'])
                        .join(', ')),
                  ),
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Cerrar')),
            ],
          ),
        );
      }, 'cargar las versiones', luego: () async {});

  Widget _fila(Fila f) {
    final tipo = _tipos.where((t) => t['id'] == f['tipo_id']).firstOrNull;
    final n = (f['campos'] as List).length;
    return ListTile(
      leading: const Icon(Icons.fact_check_outlined),
      title: Text(f['nombre'] as String),
      subtitle: Text([
        tipo?['nombre'] ?? 'Cualquier orden',
        n == 1 ? '1 dato' : '$n datos',
        if (f['uso'] == 'parte') 'parte de ejecución',
        'versión ${f['version']}',
        if (f['obligatoria'] != true) 'opcional',
        if (f['activa'] != true) 'desactivada',
      ].join(' · ')),
      onTap: _gestiona ? () => _editar(f) : null,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            tooltip: 'Versiones',
            icon: const Icon(Icons.history),
            onPressed: () => _versiones(f)),
        if (_gestiona)
          IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final nombre = f['nombre'] as String;
                if (await confirmarBorrado(context, nombre) && mounted) {
                  await aplicarCambio(
                      context,
                      () => _zonas.borrar('fichas_tecnicas', f['id'] as String),
                      'eliminar «$nombre»',
                      luego: _cargar);
                }
              }),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Fichas técnicas')),
        body: cuerpoCargado(
          hayEmpresa: _empresa != null,
          error: _error,
          cargado: _fichas != null,
          accion: 'cargar las fichas',
          reintentar: _cargar,
          cuerpo: () => listaConAcciones(
              _fichas!,
              _fila,
              'Todavía no hay fichas. Define qué se mide y se fotografía en cada tipo de infraestructura.',
              [
                if (_gestiona)
                  FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Nueva ficha'),
                      onPressed: _editar),
              ]),
        ),
      );
}
