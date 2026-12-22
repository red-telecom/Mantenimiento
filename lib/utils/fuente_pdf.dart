import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

pw.ThemeData? _tema;

/// Letra de los PDF. Las que trae la biblioteca no dibujan «—», «€», «•» ni «−».
Future<pw.ThemeData> temaPdf() async {
  if (_tema != null) return _tema!;
  Future<pw.Font> letra(String estilo) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-$estilo.ttf'));
  final (normal, negrita, cursiva) =
      await (letra('Regular'), letra('Bold'), letra('Italic')).wait;
  return _tema = pw.ThemeData.withFont(
      base: normal, bold: negrita, italic: cursiva, boldItalic: negrita);
}
