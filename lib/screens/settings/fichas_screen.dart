import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart';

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

  Future<void> _editarDato(Map? c, ValueChanged<Fila> guardar) async {
    String numero(String clave) =>
        '${c?[clave] ?? ''}'.replaceAll('.', ',');
    final texto = TextEditingController(text: c?['texto'] as String?);
    final unidad = TextEditingController(text: c?['unidad'] as String?);
    final minimo = TextEditingController(text: numero('minimo'));
    final maximo = TextEditingController(text: numero('maximo'));
    final opciones = TextEditingController(
        text: (c?['opciones'] as List?)?.join('\n') ?? '');
    var clase = c?['clase'] as String? ?? 'numero';
    var obligatorio = c?['obligatorio'] as bool? ?? true;
    Widget campo(String etiqueta, TextEditingController x, {int lineas = 1}) =>
        StackedField(
            label: etiqueta, child: TextField(controller: x, maxLines: lineas));
    await mostrarFormulario(
      context,
      icono: Icons.straighten_outlined,
      titulo: c == null ? 'Añadir dato' : 'Editar dato',
      boton: 'Aceptar',
      campos: (_, refrescar) => [
        campo('Qué hay que anotar', texto),
        desplegable('Tipo de dato', clase, {...clasesDato},
            (v) => refrescar(() => clase = v!)),
        if (clase == 'numero') ...[
          campo('Unidad (dBm, m, ohmios…)', unidad),
          campo('Mínimo admisible', minimo),
          campo('Máximo admisible', maximo),
        ],
        if (clase == 'opcion')
          campo('Opciones, una por línea', opciones, lineas: 5),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Obligatorio para entregar'),
            value: obligatorio,
            onChanged: (v) => refrescar(() => obligatorio = v)),
      ],
      enviar: () async {
        if (oNulo(texto) == null) return 'Escribe qué hay que anotar.';
        final lista = {
          for (final o in opciones.text.split('\n'))
            if (o.trim().isNotEmpty) o.trim()
        }.toList();
        if (clase == 'opcion' && lista.length < 2) {
          return 'Escribe al menos dos opciones.';
        }
        final limites = <num?>[];
        for (final x in [minimo, maximo]) {
          final t = oNulo(x)?.replaceAll(',', '.');
          final n = t == null ? null : num.tryParse(t);
          if (t != null && n == null) return 'Los límites tienen que ser números.';
          limites.add(n);
        }
        final [bajo, alto] = limites;
        if (bajo != null && alto != null && bajo > alto) {
          return 'El mínimo es mayor que el máximo.';
        }
        guardar({
          'clave': c?['clave'] ?? const Uuid().v4(),
          'texto': texto.text.trim(),
          'clase': clase,
          'obligatorio': obligatorio,
          if (clase == 'numero') ...{
            'unidad': oNulo(unidad),
            'minimo': bajo,
            'maximo': alto,
          },
          if (clase == 'opcion') 'opciones': lista,
        });
        return null;
      },
      luego: () async {},
    );
  }

  Future<void> _editar([Fila? f]) async {
    final nombre = TextEditingController(text: f?['nombre'] as String?);
    var tipo = f?['tipo_id'] as String?;
    var obligatoria = f?['obligatoria'] as bool? ?? true;
    var activa = f?['activa'] as bool? ?? true;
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
        for (final (i, c) in datos.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c['texto'] as String),
            subtitle: Text([
              clasesDato[c['clase']]!,
              if (limitesDe(c) case final String l) l,
              if (c['obligatorio'] != true) 'opcional',
            ].join(' · ')),
            onTap: () => _editarDato(c, (n) => refrescar(() => datos[i] = n)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (i > 0)
                IconButton(
                    tooltip: 'Subir',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: () => refrescar(
                        () => datos.insert(i - 1, datos.removeAt(i)))),
              IconButton(
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close),
                  onPressed: () => refrescar(() => datos.removeAt(i))),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Añadir dato'),
              onPressed: () =>
                  _editarDato(null, (n) => refrescar(() => datos.add(n)))),
        ),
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

  Widget _fila(Fila f) {
    final tipo = _tipos.where((t) => t['id'] == f['tipo_id']).firstOrNull;
    final n = (f['campos'] as List).length;
    return ListTile(
      leading: const Icon(Icons.fact_check_outlined),
      title: Text(f['nombre'] as String),
      subtitle: Text([
        tipo?['nombre'] ?? 'Cualquier orden',
        n == 1 ? '1 dato' : '$n datos',
        if (f['obligatoria'] != true) 'opcional',
        if (f['activa'] != true) 'desactivada',
      ].join(' · ')),
      onTap: _gestiona ? () => _editar(f) : null,
      trailing: _gestiona
          ? IconButton(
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
              })
          : null,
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
