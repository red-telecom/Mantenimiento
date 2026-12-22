import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/supabase/conocimiento_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';

/// Texto redactado por la IA, con el modelo y las fuentes que cita.
class RespuestaIa extends StatelessWidget {
  const RespuestaIa({super.key, required this.respuesta, required this.fuentes});

  final Fila respuesta;
  final List<Fila> fuentes;

  @override
  Widget build(BuildContext context) {
    final citas = {
      for (final c in respuesta['citas'] as List? ?? const [])
        if (c is int && c > 0 && c <= fuentes.length) c
    }.toList()
      ..sort();
    final pequeno = Theme.of(context).textTheme.bodySmall;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Respuesta redactada por IA',
              style: Theme.of(context).textTheme.titleSmall),
          Text('Modelo: ${respuesta['modelo']}', style: pequeno),
          const SizedBox(height: 8),
          Text('${respuesta['respuesta']}'),
          const SizedBox(height: 12),
          if (citas.isEmpty)
            const Text(
                'No cita ninguna fuente válida: no la uses sin comprobarla.',
                style: TextStyle(color: AppColors.errorDark))
          else ...[
            for (final c in citas)
              Text('[$c] ${cita(fuentes[c - 1])}', style: pequeno),
            const SizedBox(height: 4),
            Text('Comprueba las fuentes antes de actuar sobre la red.',
                style: pequeno),
          ],
        ]),
      ),
    );
  }
}

/// Un borrador de la IA para leerlo o copiarlo. No se guarda en ningún sitio.
Future<void> mostrarBorradorIa(
        BuildContext context, String titulo, Fila borrador) =>
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Borrador redactado por IA (${borrador['modelo']}). Revísalo antes de usarlo: no se guarda.',
                      style: Theme.of(c).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  SelectionArea(child: Text('${borrador['texto']}')),
                ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
          FilledButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: '${borrador['texto']}'));
                Navigator.pop(c);
              },
              child: const Text('Copiar')),
        ],
      ),
    );
