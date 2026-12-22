import 'package:flutter/material.dart';
import '../../config/build_info.dart';
import '../../widgets/feedback_dialog.dart';
import '../../theme/theme.dart';

class HelpAboutScreen extends StatelessWidget {
  const HelpAboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // The page title/subtitle sit directly on the scaffold (chrome) background,
    // which is dark in dark-chrome mode — so they must use chrome colors, not
    // the default content text colors (which would render dark-on-dark).
    final chrome = ChromeColors.of(context);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.base),
          children: [
            Text(
              'Ayuda y acerca de',
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: chrome.textActive,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Enlaces de soporte, detalles de la versión e información de la compilación actual.',
              style: textTheme.bodyMedium?.copyWith(
                color: chrome.text,
              ),
            ),
            const SizedBox(height: 16),
            _InfoCard(
              title: '¿Necesitas ayuda?',
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => showFeedbackDialog(context),
                    icon: const Icon(Icons.feedback_outlined),
                    label: const Text('Enviar comentarios'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _InfoCard(
              title: 'Acerca de MantenimientoRed',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
              Text(
                'MantenimientoRed gestiona el mantenimiento de infraestructura de fibra de Fibraport.\n\n'
                'Versión modificada por Fibraport de FieldFleet, © TaskFleet, distribuido bajo la licencia Elastic License 2.0: '
                'https://github.com/red-telecom/Mantenimiento/blob/main/LICENSE',
                style: textTheme.bodyMedium,
              ),
              TextButton(
                  onPressed: () => showLicensePage(
                      context: context, applicationName: 'MantenimientoRed'),
                  child: const Text('Licencias de los componentes')),
              ]),
            ),
            const SizedBox(height: 12),
            _InfoCard(
              title: 'Indicador de compilación',
              child: SelectableText(
                BuildInfo.fullLabel,
                style: textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _InfoCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}
