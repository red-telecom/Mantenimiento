import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/auth_provider.dart';
import '../../services/manual.dart';
import '../../theme/theme.dart';
import 'guiame.dart';

/// Formación por perfiles (MR-047): las tareas del perfil en orden, cada una con su artículo y su «Guíame».
/// Lo practicado lo marca cada persona y se guarda solo en este equipo.
class Formacion extends StatefulWidget {
  const Formacion({
    super.key,
    required this.manual,
    required this.perfil,
    required this.alElegir,
    required this.alAbrir,
  });

  final Manual manual;
  final String perfil;
  final ValueChanged<String> alElegir;
  final ValueChanged<Articulo> alAbrir;

  @override
  State<Formacion> createState() => _FormacionState();
}

class _FormacionState extends State<Formacion> {
  late final String _clave;
  Set<String> _hechas = {};

  @override
  void initState() {
    super.initState();
    _clave = 'formacion_${context.read<AuthProvider?>()?.appUser?.id ?? ''}';
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() => _hechas = {...?p.getStringList(_clave)});
      }
    }).ignore();
  }

  void _marca(String id, bool hecha) {
    setState(() => hecha ? _hechas.add(id) : _hechas.remove(id));
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(_clave, _hechas.toList()))
        .ignore();
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final m = widget.manual;
    final tareas = m.formacion[widget.perfil]!;
    final hechas = tareas.where((a) => _hechas.contains(a.id)).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: AppSpacing.base),
      Semantics(
          header: true,
          child: Text('Formación por perfiles', style: textos.titleMedium)),
      const SizedBox(height: AppSpacing.sm),
      Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
        for (final p in perfilesAyuda.entries)
          if (m.formacion[p.key]!.isNotEmpty)
            ChoiceChip(
                label: Text(p.value),
                selected: widget.perfil == p.key,
                onSelected: (_) => widget.alElegir(p.key)),
      ]),
      const SizedBox(height: AppSpacing.md),
      if (tareas.isEmpty)
        const Text('No hay tareas de formación para lo que puedes hacer.')
      else ...[
        Text('Practicadas $hechas de ${tareas.length}'),
        const SizedBox(height: AppSpacing.xs),
        LinearProgressIndicator(
            value: hechas / tareas.length,
            semanticsLabel: 'Progreso de la formación'),
        const SizedBox(height: AppSpacing.xs),
        Text('El progreso se guarda solo en este equipo.',
            style: textos.bodySmall),
      ],
      for (final (i, a) in tareas.indexed)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _hechas.contains(a.id),
              onChanged: (v) => _marca(a.id, v ?? false),
              title: Text('${i + 1}. ${a.titulo}'),
              subtitle: Text(a.para),
            ),
            Wrap(spacing: AppSpacing.sm, children: [
              TextButton(
                  onPressed: () => widget.alAbrir(a),
                  child: Text('Leer', semanticsLabel: 'Leer: ${a.titulo}')),
              TextButton(
                  onPressed: () => guiame(context, m, a),
                  child: Text('Guíame',
                      semanticsLabel: 'Guíame: ${a.titulo}')),
            ]),
          ]),
        ),
    ]);
  }
}
