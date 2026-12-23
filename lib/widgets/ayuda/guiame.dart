import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../services/manual.dart';
import '../../theme/theme.dart';
import '../forms/stacked_field.dart';

OverlayEntry? _abierta;

/// Acompaña un artículo paso a paso sobre la propia aplicación. Señala el control; quien pulsa y guarda es siempre la persona.
void guiame(BuildContext context, Manual manual, Articulo articulo) {
  cerrarGuia();
  final router = GoRouter.of(context);
  final entrada = OverlayEntry(
      builder: (_) =>
          Guia(manual: manual, articulo: articulo, router: router));
  _abierta = entrada;
  Overlay.of(context, rootOverlay: true).insert(entrada);
}

void cerrarGuia() {
  _abierta?.remove();
  _abierta = null;
}

String? _rotulo(Widget w) => switch (w) {
      Text() => w.data ?? w.textSpan?.toPlainText(),
      Tooltip() => w.message,
      Semantics() => w.properties.label,
      _ => null,
    };

/// Controles de la pantalla con ese rótulo exacto, de abajo arriba: los de una ventana abierta van los últimos.
List<Element> buscarControl(String rotulo) {
  final hallados = <Element>[];
  // Sin el asterisco de obligatorio ni la cuenta: «Tickets (3)».
  String limpio(String t) =>
      t.replaceFirst(RegExp(r'\s*(\*|\(\d+\))$'), '').trim();
  final buscado = limpio(rotulo);
  void mira(Element e) {
    if (e.widget is Guia) return;
    if (limpio(_rotulo(e.widget) ?? '') == buscado) {
      final caja = e.findRenderObject();
      if (caja is RenderBox && caja.attached && caja.hasSize && !caja.size.isEmpty) {
        hallados.add(e);
        return;
      }
    }
    e.debugVisitOnstageChildren(mira); // se salta las pantallas que están debajo
  }

  WidgetsBinding.instance.rootElement?.debugVisitOnstageChildren(mira);
  return hallados;
}

/// Botón o campo entero al que pertenece el rótulo.
Element _entero(Element e) {
  Element? entero;
  e.visitAncestorElements((a) {
    final w = a.widget;
    if (w is ButtonStyleButton ||
        w is IconButton ||
        w is InkWell ||
        w is ListTile ||
        w is StackedField ||
        w is InputDecorator ||
        w is TextField) {
      final r = a.findRenderObject();
      if (r is RenderBox && r.hasSize && r.size.height < 160) entero = a;
      return false;
    }
    return a.widget is! Scaffold;
  });
  return entero ?? e;
}

/// Lo que recibe el foco al llegar con el teclado a ese control.
FocusNode? focoDe(Element rotulo) {
  final e = _entero(rotulo);
  final fuera = Focus.maybeOf(e, scopeOk: false, createDependency: false);
  FocusNode? nodo;
  void baja(Element x) {
    if (nodo != null) return;
    final n = Focus.maybeOf(x, scopeOk: false, createDependency: false);
    if (n != null && n != fuera && n.canRequestFocus && !n.skipTraversal) {
      nodo = n;
    } else {
      x.visitChildren(baja);
    }
  }

  baja(e);
  return nodo ??
      (fuera != null && fuera.canRequestFocus && !fuera.skipTraversal
          ? fuera
          : null);
}

class Guia extends StatefulWidget {
  const Guia(
      {super.key,
      required this.manual,
      required this.articulo,
      required this.router});

  final Manual manual;
  final Articulo articulo;
  final GoRouter router;

  @override
  State<Guia> createState() => _GuiaState();
}

class _GuiaState extends State<Guia> {
  late final Uri _origen;
  late final Timer _reloj;
  final _foco = FocusNode();
  int _paso = 0;

  /// Se ha llegado a la pantalla de este paso: si luego se abre una ficha, no se vuelve a pedir.
  bool _enSuSitio = false, _acercado = false, _perdido = false, _plegada = false;
  DateTime _desde = DateTime.now();
  Element? _control;
  Rect? _marco;

  Uri get _aqui => widget.router.routerDelegate.currentConfiguration.uri;
  List<Paso> get _pasos => widget.articulo.pasos;
  bool get _fin => _paso == _pasos.length;

  /// Pantalla en la que se da el paso: la suya o la del último que la cambió.
  String get _ruta =>
      _pasos.take(_paso + 1).map((p) => p.ruta).nonNulls.lastOrNull ??
      widget.articulo.ruta;

  @override
  void initState() {
    super.initState();
    _origen = _aqui;
    _reloj = Timer.periodic(const Duration(milliseconds: 350), (_) => _mira());
    HardwareKeyboard.instance.addHandler(_tecla);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _foco.requestFocus();
      _mira();
    });
  }

  @override
  void dispose() {
    _reloj.cancel();
    HardwareKeyboard.instance.removeHandler(_tecla);
    _foco.dispose();
    super.dispose();
  }

  /// F6 vuelve a la guía desde cualquier parte.
  bool _tecla(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.f6) {
      return false;
    }
    if (_plegada) setState(() => _plegada = false);
    _foco.requestFocus();
    return true;
  }

  void _ir(int paso) {
    final cambia = _paso < _pasos.length && paso < _pasos.length && paso > _paso && _pasos[paso].ruta == null;
    setState(() {
      _paso = paso;
      _enSuSitio = cambia && _enSuSitio;
      _acercado = _perdido = false;
      _control = _marco = null;
      _desde = DateTime.now();
    });
    _mira();
  }

  void _mira() {
    if (!mounted) return;
    final aqui = _aqui;
    if (aqui.path == '/login') return cerrarGuia();
    if (_fin) return;
    final sitio = _enSuSitio || enPantalla(aqui, _ruta);
    final rotulo = _pasos[_paso].control;
    Rect? marco;
    if (sitio && !_enSuSitio) _desde = DateTime.now();
    if (sitio && rotulo != null) {
      if (_control?.mounted != true || !_seVe(_control!)) {
        final hallados = buscarControl(rotulo);
        _control = hallados.where(_seVe).firstOrNull ?? hallados.lastOrNull;
        if (_control != null && !_acercado && !_seVe(_control!)) {
          _acercado = true;
          if (Scrollable.maybeOf(_control!) != null) {
            Scrollable.ensureVisible(_control!,
                alignment: .4, duration: const Duration(milliseconds: 250));
          }
        }
      }
      if (_control?.mounted == true) {
        final caja = _entero(_control!).findRenderObject()! as RenderBox;
        if (caja.attached && caja.hasSize) {
          final pantalla = Offset.zero & MediaQuery.sizeOf(context);
          final r = caja.localToGlobal(Offset.zero) & caja.size;
          if (pantalla.overlaps(r)) marco = r.intersect(pantalla);
        }
      }
    }
    final perdido = sitio &&
        rotulo != null &&
        marco == null &&
        DateTime.now().difference(_desde) > const Duration(seconds: 4);
    if (sitio != _enSuSitio || marco != _marco || perdido != _perdido) {
      setState(() {
        _enSuSitio = sitio;
        _marco = marco;
        _perdido = perdido;
      });
    }
  }

  /// Se puede pulsar ahora mismo: no está fuera de la pantalla ni debajo de una ventana.
  bool _seVe(Element e) {
    final caja = e.findRenderObject();
    if (caja is! RenderBox || !caja.attached || !caja.hasSize) return false;
    final r = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
        r, caja.localToGlobal(caja.size.center(Offset.zero)), View.of(context).viewId);
    return r.path.any((x) => x.target == caja);
  }

  void _alControl() {
    final e = _control;
    if (e != null && e.mounted) focoDe(e)?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final medios = MediaQuery.of(context);
    final movil = AppBreakpoints.isMobile(medios.size.width);
    final marco = _marco;
    final teclado = medios.viewInsets.bottom;
    // Se aparta de lo que señala. Sin control que señalar, sube si se está escribiendo: los campos quedan junto al teclado.
    final arriba = marco != null
        ? marco.center.dy > (medios.size.height - teclado) * .5
        : teclado > 0;
    return Stack(children: [
      if (marco != null)
        AnimatedPositioned.fromRect(
          key: const ValueKey('marco'),
          duration: medios.disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 200),
          rect: marco.inflate(7),
          child: IgnorePointer(
            // Contorno claro por fuera: se distingue sobre cualquier fondo. Sin sombra, que en el móvil tapaba el control.
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.sm + 2),
                border: Border.all(color: AppColors.surface, width: 2),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.secondary, width: 3),
                ),
              ),
            ),
          ),
        ),
      Positioned(
        top: arriba ? medios.padding.top + AppSpacing.md : null,
        // En el móvil queda por encima de la barra de navegación, y del teclado si está abierto.
        bottom: arriba
            ? null
            : teclado > 0
                ? teclado + AppSpacing.sm
                : medios.viewPadding.bottom + (movil ? 88 : AppSpacing.base),
        left: movil ? AppSpacing.md : null,
        right: movil ? AppSpacing.md : AppSpacing.base,
        width: movil ? null : 380,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): cerrarGuia
          },
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: (medios.size.height -
                        medios.padding.vertical -
                        (teclado > 0 ? teclado : (movil ? 88 : AppSpacing.base)) -
                        AppSpacing.lg)
                    .clamp(64, double.infinity)),
            child: FocusScope(child: _tarjeta(context, movil)),
          ),
        ),
      ),
    ]);
  }

  Widget _tarjeta(BuildContext context, bool movil) {
    final textos = Theme.of(context).textTheme;
    final paso = _fin ? null : _pasos[_paso];
    final destino = widget.manual.modulos.values
            .where((m) => Uri.parse(m.$2).path == Uri.parse(_ruta).path)
            .firstOrNull
            ?.$1 ??
        'la pantalla';
    final fuera = !_fin && !_enSuSitio;
    return Material(
      elevation: 12,
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.secondary)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.base, AppSpacing.sm, AppSpacing.sm, AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(
                    _fin
                        ? widget.articulo.titulo
                        : '${widget.articulo.titulo} · ${_paso + 1} de ${_pasos.length}',
                    style: textos.labelMedium,
                    maxLines: 2),
              ),
              IconButton(
                  onPressed: () => setState(() => _plegada = !_plegada),
                  icon: Icon(_plegada ? Icons.unfold_more : Icons.unfold_less,
                      size: 20),
                  tooltip: _plegada ? 'Desplegar la guía' : 'Plegar la guía'),
              IconButton(
                  onPressed: cerrarGuia,
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'Salir de la guía'),
            ]),
            if (!_plegada) Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
                  liveRegion: true,
                  child: Text(
                    paso?.texto ??
                        'Has llegado al final. La guía no ha guardado nada por ti: comprueba que el cambio está hecho.',
                    style: textos.bodyLarge,
                  ),
                ),
            if (_perdido)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  'No encuentro «${paso!.control}» en la pantalla. Puede faltar un paso anterior o depender de los datos o de tus permisos.',
                  style: textos.bodySmall,
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (fuera)
                  FilledButton(
                      focusNode: _foco,
                      onPressed: () => widget.router.go(_ruta),
                      child: Text('Ir a $destino'))
                else if (_fin)
                  FilledButton(
                      focusNode: _foco,
                      onPressed: cerrarGuia,
                      child: const Text('Terminar la guía'))
                else
                  FilledButton(
                      focusNode: _foco,
                      onPressed: () => _ir(_paso + 1),
                      child: const Text('Paso siguiente')),
                if (_paso > 0)
                  TextButton(
                      onPressed: () => _ir(_paso - 1),
                      child: const Text('Paso anterior')),
                if (_marco != null)
                  TextButton(
                      onPressed: _alControl,
                      child: const Text('Llévame al control')),
                if (_fin && _aqui != _origen)
                  TextButton(
                      onPressed: () {
                        widget.router.go('$_origen');
                        cerrarGuia();
                      },
                      child: const Text('Volver a donde estaba')),
                if (_perdido || _fin)
                  TextButton(
                      onPressed: () {
                        widget.router.go('/help?a=${widget.articulo.id}');
                        cerrarGuia();
                      },
                      child: const Text('Ver el artículo')),
              ],
            ),
            if (!movil)
              Text('F6 vuelve a esta guía. Escape la cierra.',
                  style: textos.bodySmall),
          ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
