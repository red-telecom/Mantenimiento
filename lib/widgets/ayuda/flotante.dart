import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../../screens/settings/configuracion_comun.dart';
import '../../services/manual.dart';
import '../../services/supabase/ia_service.dart';
import '../../theme/theme.dart';
import '../feedback_dialog.dart';
import 'articulo.dart';
import 'guiame.dart';

/// Preferencias del botón de ayuda en este equipo.
class AyudaFlotante extends ChangeNotifier {
  AyudaFlotante._() {
    SharedPreferences.getInstance().then((p) {
      _visible = p.getBool('ayuda_visible') ?? true;
      _altura = (p.getDouble('ayuda_altura') ?? .6).clamp(.1, .85);
      notifyListeners();
    }).ignore();
  }

  static final instancia = AyudaFlotante._();

  /// Foco de la pestaña, para volver a ella al cerrar el panel.
  final foco = FocusNode();
  bool _visible = true, _abierta = false;
  double _altura = .6;

  bool get visible => _visible;
  bool get abierta => _abierta;
  double get altura => _altura;

  /// Última pantalla de trabajo, para volver desde el centro de ayuda.
  Uri? origen;

  set visible(bool v) {
    _visible = v;
    notifyListeners();
    SharedPreferences.getInstance()
        .then((p) => p.setBool('ayuda_visible', v))
        .ignore();
  }

  set abierta(bool v) {
    _abierta = v;
    notifyListeners();
    if (!v) {
      WidgetsBinding.instance.addPostFrameCallback((_) => foco.requestFocus());
    }
  }

  void mueve(double altura) {
    _altura = altura.clamp(.1, .85);
    notifyListeners();
  }

  void guardaAltura() => SharedPreferences.getInstance()
      .then((p) => p.setDouble('ayuda_altura', _altura))
      .ignore();
}

/// Ayuda en todas las pantallas: botón arriba en el móvil y pestaña en el borde derecho en pantallas anchas,
/// que se arrastra si estorba. Se puede ocultar.
class BotonAyuda extends StatelessWidget {
  const BotonAyuda({super.key, required this.ubicacion});

  final Uri ubicacion;

  @override
  Widget build(BuildContext context) {
    final ajustes = AyudaFlotante.instancia;
    final listo = context.select<AuthProvider, bool>((a) => a.perfilCargado);
    final enAyuda = ubicacion.path == '/help';
    if (!enAyuda) ajustes.origen = ubicacion;
    // Con el teclado abierto o ya en la ayuda, sobra.
    if (!listo || enAyuda || MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, sitio) => ListenableBuilder(
        listenable: ajustes,
        builder: (context, _) {
          final movil = AppBreakpoints.isMobile(sitio.maxWidth);
          if (ajustes.abierta && !movil) {
            return Stack(children: [
              Positioned(
                right: AppSpacing.md,
                bottom: AppSpacing.md,
                width: 380,
                height: (sitio.maxHeight - 96).clamp(240, 640).toDouble(),
                child: Material(
                  elevation: 8,
                  clipBehavior: Clip.antiAlias,
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape): () =>
                          ajustes.abierta = false
                    },
                    child: PanelAyuda(
                        ubicacion: ubicacion,
                        alCerrar: () => ajustes.abierta = false),
                  ),
                ),
              ),
            ]);
          }
          if (!ajustes.visible) return const SizedBox.shrink();
          // En el móvil la pestaña tapaba datos y botones: va en la fila de «Atrás», que tiene sitio.
          if (movil) {
            return Stack(children: [
              Positioned(
                top: MediaQuery.paddingOf(context).top,
                right: AppSpacing.xs,
                width: 48,
                height: 36,
                child: IconButton(
                  focusNode: ajustes.foco,
                  tooltip: 'Ayuda de esta pantalla',
                  padding: EdgeInsets.zero,
                  color: Theme.of(context).colorScheme.primary,
                  icon: const Icon(Icons.help_outline),
                  onPressed: () => _hoja(context),
                ),
              ),
            ]);
          }
          return Stack(children: [
            Positioned(
              right: 0,
              top: sitio.maxHeight * ajustes.altura,
              child: GestureDetector(
                onVerticalDragUpdate: (d) => ajustes
                    .mueve(ajustes.altura + d.delta.dy / sitio.maxHeight),
                onVerticalDragEnd: (_) => ajustes.guardaAltura(),
                child: Tooltip(
                  message: 'Ayuda de esta pantalla',
                  child: Material(
                    elevation: 3,
                    color: AppColors.primary,
                    borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(AppRadius.r12)),
                    child: InkWell(
                      focusNode: ajustes.foco,
                      borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(AppRadius.r12)),
                      onTap: () => ajustes.abierta = true,
                      child: const SizedBox(
                        width: 32,
                        height: AppSpacing.xxxl,
                        child: Icon(Icons.question_mark,
                            size: 18, color: AppColors.textOnPrimary),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }

  void _hoja(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        useSafeArea: true,
        builder: (c) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
          child: FractionallySizedBox(
            heightFactor: .9,
            child: PanelAyuda(
                ubicacion: ubicacion,
                alCerrar: () => Navigator.pop(c),
                cierraAlSalir: true),
          ),
        ),
      );
}

/// Ayuda de la pantalla abierta: artículos, búsqueda y, si hay modelo, asistente. No ve lo que hay escrito en la pantalla.
class PanelAyuda extends StatefulWidget {
  const PanelAyuda({
    super.key,
    required this.ubicacion,
    required this.alCerrar,
    this.cierraAlSalir = false,
  });

  final Uri ubicacion;
  final VoidCallback alCerrar;
  final bool cierraAlSalir;

  @override
  State<PanelAyuda> createState() => _PanelAyudaState();
}

class _PanelAyudaState extends State<PanelAyuda> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  Object? _acceso;
  Manual? _manual;
  Object? _error;
  bool _conIa = false, _preguntando = false;
  Articulo? _abierto;
  String? _respuesta, _fallo;
  List<Articulo> _citados = const [];

  String? get _empresa =>
      context.read<AuthProvider>().appUser?.currentWorkspaceId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final acceso = accesoDe(context.watch<AuthProvider>());
    if (acceso == _acceso) return;
    _acceso = acceso;
    _manual = _abierto = _respuesta = _fallo = null;
    _citados = const [];
    _conIa = false;
    _cargar();
  }

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final acceso = _acceso;
    try {
      final m = await Manual.leer(context.read<AuthProvider>());
      if (!mounted || acceso != _acceso) return;
      setState(() => _manual = m);
      // En el móvil, el teclado taparía los artículos.
      if (!widget.cierraAlSalir) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _foco.requestFocus();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    if (!mounted) return;
    final empresa = _empresa;
    if (empresa == null) return;
    try {
      final ia = await IaService(empresa).disponibles();
      if (mounted && acceso == _acceso) {
        setState(() => _conIa = ia.contains('asistente'));
      }
    } catch (_) {
      // Sin red o sin servicio, queda la búsqueda del manual.
    }
  }

  void _cambia() => setState(() {
        _respuesta = _fallo = null;
        _citados = const [];
      });

  Future<void> _preguntar() async {
    final pregunta = _texto.text.trim(), m = _manual!;
    final hallados = m.buscar(pregunta).take(6).toList();
    if (_preguntando || hallados.isEmpty) return;
    setState(() {
      _preguntando = true;
      _respuesta = _fallo = null;
    });
    try {
      final r = await IaService(_empresa!).llamar('asistente', {
        'peticion': const Uuid().v4(),
        'pregunta': pregunta,
        'articulos': [for (final a in hallados) a.id],
        'pantalla': m.dePantalla(widget.ubicacion).firstOrNull?.modulo,
      });
      if (!mounted || _texto.text.trim() != pregunta) return;
      setState(() {
        _respuesta = r['texto'] as String;
        _citados = [
          for (final id in r['articulos'] as List)
            if (m.articulos[id] != null) m.articulos[id]!,
        ];
      });
    } catch (e) {
      if (mounted) {
        setState(() => _fallo = mensajeDeRechazo(e, 'preguntar al asistente'));
      }
    } finally {
      if (mounted) setState(() => _preguntando = false);
    }
  }

  void _guiar(Articulo a) {
    guiame(context, _manual!, a);
    widget.alCerrar();
  }

  void _ir(String ruta) {
    final router = GoRouter.of(context);
    if (widget.cierraAlSalir) widget.alCerrar();
    router.go(ruta);
  }

  @override
  Widget build(BuildContext context) {
    final m = _manual, abierto = _abierto;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.base, AppSpacing.sm, AppSpacing.sm, AppSpacing.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (abierto != null)
            IconButton(
                onPressed: () => setState(() => _abierto = null),
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Volver a la búsqueda'),
          Expanded(
              child: Text('Ayuda',
                  style: Theme.of(context).textTheme.titleMedium)),
          PopupMenuButton<String>(
            tooltip: 'Opciones de la ayuda',
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'ocultar', child: Text('Ocultar el botón')),
            ],
            onSelected: (_) {
              final avisos = ScaffoldMessenger.of(context);
              widget.alCerrar();
              AyudaFlotante.instancia.visible = false;
              avisos.showSnackBar(const SnackBar(
                  content: Text(
                      'Botón oculto. Puedes volver a mostrarlo desde Ayuda.')));
            },
          ),
          IconButton(
              onPressed: widget.alCerrar,
              icon: const Icon(Icons.close),
              tooltip: 'Cerrar la ayuda'),
        ]),
        Expanded(
          child: m == null
              ? Center(
                  child: _error == null
                      ? const CircularProgressIndicator()
                      : const Text('No se ha podido abrir el manual.'))
              : SingleChildScrollView(
                  key: ValueKey(abierto?.id),
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: abierto != null
                      ? VistaArticulo(
                          manual: m,
                          articulo: abierto,
                          alGuiar: () => _guiar(abierto),
                          alIr: _ir,
                          alAbrir: (a) => setState(() => _abierto = a))
                      : _busqueda(m),
                ),
        ),
        const Divider(height: AppSpacing.base),
        Wrap(alignment: WrapAlignment.spaceBetween, children: [
          TextButton(
              onPressed: () =>
                  _ir(abierto == null ? '/help' : '/help?a=${abierto.id}'),
              child: const Text('Centro de ayuda')),
          TextButton(
              onPressed: () => _ir('/help?v=formacion'),
              child: const Text('Mi formación')),
          TextButton(
              onPressed: () => showFeedbackDialog(context),
              child: const Text('Pedir soporte')),
        ]),
      ]),
    );
  }

  Widget _busqueda(Manual m) {
    final texto = _texto.text.trim();
    final lista = texto.isEmpty
        ? m.dePantalla(widget.ubicacion).take(6).toList()
        : m.buscar(texto).take(8).toList();
    final textos = Theme.of(context).textTheme;
    Widget fila(Articulo a) => FilaArticulo(
        manual: m,
        articulo: a,
        conModulo: texto.isNotEmpty,
        alAbrir: (x) => setState(() => _abierto = x));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: AppSpacing.sm),
      TextField(
        controller: _texto,
        focusNode: _foco,
        maxLength: 300,
        textInputAction: TextInputAction.search,
        onChanged: (_) => _cambia(),
        decoration: InputDecoration(
          labelText: '¿Qué quieres hacer?',
          counterText: '',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: texto.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _texto.clear();
                    _cambia();
                  },
                  icon: const Icon(Icons.clear),
                  tooltip: 'Borrar la búsqueda'),
        ),
      ),
      if (_conIa && texto.isNotEmpty && lista.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sm),
        FilledButton.tonalIcon(
          onPressed: _preguntando ? null : _preguntar,
          icon: const Icon(Icons.auto_awesome_outlined, size: 18),
          label: Text(
              _preguntando ? 'Buscando en el manual…' : 'Preguntar al asistente'),
        ),
        Text('Se envían tu pregunta y artículos del manual. No escribas datos de clientes.',
            style: textos.bodySmall),
      ],
      if (_fallo != null)
        Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text('$_fallo Tienes los artículos aquí debajo.')),
      if (_respuesta != null) ...[
        const SizedBox(height: AppSpacing.md),
        Semantics(liveRegion: true, child: SelectableText(_respuesta!)),
        for (final a in _citados)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                      label: Text(a.titulo),
                      onPressed: () => setState(() => _abierto = a)),
                  TextButton(
                      onPressed: () => _guiar(a), child: const Text('Guíame')),
                ]),
          ),
        Text('Redactado por una inteligencia artificial a partir del manual.',
            style: textos.bodySmall),
      ],
      const SizedBox(height: AppSpacing.base),
      Text(
          texto.isEmpty
              ? 'En esta pantalla'
              : lista.isEmpty
                  ? 'No hay nada en el manual sobre eso. Prueba con otras palabras o pide soporte.'
                  : 'En el manual',
          style: textos.titleSmall),
      for (final a in lista) fila(a),
      if (texto.isEmpty && lista.isEmpty)
        const Text('Escribe lo que buscas o abre el centro de ayuda.'),
    ]);
  }
}
