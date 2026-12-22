import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:taskfleet_ops/models/project_note.dart';
import 'package:taskfleet_ops/models/workspace.dart';
import 'package:taskfleet_ops/services/pdf_service.dart';

/// Lo que se escribe en un parte de fibra y no puede salir en blanco.
const muestra = 'áéíóú ÁÉÍÓÚ ü ñ Ñ ç · ¿Qué? ¡Sí! «cita» “doble” ‘simple’ … – — '
    '• − × ÷ ± ≤ ≥ ≠ ≈ ° º ª µ Ω λ Δ € £ ² ³ ½ ‰ № → ← ↑ ↓ ✓ ✗ ★ ☆ © ®';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('es_ES');
    Intl.defaultLocale = 'es_ES';
  });

  test('cada estilo de la letra dibuja todos los símbolos', () async {
    for (final estilo in ['Regular', 'Italic', 'Medium', 'SemiBold', 'Bold']) {
      final letra = TtfParser(await rootBundle.load('assets/fonts/Inter-$estilo.ttf'));
      final faltan = [
        for (final c in muestra.runes)
          if (!letra.charToGlyphIndexMap.containsKey(c)) String.fromCharCode(c)
      ];
      expect(faltan, isEmpty, reason: estilo);
    }
  });

  test('el PDF lleva la letra dentro y no usa la que pierde símbolos', () async {
    final ahora = DateTime(2026, 12, 22, 9, 5);
    final pdf = await PDFService().generateNotesPDF(
      notes: [
        for (final (i, t) in [muestra, 'Atenuación −18,5 dBm — límite ≤ −25 dBm • 1.234,50 €'].indexed)
          ProjectNote(
              id: '$i',
              workspaceId: 'e',
              projectId: 'p',
              entityType: 'project',
              entityId: 'p',
              content: t,
              authorId: 'a',
              authorName: 'Íñigo Núñez',
              createdAt: ahora),
      ],
      workspace: Workspace(
          id: 'e', name: 'Señalización y Redes', ownerId: 'a', createdAt: ahora, updatedAt: ahora),
      entityType: 'project',
      entityTitle: 'Tramo A–B',
    );
    final texto = String.fromCharCodes(pdf);
    expect(texto, contains('Inter'));
    expect(texto, isNot(contains('Helvetica')));
    // La CI lo guarda para revisarlo a la vista.
    File('build/muestra.pdf')
      ..parent.createSync()
      ..writeAsBytesSync(pdf);
  });
}
