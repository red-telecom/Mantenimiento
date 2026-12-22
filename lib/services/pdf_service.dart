import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import '../models/workspace.dart';
import '../models/field_form_submission.dart';
import '../models/field_form_template.dart';
import '../models/form_field_definition.dart';
import '../models/form_field_type.dart';
import '../models/project_note.dart';
import '../utils/pdf_export_io.dart'
    if (dart.library.html) '../utils/pdf_export_web.dart' as pdf_export;
import '../utils/etiquetas.dart';
import '../utils/fuente_pdf.dart';

class PDFService {
  /// Generate PDF for a list of notes belonging to an entity (project,
  /// customer, or vendor).
  Future<Uint8List> generateNotesPDF({
    required List<ProjectNote> notes,
    required Workspace workspace,
    required String entityType,
    String? entityTitle,
    String? filterTag,
    Uint8List? logoBytes,
  }) async {
    final pdf = pw.Document(theme: await temaPdf());

    pw.ImageProvider? logoImage;
    if (logoBytes != null && logoBytes.isNotEmpty) {
      try {
        logoImage = pw.MemoryImage(logoBytes);
      } catch (_) {}
    }

    final entityLabel = entityType.isEmpty
        ? 'Notas'
        : 'Notas: ${etiqueta(entityType).toLowerCase()}';
    final generatedAt = DateTime.now();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (ctx) => [
          _buildNotesHeader(workspace, entityLabel, entityTitle, logoImage),
          pw.SizedBox(height: 16),
          _buildNotesMeta(
            generatedAt: generatedAt,
            count: notes.length,
            filterTag: filterTag,
          ),
          pw.SizedBox(height: 16),
          if (notes.isEmpty)
            pw.Text('No hay notas que mostrar.',
                style: const pw.TextStyle(
                    fontSize: 11, color: PdfColors.grey600))
          else
            ..._buildNotesList(notes),
        ],
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(workspace.name,
                style: const pw.TextStyle(
                    fontSize: 8, color: PdfColors.grey500)),
            pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                style: const pw.TextStyle(
                    fontSize: 8, color: PdfColors.grey500)),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  pw.Widget _buildNotesHeader(
    Workspace workspace,
    String entityLabel,
    String? entityTitle,
    pw.ImageProvider? logoImage,
  ) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logoImage != null) ...[
              pw.Container(
                width: 80,
                height: 40,
                child: pw.Image(logoImage, fit: pw.BoxFit.contain),
              ),
              pw.SizedBox(height: 6),
            ],
            pw.Text(workspace.name,
                style: pw.TextStyle(
                    fontSize: 14, fontWeight: pw.FontWeight.bold)),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(entityLabel,
                style: pw.TextStyle(
                    fontSize: 18, fontWeight: pw.FontWeight.bold)),
            if (entityTitle != null && entityTitle.isNotEmpty) ...[
              pw.SizedBox(height: 4),
              pw.Text(entityTitle,
                  style: const pw.TextStyle(
                      fontSize: 11, color: PdfColors.grey700)),
            ],
          ],
        ),
      ],
    );
  }

  pw.Widget _buildNotesMeta({
    required DateTime generatedAt,
    required int count,
    String? filterTag,
  }) {
    final rows = <List<String>>[
      ['Generado', DateFormat('dd/MM/yyyy HH:mm').format(generatedAt)],
      ['Notas', '$count'],
    ];
    if (filterTag != null && filterTag.isNotEmpty) {
      rows.add(['Filtro', filterTag]);
    }
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: rows
            .map((r) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Row(children: [
                    pw.SizedBox(
                      width: 80,
                      child: pw.Text(r[0],
                          style: const pw.TextStyle(
                              fontSize: 10, color: PdfColors.grey600)),
                    ),
                    pw.Expanded(
                      child: pw.Text(r[1],
                          style: pw.TextStyle(
                              fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ),
                  ]),
                ))
            .toList(),
      ),
    );
  }

  List<pw.Widget> _buildNotesList(List<ProjectNote> notes) {
    final dateFormat = DateFormat('d MMM y · HH:mm');
    final widgets = <pw.Widget>[];
    for (var i = 0; i < notes.length; i++) {
      final note = notes[i];
      widgets.add(
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      dateFormat.format(note.createdAt),
                      style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.grey800),
                    ),
                  ),
                  if (note.tag != null && note.tag!.isNotEmpty)
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        borderRadius:
                            const pw.BorderRadius.all(pw.Radius.circular(8)),
                      ),
                      child: pw.Text(
                        note.tag!,
                        style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey800),
                      ),
                    ),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                note.content,
                style: const pw.TextStyle(fontSize: 11, lineSpacing: 2),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                note.isEdited
                    ? '${note.authorName} · Editada'
                    : note.authorName,
                style: const pw.TextStyle(
                    fontSize: 9, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
      );
    }
    return widgets;
  }

  /// Fetch image bytes from a URL
  static Future<Uint8List?> fetchImageBytes(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      // Ignore fetch errors
    }
    return null;
  }

  /// Generate PDF for a field-form submission (inspection / completion
  /// report / safety checklist, etc.).
  ///
  /// [imageBytesByFieldId] pre-fetched image bytes keyed by field id, for
  /// photo/file fields whose value points at an image URL. Same for
  /// signature bytes — pre-fetched by the caller.
  Future<Uint8List> generateFieldFormSubmissionPDF({
    required FieldFormSubmission submission,
    required FieldFormTemplate template,
    required Workspace workspace,
    String? taskTitle,
    String? projectName,
    Uint8List? logoBytes,
    Map<String, Uint8List>? imageBytesByFieldId,
    Uint8List? techSignatureBytes,
    Uint8List? supervisorSignatureBytes,
    Uint8List? customerSignatureBytes,
  }) async {
    final pdf = pw.Document(theme: await temaPdf());

    pw.ImageProvider? logoImage;
    if (logoBytes != null && logoBytes.isNotEmpty) {
      try {
        logoImage = pw.MemoryImage(logoBytes);
      } catch (_) {}
    }

    final images = <String, pw.ImageProvider>{};
    imageBytesByFieldId?.forEach((key, bytes) {
      try {
        images[key] = pw.MemoryImage(bytes);
      } catch (_) {}
    });

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (ctx) => [
          _buildFieldFormHeader(workspace, template, submission, logoImage),
          pw.SizedBox(height: 16),
          _buildFieldFormMeta(submission, taskTitle, projectName),
          pw.SizedBox(height: 16),
          _buildFieldFormResponses(template, submission, images),
          pw.SizedBox(height: 16),
          _buildFieldFormSignatures(
            submission,
            techSignatureBytes,
            supervisorSignatureBytes,
            customerSignatureBytes,
          ),
          if (submission.notes != null && submission.notes!.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text('Notas',
                style: pw.TextStyle(
                    fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text(submission.notes!, style: const pw.TextStyle(fontSize: 10)),
          ],
        ],
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(workspace.name,
                style: const pw.TextStyle(
                    fontSize: 8, color: PdfColors.grey500)),
            pw.Text('Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                style: const pw.TextStyle(
                    fontSize: 8, color: PdfColors.grey500)),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  pw.Widget _buildFieldFormHeader(
    Workspace workspace,
    FieldFormTemplate template,
    FieldFormSubmission submission,
    pw.ImageProvider? logoImage,
  ) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logoImage != null) ...[
              pw.Container(
                width: 80,
                height: 40,
                child: pw.Image(logoImage, fit: pw.BoxFit.contain),
              ),
              pw.SizedBox(height: 6),
            ],
            pw.Text(workspace.name,
                style: pw.TextStyle(
                    fontSize: 14, fontWeight: pw.FontWeight.bold)),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(template.name,
                style: pw.TextStyle(
                    fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text(template.category.displayName.toUpperCase(),
                style: const pw.TextStyle(
                    fontSize: 10, color: PdfColors.grey600)),
            pw.SizedBox(height: 4),
            pw.Text('Estado: ${submission.status.displayName}',
                style: const pw.TextStyle(fontSize: 10)),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildFieldFormMeta(
    FieldFormSubmission submission,
    String? taskTitle,
    String? projectName,
  ) {
    final rows = <List<String>>[];
    if (submission.filledByName != null) {
      rows.add(['Rellenado por', submission.filledByName!]);
    }
    if (submission.submittedAt != null) {
      rows.add([
        'Enviado',
        DateFormat('dd/MM/yyyy HH:mm').format(submission.submittedAt!),
      ]);
    }
    if (projectName != null && projectName.isNotEmpty) {
      rows.add(['Proyecto', projectName]);
    }
    if (taskTitle != null && taskTitle.isNotEmpty) {
      rows.add(['Tarea', taskTitle]);
    }
    if (rows.isEmpty) return pw.SizedBox.shrink();
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey300),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: rows
            .map((r) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Row(children: [
                    pw.SizedBox(
                      width: 80,
                      child: pw.Text(r[0],
                          style: const pw.TextStyle(
                              fontSize: 10, color: PdfColors.grey600)),
                    ),
                    pw.Expanded(
                      child: pw.Text(r[1],
                          style: pw.TextStyle(
                              fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ),
                  ]),
                ))
            .toList(),
      ),
    );
  }

  pw.Widget _buildFieldFormResponses(
    FieldFormTemplate template,
    FieldFormSubmission submission,
    Map<String, pw.ImageProvider> images,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Respuestas',
            style: pw.TextStyle(
                fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        ...template.fields.map((field) => _buildFieldFormFieldRow(
              field,
              submission.data[field.id],
              images[field.id],
            )),
      ],
    );
  }

  pw.Widget _buildFieldFormFieldRow(
    FormFieldDefinition field,
    dynamic value,
    pw.ImageProvider? image,
  ) {
    if (field.type == FormFieldType.section) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Divider(height: 1, color: PdfColors.grey400),
            pw.SizedBox(height: 4),
            pw.Text(field.label,
                style: pw.TextStyle(
                    fontSize: 12, fontWeight: pw.FontWeight.bold)),
            if (field.description != null && field.description!.isNotEmpty)
              pw.Text(field.description!,
                  style: const pw.TextStyle(
                      fontSize: 9, color: PdfColors.grey600)),
          ],
        ),
      );
    }

    if (field.type == FormFieldType.table) {
      final rows =
          (value as List?)?.cast<Map<String, dynamic>>() ?? [];
      final cols = field.columns ?? [];
      if (rows.isEmpty || cols.isEmpty) {
        return _pdfFieldLabelValue(field.label, '—');
      }
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(field.label,
                style: const pw.TextStyle(
                    fontSize: 9, color: PdfColors.grey600)),
            pw.SizedBox(height: 4),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration:
                      const pw.BoxDecoration(color: PdfColors.grey200),
                  children: cols
                      .map((c) => pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(c.label,
                                style: pw.TextStyle(
                                    fontSize: 9,
                                    fontWeight: pw.FontWeight.bold)),
                          ))
                      .toList(),
                ),
                ...rows.map((r) => pw.TableRow(
                      children: cols
                          .map((c) => pw.Padding(
                                padding: const pw.EdgeInsets.all(4),
                                child: pw.Text(
                                    r[c.key]?.toString() ?? '',
                                    style: const pw.TextStyle(fontSize: 9)),
                              ))
                          .toList(),
                    )),
              ],
            ),
          ],
        ),
      );
    }

    if ((field.type == FormFieldType.photo ||
            field.type == FormFieldType.file) &&
        image != null) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(field.label,
                style: const pw.TextStyle(
                    fontSize: 9, color: PdfColors.grey600)),
            pw.SizedBox(height: 4),
            pw.Container(
              height: 200,
              alignment: pw.Alignment.centerLeft,
              child: pw.Image(image, fit: pw.BoxFit.contain),
            ),
          ],
        ),
      );
    }

    return _pdfFieldLabelValue(
        field.label, _formatFieldValueForPdf(field, value));
  }

  pw.Widget _pdfFieldLabelValue(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label,
              style: const pw.TextStyle(
                  fontSize: 9, color: PdfColors.grey600)),
          pw.SizedBox(height: 2),
          pw.Text(value.isEmpty ? '—' : value,
              style: const pw.TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  String _formatFieldValueForPdf(FormFieldDefinition field, dynamic value) {
    if (value == null) return '';
    switch (field.type) {
      case FormFieldType.checkbox:
        return (value as bool? ?? false) ? 'Sí' : 'No';
      case FormFieldType.multiSelect:
        return ((value as List?)?.cast<String>() ?? []).join(', ');
      case FormFieldType.inspectionItem:
        switch (value as String?) {
          case 'pass':
            return 'Correcto';
          case 'fail':
            return 'Fallo';
          case 'na':
            return 'N/A';
          default:
            return '—';
        }
      case FormFieldType.rating:
        final r = (value as num?)?.toInt() ?? 0;
        return '$r / 5';
      case FormFieldType.file:
      case FormFieldType.photo:
        if (value is Map) return (value['fileName'] as String?) ?? 'Archivo';
        return value.toString();
      default:
        return value.toString();
    }
  }

  pw.Widget _buildFieldFormSignatures(
    FieldFormSubmission sub,
    Uint8List? techBytes,
    Uint8List? supBytes,
    Uint8List? custBytes,
  ) {
    final slots = <pw.Widget>[];
    pw.Widget slot(String role, FormSignatureSlot s, Uint8List? bytes) {
      pw.ImageProvider? img;
      if (bytes != null && bytes.isNotEmpty) {
        try {
          img = pw.MemoryImage(bytes);
        } catch (_) {}
      }
      return pw.Container(
        width: 170,
        margin: const pw.EdgeInsets.only(right: 8, bottom: 8),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(role,
                style: pw.TextStyle(
                    fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            if (img != null)
              pw.Container(
                  height: 50,
                  child: pw.Image(img, fit: pw.BoxFit.contain))
            else
              pw.Container(
                  height: 50,
                  alignment: pw.Alignment.center,
                  child: pw.Text('Sin firmar',
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey500))),
            pw.SizedBox(height: 4),
            if (s.isSigned) ...[
              pw.Text(s.signedByName ?? '',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text(s.formattedSignedAt,
                  style: const pw.TextStyle(
                      fontSize: 8, color: PdfColors.grey600)),
            ],
          ],
        ),
      );
    }

    if (sub.techSignature.isSigned) {
      slots.add(slot('Técnico', sub.techSignature, techBytes));
    }
    if (sub.supervisorSignature.isSigned) {
      slots.add(slot('Supervisor', sub.supervisorSignature, supBytes));
    }
    if (sub.customerSignature.isSigned) {
      slots.add(slot('Cliente', sub.customerSignature, custBytes));
    }
    if (slots.isEmpty) return pw.SizedBox.shrink();
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Firmas',
            style: pw.TextStyle(
                fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pw.Wrap(children: slots),
      ],
    );
  }

  // Share / download PDF (platform-aware)
  Future<void> sharePDF(Uint8List pdfBytes, String filename) async {
    await pdf_export.exportPdf(pdfBytes, filename);
  }
}
