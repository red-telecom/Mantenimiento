import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/ia_service.dart';
import '../../services/supabase/incidencia_service.dart' show fechaDe, hijas;
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart';
import 'ia_consumo.dart';

/// Número escrito con coma o punto; nulo si está vacío o mal escrito.
num? numeroDe(TextEditingController c) =>
    num.tryParse(c.text.trim().replaceAll(',', '.'));

/// Proveedores, modelos por función, límites y consumo de la inteligencia artificial.
class IaScreen extends StatefulWidget {
  const IaScreen({super.key});

  @override
  State<IaScreen> createState() => _IaScreenState();
}

class _IaScreenState extends State<IaScreen> {
  IaService? _servicio;
  Fila? _panel;
  Object? _error;
  final _ocupadas = <String>{};

  bool get _administra => _panel!['administra'] == true;
  bool get _opera => _panel!['opera'] == true;
  bool _suya(Fila c) => c['gestion'] == 'operador' ? _opera : _administra;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = IaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final p = await _servicio!.panel();
      if (mounted) {
        setState(() {
          _panel = p;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _hacer(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: _cargar);

  void _avisar(String texto) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(texto)));

  // Conexiones ------------------------------------------------------------------------

  Future<void> _editarConexion([Fila? c]) async {
    final nombre = TextEditingController(text: c?['nombre'] as String?);
    final url = TextEditingController(text: c?['url'] as String?);
    final proveedores = TextEditingController(
        text: (c?['proveedores'] as List?)?.join(', ') ?? '');
    var tipo = c?['tipo'] as String? ?? 'openrouter';
    var gestion =
        c?['gestion'] as String? ?? (_administra ? 'propia' : 'operador');
    var sinRetencion = c?['sin_retencion'] as bool? ?? true;
    await mostrarFormulario(
      context,
      icono: Icons.hub_outlined,
      titulo: c == null ? 'Nueva conexión' : 'Editar conexión',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        if (c == null) ...[
          desplegable('Proveedor', tipo, proveedoresIa,
              (v) => refrescar(() => tipo = v!)),
          if (_administra && _opera)
            desplegable(
                'Quién paga al proveedor',
                gestion,
                const {
                  'propia': 'Clave propia: el proveedor factura al cliente',
                  'operador': 'Del servicio: se factura con la tarifa',
                },
                (v) => gestion = v!),
        ],
        StackedField(label: 'Nombre', child: TextField(controller: nombre)),
        if (tipo == 'compatible')
          StackedField(
              label: 'Dirección de la API',
              child: TextField(
                  controller: url,
                  decoration: const InputDecoration(
                      hintText: 'https://ejemplo.com/v1',
                      helperText:
                          'Si cambia, hay que volver a escribir la clave y autorizar.'))),
        if (tipo == 'openrouter') ...[
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo proveedores que no guardan los datos'),
              subtitle: const Text(
                  'Con esto activado algunos modelos, sobre todo gratuitos, dejan de estar disponibles.'),
              value: sinRetencion,
              onChanged: (v) => refrescar(() => sinRetencion = v)),
          StackedField(
              label: 'Proveedores finales admitidos',
              child: TextField(
                  controller: proveedores,
                  decoration: const InputDecoration(
                      helperText:
                          'Separados por comas, como los nombra OpenRouter. Vacío: cualquiera que no use los datos para entrenar.'))),
        ],
      ],
      enviar: () async {
        if (oNulo(nombre) == null) return 'Escribe un nombre.';
        if (tipo == 'compatible' && !url.text.trim().startsWith('https://')) {
          return 'La dirección tiene que empezar por https://';
        }
        await _servicio!.guardarConexion(c?['id'] as String?, {
          'tipo': tipo,
          'gestion': gestion,
          'nombre': nombre.text.trim(),
          'url': url.text.trim(),
          'sin_retencion': sinRetencion,
          'proveedores': [
            for (final p in proveedores.text.split(','))
              if (p.trim().isNotEmpty) p.trim()
          ],
        });
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _ponerClave(Fila c) async {
    final clave = TextEditingController();
    await mostrarFormulario(
      context,
      icono: Icons.key_outlined,
      titulo: 'Clave de ${c['nombre']}',
      boton: 'Guardar y comprobar',
      campos: (_, __) => [
        const Text(
            'Se guarda cifrada en el servidor y no se vuelve a mostrar. La conexión queda desactivada hasta que la actives.'),
        StackedField(
            label: 'Clave del proveedor',
            child: TextField(
                controller: clave,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [])),
      ],
      enviar: () async {
        if (oNulo(clave) == null) return 'Escribe la clave.';
        final r = await _servicio!
            .clave(c['id'] as String, clave.text.trim());
        clave.clear();
        _avisar(_resultado(r));
        return null;
      },
      luego: _cargar,
    );
  }

  String _resultado(Fila r) => r['correcta'] == true
      ? 'Conexión correcta: ${entero(r['modelos'] as num?)} modelos en el catálogo.'
      : 'La comprobación ha fallado: ${r['error']}.';

  Future<void> _comprobar(Fila c) async {
    final id = c['id'] as String;
    setState(() => _ocupadas.add(id));
    await _hacer(() async => _avisar(_resultado(await _servicio!.comprobar(id))),
        'comprobar la conexión');
    if (mounted) setState(() => _ocupadas.remove(id));
  }

  Future<void> _verificarCondiciones(Fila c) async {
    final nota = TextEditingController(text: c['condiciones'] as String?);
    await mostrarFormulario(
      context,
      icono: Icons.gavel_outlined,
      titulo: 'Condiciones de OpenCode Go',
      boton: 'Guardar',
      campos: (_, __) => [
        const Text(
            'Sus condiciones publicadas lo destinan a agentes de programación y no permiten revenderlo ni usarlo en beneficio de terceros. Solo se puede activar con una autorización por escrito de OpenCode para este servicio.'),
        StackedField(
            label: 'Autorización recibida (fecha y referencia)',
            child: TextField(controller: nota, maxLines: 3)),
        const Text('Si lo dejas vacío, la conexión queda bloqueada.'),
      ],
      enviar: () async {
        await _servicio!.condiciones(c['id'] as String, nota.text);
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _autorizar(Fila c, bool si) async {
    if (si) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Autorizar el envío de información'),
          content: Text(
              'Las preguntas, los fragmentos de documentos publicados, las imágenes y los datos de incidencias podrán enviarse a «${c['nombre']}» (${proveedoresIa[c['tipo']]}). Lo marcado «Solo para ingeniería» no se envía nunca.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Autorizar')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await _hacer(
        () => _servicio!
            .cambiarConexion(c['id'] as String, c['activa'] == true, si),
        'cambiar la autorización');
  }

  Widget _conexion(Fila c) {
    final suya = _suya(c), ocupada = _ocupadas.contains(c['id']);
    final (icono, color, estado) = switch (c['estado']) {
      'correcta' => (
          Icons.check_circle_outline,
          AppColors.successDark,
          'Comprobada'
        ),
      'error' => (Icons.error_outline, AppColors.error, '${c['error']}'),
      _ => (
          Icons.help_outline,
          AppColors.textSecondary,
          c['con_clave'] == true ? 'Sin comprobar' : 'Falta la clave'
        ),
    };
    final comprobada = fechaDe(c['comprobada_en']);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${c['nombre']}', style: Theme.of(context).textTheme.titleMedium),
          Text([
            proveedoresIa[c['tipo']],
            c['gestion'] == 'operador'
                ? 'Del servicio, con la tarifa'
                : 'Clave propia: factura el proveedor',
            if (c['clave_pista'] != null) 'Clave terminada en ${c['clave_pista']}',
            if (c['url'] != null) c['url'],
          ].join(' · ')),
          const SizedBox(height: 8),
          Row(children: [
            Icon(icono, color: color, size: 18),
            const SizedBox(width: 6),
            Expanded(
                child: Text([
              estado,
              if (comprobada != null) fechaHora(comprobada),
              '${entero(c['modelos'] as num?)} modelos, ${entero(c['habilitados'] as num?)} habilitados',
            ].join(' · '))),
          ]),
          if (c['tipo'] == 'opencode_go')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(c['condiciones_en'] == null
                  ? 'Bloqueada: no consta autorización de OpenCode para este uso.'
                  : 'Autorización anotada: ${c['condiciones']}'),
            ),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Activa'),
              value: c['activa'] == true,
              onChanged: !_administra && !_opera
                  ? null
                  : (v) => _hacer(
                      () => _servicio!.cambiarConexion(
                          c['id'] as String, v, c['autorizada'] == true),
                      'cambiar la conexión')),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Autorizada para información de la red'),
              subtitle: Text(c['autorizada_en'] == null
                  ? 'Sin esto no recibe ninguna petición.'
                  : 'Autorizada el ${fechaHora(fechaDe(c['autorizada_en'])!)}'),
              value: c['autorizada'] == true,
              onChanged: _administra ? (v) => _autorizar(c, v) : null),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (suya)
              FilledButton.tonalIcon(
                  icon: const Icon(Icons.key_outlined),
                  label: Text(
                      c['con_clave'] == true ? 'Cambiar clave' : 'Poner clave'),
                  onPressed: () => _ponerClave(c)),
            if (suya && c['con_clave'] == true)
              OutlinedButton.icon(
                  icon: const Icon(Icons.sync),
                  label: Text(ocupada
                      ? 'Comprobando…'
                      : 'Comprobar y actualizar catálogo'),
                  onPressed: ocupada ? null : () => _comprobar(c)),
            OutlinedButton.icon(
                icon: const Icon(Icons.list_alt_outlined),
                label: const Text('Modelos'),
                onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _Modelos(
                        servicio: _servicio!,
                        conexion: c,
                        cambia: _administra,
                        anota: suya)).then((_) => _cargar())),
            if (suya)
              TextButton(
                  onPressed: () => _editarConexion(c),
                  child: const Text('Editar')),
            if (_opera && c['tipo'] == 'opencode_go')
              TextButton(
                  onPressed: () => _verificarCondiciones(c),
                  child: const Text('Condiciones de uso')),
            if (suya)
              TextButton(
                  onPressed: () async {
                    if (await confirmarBorrado(context, '${c['nombre']}')) {
                      await _hacer(
                          () => _servicio!.borrarConexion(c['id'] as String),
                          'eliminar la conexión');
                    }
                  },
                  child: const Text('Eliminar')),
          ]),
        ]),
      ),
    );
  }

  // Funciones --------------------------------------------------------------------------

  Future<void> _editarFuncion(Fila f) async {
    final modelos = {
      for (final m in hijas(_panel!, 'modelos')) m['id'] as String: m
    };
    final elegidos = [
      for (final k in hijas(f, 'candidatos')) k['id'] as String
    ];
    TextEditingController texto(String k) => TextEditingController(
        text: '${f[k] ?? ''}'.replaceAll('.', ','));
    final entrada = texto('max_entrada'),
        salida = texto('max_salida'),
        segundos = texto('max_segundos'),
        coste = texto('max_coste'),
        mes = texto('max_mes'),
        similitud = texto('similitud');
    var activa = f['activa'] == true,
        gratuitos = f['gratuitos_primero'] == true,
        pago = f['permite_pago'] == true;
    final capacidades = {...(f['capacidades'] as List).cast<String>()};
    final busqueda = f['funcion'] == 'busqueda';
    await mostrarFormulario(
      context,
      icono: Icons.tune,
      titulo: funcionesIa[f['funcion']]!,
      boton: 'Guardar',
      campos: (_, refrescar) => [
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Función activa'),
            value: activa,
            onChanged: (v) => refrescar(() => activa = v)),
        const Text('Modelos, por orden. El primero es el principal.'),
        for (final (i, id) in elegidos.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Text('${i + 1}'),
            title: Text('${modelos[id]?['nombre'] ?? 'No disponible'}'),
            subtitle: Text(textoPrecio(modelos[id] ?? const {})),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (i > 0)
                IconButton(
                    tooltip: 'Subir',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: () => refrescar(
                        () => elegidos.insert(i - 1, elegidos.removeAt(i)))),
              IconButton(
                  tooltip: 'Quitar',
                  icon: const Icon(Icons.close),
                  onPressed: () => refrescar(() => elegidos.removeAt(i))),
            ]),
          ),
        KeyedSubtree(
          key: ValueKey(elegidos.length),
          child: desplegable(
            'Añadir un modelo habilitado',
            null,
            {
              null: 'Elige un modelo',
              for (final m in modelos.values)
                if (m['habilitado'] == true && !elegidos.contains(m['id']))
                  m['id'] as String: '${m['nombre']} · ${textoPrecio(m)}',
            },
            (v) => refrescar(() {
                  if (v != null) elegidos.add(v);
                })),
        ),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Probar antes los gratuitos'),
            value: gratuitos,
            onChanged: (v) => refrescar(() => gratuitos = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pasar a modelos de pago si hace falta'),
            subtitle: const Text(
                'Solo a los de esta lista y sin superar los límites.'),
            value: pago,
            onChanged: (v) => refrescar(() => pago = v)),
        const Text('Capacidades que se exigen al modelo'),
        elegirVarias(capacidadesIa, capacidades, refrescar),
        for (final (etiqueta, c) in [
          ('Máximo de tokens de entrada', entrada),
          if (!busqueda) ('Máximo de tokens de respuesta', salida),
          ('Tiempo máximo en segundos (de 5 a 120)', segundos),
          ('Coste máximo por petición en euros (opcional)', coste),
          ('Límite mensual de la función en euros (opcional)', mes),
          if (busqueda) ('Parecido mínimo, de 0 a 1', similitud),
        ])
          StackedField(
              label: etiqueta,
              child: TextField(
                  controller: c,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true))),
      ],
      enviar: () async {
        for (final c in [entrada, salida, segundos]) {
          if (numeroDe(c) is! int) return 'Los límites tienen que ser números enteros.';
        }
        for (final c in [coste, mes, similitud]) {
          if (oNulo(c) != null && numeroDe(c) == null) {
            return 'Hay un importe mal escrito.';
          }
        }
        if (activa && elegidos.isEmpty) return 'Añade al menos un modelo.';
        await _servicio!.guardarFuncion(f['funcion'] as String, {
          'activa': activa,
          'gratuitos_primero': gratuitos,
          'permite_pago': pago,
          'capacidades': capacidades.toList(),
          'modelos': elegidos,
          'max_entrada': numeroDe(entrada),
          'max_salida': numeroDe(salida),
          'max_segundos': numeroDe(segundos),
          'max_coste': numeroDe(coste),
          'max_mes': numeroDe(mes),
          'similitud': numeroDe(similitud),
        });
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _editarPresupuesto() async {
    final p = _panel!['presupuesto'] as Map?;
    final limite = TextEditingController(
        text: '${p?['limite_mes'] ?? ''}'.replaceAll('.', ','));
    final avisos = TextEditingController(
        text: (p?['avisos'] as List? ?? const [50, 80, 100]).join(', '));
    await mostrarFormulario(
      context,
      icono: Icons.savings_outlined,
      titulo: 'Presupuesto mensual',
      boton: 'Guardar',
      campos: (_, __) => [
        const Text(
            'Ninguna petición de pago se envía si puede superarlo. Lo pendiente de coste cuenta por su máximo posible.'),
        StackedField(
            label: 'Límite del mes en euros',
            child: TextField(
                controller: limite,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true))),
        StackedField(
            label: 'Avisar al llegar a estos porcentajes',
            child: TextField(controller: avisos)),
      ],
      enviar: () async {
        final n = numeroDe(limite);
        if (n == null || n < 0) return 'Escribe el límite en euros.';
        final lista = [
          for (final x in avisos.text.split(',')) int.tryParse(x.trim())
        ];
        if (lista.any((x) => x == null || x < 1 || x > 100)) {
          return 'Los avisos son porcentajes de 1 a 100 separados por comas.';
        }
        await _servicio!.guardarPresupuesto(
            n, lista.nonNulls.toSet().toList()..sort());
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _funciones() {
    final p = _panel!['presupuesto'] as Map?;
    final gastado = _panel!['gastado'] as num, limite = p?['limite_mes'] as num?;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Presupuesto del mes',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(limite == null
                ? 'Sin presupuesto: solo se usan modelos gratuitos.'
                : '${euros(gastado)} consumidos o reservados de ${euros(limite)}'),
            if (limite != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                  value: limite == 0 ? 1 : (gastado / limite).clamp(0, 1).toDouble(),
                  color: gastado >= limite ? AppColors.error : null,
                  semanticsLabel: 'Presupuesto consumido'),
            ],
            if (_administra)
              TextButton(
                  onPressed: _editarPresupuesto,
                  child: Text(limite == null ? 'Fijar presupuesto' : 'Cambiar')),
          ]),
        ),
      ),
      for (final f in hijas(_panel!, 'funciones'))
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(funcionesIa[f['funcion']]!,
                        style: Theme.of(context).textTheme.titleMedium)),
                Text(f['activa'] == true ? 'Activa' : 'Desactivada',
                    style: TextStyle(
                        color: f['activa'] == true
                            ? AppColors.successDark
                            : AppColors.textSecondary)),
              ]),
              Text([
                f['gratuitos_primero'] == true
                    ? 'Gratuitos primero'
                    : 'Por orden',
                f['permite_pago'] == true ? 'admite pago' : 'solo gratuitos',
                if (f['max_coste'] != null)
                  'hasta ${euros(f['max_coste'] as num)} por petición',
                if (f['max_mes'] != null)
                  '${euros(f['gastado'] as num)} de ${euros(f['max_mes'] as num)} este mes',
              ].join(' · ')),
              const SizedBox(height: 8),
              if (hijas(f, 'candidatos').isEmpty) const Text('Sin modelos.'),
              for (final k in hijas(f, 'candidatos'))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text:
                            '${k['orden']}. ${nombreModelo(k['id'])}'),
                    if (k['motivo'] != null)
                      TextSpan(
                          text: ' — no se usa: ${k['motivo']}',
                          style: const TextStyle(color: AppColors.errorDark)),
                  ])),
                ),
              if (_administra)
                TextButton(
                    onPressed: () => _editarFuncion(f),
                    child: const Text('Configurar')),
            ]),
          ),
        ),
    ]);
  }

  String nombreModelo(Object? id) =>
      '${hijas(_panel!, 'modelos').where((m) => m['id'] == id).firstOrNull?['nombre'] ?? 'No disponible'}';

  @override
  Widget build(BuildContext context) {
    final pestanas = <String, Widget Function()>{
      'Conexiones': () => listaConAcciones(
          hijas(_panel!, 'conexiones'),
          _conexion,
          'No hay ningún proveedor conectado.',
          [
            if (_administra || _opera)
              FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva conexión'),
                  onPressed: _editarConexion),
          ]),
      'Funciones y límites': _funciones,
      'Consumo': () => IaConsumo(servicio: _servicio!),
      'Informe mensual': () => IaInforme(servicio: _servicio!),
      if (_panel != null && _opera)
        'Servicio': () => IaEconomia(servicio: _servicio!),
    };
    return DefaultTabController(
      key: ValueKey(pestanas.length),
      length: pestanas.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Inteligencia artificial'),
          actions: [
            IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _servicio == null ? null : _cargar),
          ],
          bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final p in pestanas.keys) Tab(text: p)]),
        ),
        body: cuerpoCargado(
          hayEmpresa: _servicio != null,
          error: _error,
          cargado: _panel != null,
          accion: 'cargar la configuración',
          reintentar: _cargar,
          cuerpo: () => TabBarView(
              children: [for (final p in pestanas.values) p()]),
        ),
      ),
    );
  }
}

/// Precio con la tarifa que corresponda, por millón de tokens.
String textoPrecio(Fila m) => m['gratuito'] == true
    ? 'Gratuito'
    : m['con_precio'] != true
        ? 'Sin precio de referencia'
        : m['entrada'] == null
            ? 'De pago'
            : '${euros(m['entrada'] as num)} / ${euros(m['salida'] as num)} por millón';

class _Modelos extends StatefulWidget {
  const _Modelos(
      {required this.servicio,
      required this.conexion,
      required this.cambia,
      required this.anota});

  final IaService servicio;
  final Fila conexion;
  final bool cambia, anota;

  @override
  State<_Modelos> createState() => _ModelosState();
}

class _ModelosState extends State<_Modelos> {
  final _texto = TextEditingController();
  bool _gratuitos = false;
  List<Fila>? _modelos;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final pedido = (_texto.text, _gratuitos);
    try {
      final r = await widget.servicio
          .modelos(widget.conexion['id'] as String, _texto.text.trim(), _gratuitos);
      if (mounted && pedido == (_texto.text, _gratuitos)) {
        setState(() {
          _modelos = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Los proveedores directos no publican precio ni capacidades en su catálogo: se anotan aquí.
  Future<void> _anotar(Fila m) async {
    final entrada = TextEditingController(),
        salida = TextEditingController(),
        contexto = TextEditingController(text: '${m['contexto'] ?? ''}');
    final capacidades = {...(m['capacidades'] as List).cast<String>()};
    await mostrarFormulario(
      context,
      icono: Icons.edit_outlined,
      titulo: '${m['nombre']}',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        const Text(
            'Copia los precios de la web del proveedor. Solo sirven para calcular límites: no se dan por coste cobrado.'),
        StackedField(
            label: 'Dólares por millón de tokens de entrada',
            child: TextField(controller: entrada)),
        StackedField(
            label: 'Dólares por millón de tokens de respuesta',
            child: TextField(controller: salida)),
        StackedField(
            label: 'Contexto máximo en tokens (opcional)',
            child: TextField(controller: contexto)),
        const Text('Qué sabe hacer'),
        elegirVarias(capacidadesIa, capacidades, refrescar),
      ],
      enviar: () async {
        final a = numeroDe(entrada), b = numeroDe(salida);
        if (a == null || b == null || a < 0 || b < 0) {
          return 'Escribe los dos precios.';
        }
        if (oNulo(contexto) != null && numeroDe(contexto) is! int) {
          return 'El contexto tiene que ser un número entero.';
        }
        await widget.servicio
            .cambiarModelo(m['id'] as String, m['habilitado'] == true, {
          'entrada': a,
          'salida': b,
          'contexto': numeroDe(contexto),
          'capacidades': capacidades.toList(),
        });
        return null;
      },
      luego: _cargar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final anotable = widget.anota &&
        !const {'openrouter', 'opencode_go'}.contains(widget.conexion['tipo']);
    return AlertDialog(
      title: Text('Modelos de ${widget.conexion['nombre']}'),
      content: SizedBox(
        width: 720,
        height: 560,
        child: Column(children: [
          TextField(
              controller: _texto,
              decoration: const InputDecoration(
                  labelText: 'Buscar', prefixIcon: Icon(Icons.search)),
              onChanged: (_) => _cargar()),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Solo gratuitos'),
              value: _gratuitos,
              onChanged: (v) {
                setState(() => _gratuitos = v);
                _cargar();
              }),
          Expanded(
            child: cuerpoCargado(
              hayEmpresa: true,
              error: _error,
              cargado: _modelos != null,
              accion: 'cargar los modelos',
              reintentar: _cargar,
              cuerpo: () => _modelos!.isEmpty
                  ? const Center(
                      child: Text(
                          'Sin resultados. Comprueba la conexión para traer el catálogo.'))
                  : ListView(children: [
                      for (final m in _modelos!)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${m['nombre']}'),
                          subtitle: Text([
                            m['modelo'],
                            textoPrecio(m),
                            if (m['contexto'] != null)
                              '${entero(m['contexto'] as num)} tokens',
                            for (final c in m['capacidades'] as List)
                              capacidadesIa[c],
                            if (m['disponible'] != true) 'Ya no se ofrece',
                          ].join(' · ')),
                          trailing:
                              Row(mainAxisSize: MainAxisSize.min, children: [
                            if (anotable)
                              IconButton(
                                  tooltip: 'Precio y capacidades',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => _anotar(m)),
                            Semantics(
                              label: 'Habilitar ${m['nombre']}',
                              child: Switch(
                                  value: m['habilitado'] == true,
                                  onChanged: !widget.cambia
                                      ? null
                                      : (v) => aplicarCambio(
                                          context,
                                          () => widget.servicio.cambiarModelo(
                                              m['id'] as String, v),
                                          'cambiar el modelo',
                                          luego: _cargar)),
                            ),
                          ]),
                        ),
                      if (_modelos!.length == 200)
                        const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                                'Hay más modelos. Escribe parte del nombre para encontrarlos.')),
                    ]),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar')),
      ],
    );
  }
}
