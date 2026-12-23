import 'package:flutter/material.dart';

import '../../services/manual.dart';
import '../../theme/theme.dart';

/// Un artículo del manual, igual en el centro de ayuda y en el panel flotante.
class VistaArticulo extends StatelessWidget {
  const VistaArticulo({
    super.key,
    required this.manual,
    required this.articulo,
    required this.alGuiar,
    required this.alIr,
    required this.alAbrir,
  });

  final Manual manual;
  final Articulo articulo;
  final VoidCallback alGuiar;
  final ValueChanged<String> alIr;
  final ValueChanged<Articulo> alAbrir;

  @override
  Widget build(BuildContext context) {
    final a = articulo, textos = Theme.of(context).textTheme;
    Widget apartado(String t) => Padding(
          padding: const EdgeInsets.only(
              top: AppSpacing.base, bottom: AppSpacing.xs),
          child: Semantics(
              header: true, child: Text(t, style: textos.titleSmall)),
        );
    final relacionados =
        a.relacionados.map((id) => manual.articulos[id]).nonNulls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
            header: true, child: Text(a.titulo, style: textos.titleLarge)),
        const SizedBox(height: AppSpacing.xs),
        Text(a.para),
        const SizedBox(height: AppSpacing.md),
        Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
          FilledButton.icon(
              onPressed: alGuiar,
              icon: const Icon(Icons.assistant_direction_outlined, size: 18),
              label: const Text('Guíame')),
          OutlinedButton(
              onPressed: () => alIr(a.ruta),
              child: Text('Ir a ${_pantalla(a.ruta)}')),
        ]),
        if (a.requisitos != null) ...[
          apartado('Antes de empezar'),
          Text(a.requisitos!),
        ],
        apartado('Pasos'),
        for (final (i, p) in a.pasos.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                  width: AppSpacing.xl,
                  child: Text('${i + 1}.', style: textos.titleSmall)),
              Expanded(child: Text(p.texto)),
            ]),
          ),
        if (a.ejemplo != null) ...[apartado('Ejemplo'), Text(a.ejemplo!)],
        if (a.avisos.isNotEmpty) ...[
          apartado('Ten en cuenta'),
          for (final t in a.avisos)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Text(t)),
        ],
        if (a.problemas.isNotEmpty) ...[
          apartado('Si algo no sale'),
          for (final (si, entonces) in a.problemas)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '$si\n', style: textos.labelLarge),
                TextSpan(text: entonces),
              ])),
            ),
        ],
        if (relacionados.isNotEmpty) ...[
          apartado('Relacionado'),
          for (final r in relacionados)
            FilaArticulo(manual: manual, articulo: r, alAbrir: alAbrir),
        ],
      ],
    );
  }

  String _pantalla(String ruta) =>
      manual.modulos.values
          .where((m) => m.$2 == ruta)
          .firstOrNull
          ?.$1 ??
      'la pantalla';
}

class FilaArticulo extends StatelessWidget {
  const FilaArticulo(
      {super.key,
      required this.manual,
      required this.articulo,
      required this.alAbrir,
      this.conModulo = false});

  final Manual manual;
  final Articulo articulo;
  final ValueChanged<Articulo> alAbrir;
  final bool conModulo;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(articulo.titulo,
            style: Theme.of(context).textTheme.bodyLarge),
        subtitle:
            conModulo ? Text(manual.modulos[articulo.modulo]!.$1) : null,
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: () => alAbrir(articulo),
      );
}
