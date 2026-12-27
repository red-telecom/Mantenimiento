import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../config/build_info.dart';
import '../../providers/auth_provider.dart';
import '../../services/manual.dart';
import '../../theme/theme.dart';
import '../../widgets/ayuda/articulo.dart';
import '../../widgets/ayuda/flotante.dart';
import '../../widgets/ayuda/formacion.dart';
import '../../widgets/ayuda/guiame.dart';
import '../../widgets/feedback_dialog.dart';
import '../settings/configuracion_comun.dart';

/// Centro de ayuda (MR-064). La dirección dice qué se está leyendo, así que cualquier apartado se puede enlazar.
class HelpAboutScreen extends StatefulWidget {
  const HelpAboutScreen({super.key, this.articulo, this.modulo, this.apartado});

  final String? articulo, modulo, apartado;

  @override
  State<HelpAboutScreen> createState() => _HelpAboutScreenState();
}

class _HelpAboutScreenState extends State<HelpAboutScreen> {
  final _texto = TextEditingController();
  Manual? _manual;
  Object? _error;
  Object? _acceso;
  late String _perfil;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = context.watch<AuthProvider>(), acceso = accesoDe(a);
    if (acceso == _acceso) return;
    _acceso = acceso;
    _perfil = perfilDe(a);
    _manual = null;
    _cargar();
  }

  @override
  void didUpdateWidget(HelpAboutScreen antes) {
    super.didUpdateWidget(antes);
    if (antes.articulo != widget.articulo ||
        antes.modulo != widget.modulo ||
        antes.apartado != widget.apartado) {
      _texto.clear();
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final acceso = _acceso;
    try {
      final m = await Manual.leer(context.read<AuthProvider>());
      if (mounted && acceso == _acceso) setState(() => _manual = m);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Quita la búsqueda aunque se elija lo que ya estaba abierto debajo.
  void _ve(String ruta) {
    setState(_texto.clear);
    context.go(ruta);
  }

  void _abre(Articulo a) => _ve('/help?a=${a.id}');

  @override
  Widget build(BuildContext context) {
    final m = _manual;
    final origen = AyudaFlotante.instancia.origen;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const TituloPantalla('Ayuda'),
        actions: [
          if (origen != null && origen.path != '/')
            TextButton.icon(
                onPressed: () => context.go('$origen'),
                icon: const Icon(Icons.undo, size: 18),
                label: const Text('Volver a mi pantalla')),
          IconButton(
              onPressed: () => showFeedbackDialog(context),
              icon: const Icon(Icons.feedback_outlined),
              tooltip: 'Pedir soporte o enviar comentarios'),
        ],
      ),
      body: m == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : const Text('No se ha podido abrir el manual.'))
          : LayoutBuilder(builder: (context, sitio) {
              final ancho = sitio.maxWidth >= AppBreakpoints.compact;
              final centro = ListView(
                key: ValueKey('${widget.articulo}${widget.modulo}${widget.apartado}'),
                padding: EdgeInsets.fromLTRB(
                    AppSpacing.base,
                    AppSpacing.base,
                    AppSpacing.base,
                    AppSpacing.base + MediaQuery.paddingOf(context).bottom),
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: _contenido(m, ancho),
                    ),
                  ),
                ],
              );
              return ancho
                  ? Row(children: [
                      SizedBox(
                          width: 260,
                          child: Material(
                              type: MaterialType.transparency,
                              child: _indice(m))),
                      const VerticalDivider(width: 1),
                      Expanded(child: centro),
                    ])
                  : centro;
            }),
    );
  }

  Widget _indice(Manual m) {
    Widget entrada(String nombre, String ruta, bool elegida) => ListTile(
          dense: true,
          selected: elegida,
          title: Text(nombre),
          onTap: () => _ve(ruta),
        );
    final abierto = widget.articulo == null
        ? widget.modulo
        : m.articulos[widget.articulo]?.modulo;
    return ListView(children: [
      entrada('Inicio rápido', '/help',
          abierto == null && widget.apartado == null && widget.articulo == null),
      for (final x in m.modulos.entries)
        if (m.deModulo(x.key).isNotEmpty)
          entrada(x.value.$1, '/help?m=${x.key}', abierto == x.key),
      const Divider(),
      entrada('Formación por perfiles', '/help?v=formacion',
          widget.apartado == 'formacion'),
      entrada('Novedades', '/help?v=novedades', widget.apartado == 'novedades'),
      entrada('Versión y avisos legales', '/help?v=version',
          widget.apartado == 'version'),
    ]);
  }

  Widget _contenido(Manual m, bool ancho) {
    final textos = Theme.of(context).textTheme;
    final buscado = _texto.text.trim();
    final id = widget.articulo, a = m.articulos[id];
    final modulo = widget.modulo;
    final inicio = id == null && modulo == null && widget.apartado == null;
    Widget titulo(String t) => Padding(
          padding: const EdgeInsets.only(
              top: AppSpacing.base, bottom: AppSpacing.sm),
          child: Semantics(
              header: true, child: Text(t, style: textos.titleMedium)),
        );
    Widget lista(Iterable<Articulo> l, {bool conModulo = false}) =>
        Column(children: [
          for (final x in l)
            FilaArticulo(
                manual: m, articulo: x, alAbrir: _abre, conModulo: conModulo),
        ]);

    final hallados = m.buscar(buscado);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!ancho && !inicio)
            TextButton.icon(
                onPressed: () => _ve('/help'),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Índice de la ayuda')),
          TextField(
            controller: _texto,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Buscar en el manual',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: buscado.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () => setState(_texto.clear),
                      icon: const Icon(Icons.clear),
                      tooltip: 'Borrar la búsqueda'),
            ),
          ),
          if (buscado.isNotEmpty) ...[
            titulo(hallados.isEmpty
                ? 'Nada en el manual sobre «$buscado»'
                : 'Resultados: ${hallados.length}'),
            if (hallados.isEmpty)
              const Text('Prueba con otras palabras o pide soporte.'),
            lista(hallados, conModulo: true),
          ] else if (id != null) ...[
            const SizedBox(height: AppSpacing.base),
            if (a == null)
              const Text(
                  'Este artículo no existe en esta versión o tu perfil no usa esa función.')
            else
              VistaArticulo(
                  manual: m,
                  articulo: a,
                  alGuiar: () => guiame(context, m, a),
                  alIr: (r) => context.go(r),
                  alAbrir: _abre),
          ] else if (modulo != null) ...[
            titulo(m.modulos[modulo]?.$1 ?? 'Apartado desconocido'),
            lista(m.deModulo(modulo)),
          ] else if (widget.apartado == 'formacion')
            Formacion(
                manual: m,
                perfil: _perfil,
                alElegir: (p) => setState(() => _perfil = p),
                alAbrir: _abre)
          else if (widget.apartado == 'novedades')
            ..._novedades(m, titulo)
          else if (widget.apartado == 'version')
            ..._version(titulo)
          else ...[
            titulo('Inicio rápido'),
            Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
              for (final p in perfilesAyuda.entries)
                if (m.inicio[p.key]!.isNotEmpty)
                  ChoiceChip(
                      label: Text(p.value),
                      selected: _perfil == p.key,
                      onSelected: (_) => setState(() => _perfil = p.key)),
            ]),
            const SizedBox(height: AppSpacing.sm),
            lista(m.inicio[_perfil]!),
            TextButton.icon(
                onPressed: () => _ve('/help?v=formacion'),
                icon: const Icon(Icons.school_outlined, size: 18),
                label: const Text('Formación por perfiles')),
            if (!ancho) ...[
              titulo('Por módulo'),
              for (final x in m.modulos.entries)
                if (m.deModulo(x.key).isNotEmpty)
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(x.value.$1, style: textos.bodyLarge),
                      trailing: const Icon(Icons.chevron_right, size: 20),
                      onTap: () => context.go('/help?m=${x.key}')),
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Versión y avisos legales'),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => context.go('/help?v=version')),
            ],
            ..._novedades(m, titulo, cuantas: 3),
            const Divider(height: AppSpacing.xxl),
            ListenableBuilder(
              listenable: AyudaFlotante.instancia,
              builder: (_, __) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Botón de ayuda en todas las pantallas'),
                subtitle: const Text(
                    'Está en el borde derecho y se puede arrastrar. El ajuste es de este equipo.'),
                value: AyudaFlotante.instancia.visible,
                onChanged: (v) => AyudaFlotante.instancia.visible = v,
              ),
            ),
          ],
        ]),
      ),
    );
  }

  List<Widget> _novedades(Manual m, Widget Function(String) titulo,
          {int? cuantas}) =>
      [
        titulo('Novedades'),
        for (final n in m.novedades.take(cuantas ?? m.novedades.length))
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${fechaCorta(n.fecha)} · ${n.titulo}',
                      style: Theme.of(context).textTheme.titleSmall),
                  Text(n.texto),
                  if (n.articulo != null)
                    TextButton(
                        onPressed: () => _abre(m.articulos[n.articulo]!),
                        child: const Text('Ver cómo se usa')),
                ]),
          ),
        if (cuantas != null && m.novedades.length > cuantas)
          TextButton(
              onPressed: () => context.go('/help?v=novedades'),
              child: const Text('Todas las novedades')),
      ];

  List<Widget> _version(Widget Function(String) titulo) => [
        titulo('Versión instalada'),
        SelectableText(BuildInfo.fullLabel),
        const SizedBox(height: AppSpacing.xs),
        const Text('Este manual corresponde a esta misma versión.'),
        titulo('Avisos legales'),
        const Text(
            'MantenimientoRed es una versión modificada por Fibraport de FieldFleet, © TaskFleet (Elastic License 2.0).'),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
            onPressed: () => showLicensePage(
                context: context, applicationName: 'MantenimientoRed'),
            child: const Text('Licencias')),
      ];
}
