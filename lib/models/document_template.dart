import 'package:cloud_firestore/cloud_firestore.dart';
import 'document_type.dart';
import 'template_category.dart';

class DocumentTemplate {
  final String id;
  final String workspaceId;
  final String name;
  final DocumentType type;
  final String markdownContent;
  final bool isDefault;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  DocumentTemplate({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.type,
    required this.markdownContent,
    this.isDefault = false,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Get the category this template belongs to
  TemplateCategory get category => type.category;

  factory DocumentTemplate.fromJson(Map<String, dynamic> json, String id) {
    return DocumentTemplate(
      id: id,
      workspaceId: json['workspaceId'] as String,
      name: json['name'] as String,
      type: DocumentTypeExtension.fromStoredValue(json['type'] as String?),
      markdownContent: json['markdownContent'] as String? ?? '',
      isDefault: json['isDefault'] as bool? ?? false,
      createdBy: json['createdBy'] as String,
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'workspaceId': workspaceId,
      'name': name,
      'type': type.name,
      'markdownContent': markdownContent,
      'isDefault': isDefault,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    try {
      final dynamic dynamicValue = value;
      final dynamic maybeDate = dynamicValue?.toDate();
      if (maybeDate is DateTime) return maybeDate;
    } catch (_) {
      // Ignore and fallback to now.
    }
    return DateTime.now();
  }

  DocumentTemplate copyWith({
    String? id,
    String? workspaceId,
    String? name,
    DocumentType? type,
    String? markdownContent,
    bool? isDefault,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DocumentTemplate(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      name: name ?? this.name,
      type: type ?? this.type,
      markdownContent: markdownContent ?? this.markdownContent,
      isDefault: isDefault ?? this.isDefault,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Default templates for each document type
  static String getDefaultTemplate(DocumentType type) {
    switch (type) {
      // ============ CUSTOMER ORDER TEMPLATES ============

      case DocumentType.changeOrder:
        return '''# Modificación de contrato {{changeOrder.number}}

**{{project_terminology}}:** {{project.name}}
**Importe original del contrato:** {{contract.originalAmount}} €

---

## Descripción del cambio

{{changeOrder.description}}

---

{{#if pricing}}## Impacto en el coste

| Descripción | Importe |
|-------------|--------|
{{#lineItems}}
| {{description}} | {{amount}} € |
{{/lineItems}}

**Total de la modificación:** {{changeOrder.total}} €
**Nuevo total del contrato:** {{contract.newTotal}} €

---

{{/if}}## Autorización

**Firma del cliente:** ______________________ **Fecha:** __________

**Firma de la contrata:** ______________________ **Fecha:** __________
''';

      case DocumentType.equipmentRental:
        return '''# Contrato de alquiler de equipos

**Contrato n.º:** {{rental.number}}

---

## Detalles de los equipos

| Equipo | N.º de serie | Tarifa diaria | Periodo de alquiler |
|-----------|----------|------------|---------------|
{{#equipment}}
| {{name}} | {{serialNumber}} | {{dailyRate}} € | {{rentalDays}} días |
{{/equipment}}

**Fecha de inicio:** {{rental.startDate}}
**Fecha de fin:** {{rental.endDate}}

---

## Coste total del alquiler: {{rental.total}} €

---

## Términos y condiciones

1. El arrendatario se compromete a devolver el equipo en el mismo estado
2. El arrendatario es responsable de cualquier daño durante el periodo de alquiler
3. Las devoluciones fuera de plazo generarán cargos diarios adicionales

---

**Firma del arrendatario:** ______________________ **Fecha:** __________
''';

      case DocumentType.inspectionForm:
        return '''# Formulario de inspección inicial

**Inspección n.º:** {{inspection.number}}
**{{project_terminology}}:** {{project.name}}

---

## Lista de comprobación de la inspección

{{#inspectionItems}}
- [ ] {{item}} - {{status}}
  - Notas: {{notes}}
{{/inspectionItems}}

---

## Fotos

{{inspection.photoNotes}}

---

## Notas del inspector

{{inspection.notes}}

---

## Resumen y recomendaciones

{{inspection.recommendations}}

---

**Inspector:** {{inspector.name}}
**Firma:** ______________________ **Fecha:** __________
''';

      case DocumentType.quotation:
        return '''# Oferta {{quote.number}}

**{{project_terminology}}:** {{project.name}}

---

## Alcance

{{quote.description}}

---

## Términos y condiciones

1. Esta oferta es válida durante 30 días desde la fecha indicada arriba.
2. Condiciones de pago: 50% por adelantado y 50% a la finalización.
3. Los trabajos comenzarán en un plazo de 5 días laborables desde la aceptación.

---

**Aceptada por:** ______________________ **Fecha:** __________
''';

      case DocumentType.selections:
        return '''# Formulario de selecciones

**{{project_terminology}}:** {{project.name}}

---

{{#if pricing}}## Selecciones

{{#categories}}
### {{categoryName}}

| Artículo | Selección | Precio |
|------|-----------|-------|
{{#items}}
| {{itemName}} | {{selection}} | {{price}} € |
{{/items}}

{{/categories}}

---

## Valor total de las selecciones: {{selections.total}} €

---

{{/if}}## Notas

{{selections.notes}}

---

**Aprobación del cliente:** ______________________ **Fecha:** __________
''';

      case DocumentType.serviceAgreement:
        return '''# Contrato de servicios

**Contrato n.º:** {{agreement.number}}

---

## Servicios

{{agreement.servicesDescription}}

---

{{#if pricing}}## Precios

| Servicio | Frecuencia | Precio |
|---------|-----------|-------|
{{#services}}
| {{name}} | {{frequency}} | {{price}} € |
{{/services}}

---

{{/if}}## Condiciones

**Duración del contrato:** {{agreement.duration}}
**Condiciones de pago:** {{agreement.paymentTerms}}

---

## Política de cancelación

{{agreement.cancellationPolicy}}

---

**Firma del cliente:** ______________________ **Fecha:** __________

**Firma del prestador:** ______________________ **Fecha:** __________
''';

      case DocumentType.workAuthEmergency:
        return '''# Autorización de trabajo: urgencia

**Autorización n.º:** {{auth.number}}
**Hora:** {{date.time}}

---

## SERVICIO URGENTE

---

## Naturaleza de la urgencia

{{auth.emergencyDescription}}

---

## Trabajo autorizado

{{auth.workDescription}}

---

## Horquilla de coste estimado: {{auth.minEstimate}} € - {{auth.maxEstimate}} €

*El coste final puede variar según las condiciones reales que se encuentren.*

---

## Autorización

Autorizo a {{workspace.name}} a realizar el trabajo urgente descrito arriba.

**Firma del cliente:** ______________________ **Fecha:** __________

**Técnico:** {{technician.name}}
''';

      case DocumentType.workAuthRestoration:
        return '''# Autorización de trabajo: restauración

**Autorización n.º:** {{auth.number}}

---

## Valoración de daños

{{auth.damageDescription}}

---

## Alcance de la restauración

{{#restorationItems}}
- {{item}}
{{/restorationItems}}

---

## Coste estimado: {{auth.estimate}} €

---

## Autorización

Autorizo a {{workspace.name}} a realizar los trabajos de restauración descritos.

**Firma del propietario del inmueble:** ______________________ **Fecha:** __________

**Perito del seguro (si procede):** ______________________ **Fecha:** __________
''';

      case DocumentType.workAuthServices:
        return '''# Autorización de trabajo: servicios y reparaciones

**Autorización n.º:** {{auth.number}}

---

## Trabajo a realizar

{{auth.workDescription}}

---

## Materiales

| Material | Cantidad | Coste |
|----------|----------|------|
{{#materials}}
| {{name}} | {{quantity}} | {{cost}} € |
{{/materials}}

---

{{#if pricing}}## Mano de obra: {{auth.laborCost}} €
## Total de materiales: {{auth.materialsTotal}} €
## **Presupuesto total:** {{auth.total}} €

---

{{/if}}## Autorización

**Firma del cliente:** ______________________ **Fecha:** __________
''';

      case DocumentType.workOrder:
        return '''# Orden de trabajo {{workOrder.number}}

**{{project_terminology}}:** {{project.name}}

---

## Descripción del trabajo

{{workOrder.description}}

---

## Tareas

{{#tasks}}
- [ ] {{name}} - {{description}}
{{/tasks}}

---

## Materiales necesarios

| Artículo | Cantidad | Notas |
|------|----------|-------|
{{#materials}}
| {{name}} | {{quantity}} | {{notes}} |
{{/materials}}

---

## Autorización

**Firma del cliente:** ______________________ **Fecha:** __________

**Técnico:** {{assignee.name}}
''';

      case DocumentType.workOrderEmergency:
        return '''# Orden de trabajo: servicio urgente

**Orden de trabajo n.º:** {{workOrder.number}}
**Hora de recepción:** {{workOrder.timeReceived}}

---

## PRIORIDAD: URGENCIA

---

## Descripción de la urgencia

{{workOrder.emergencyDescription}}

---

## Acciones inmediatas necesarias

{{#actions}}
- [ ] {{action}}
{{/actions}}

---

## Técnico asignado: {{technician.name}}
## Hora de salida del técnico: {{workOrder.dispatchTime}}

---

## Notas de finalización

{{workOrder.completionNotes}}

---

**Firma del técnico:** ______________________ **Fecha:** __________
''';

      case DocumentType.workOrderMaintenance:
        return '''# Orden de trabajo: mantenimiento

**Orden de trabajo n.º:** {{workOrder.number}}
**Fecha planificada:** {{workOrder.scheduledDate}}
**Equipo/sistema:** {{equipment.name}}

---

## Lista de comprobación de mantenimiento

{{#maintenanceItems}}
- [ ] {{item}} - {{status}}
{{/maintenanceItems}}

---

## Repuestos utilizados

| Repuesto | Cantidad |
|------|----------|
{{#parts}}
| {{name}} | {{quantity}} |
{{/parts}}

---

## Notas del técnico

{{workOrder.notes}}

---

## Próximo mantenimiento planificado: {{workOrder.nextScheduled}}

---

**Técnico:** {{technician.name}}
**Firma:** ______________________ **Fecha:** __________
''';

      // ============ CUSTOMER INVOICE TEMPLATES ============

      case DocumentType.credit:
        return '''# Nota de abono {{credit.number}}

**Factura original n.º:** {{credit.originalInvoice}}

---

{{#if pricing}}## Detalles del abono

| Descripción | Importe |
|-------------|--------|
{{#lineItems}}
| {{description}} | {{amount}} € |
{{/lineItems}}

---

**Total del abono:** {{credit.total}} €

---

{{/if}}## Motivo del abono

{{credit.reason}}

---

Este abono se aplicará a tu cuenta.
''';

      case DocumentType.deposit:
        return '''# Recibo de anticipo {{deposit.number}}

---

## Detalles del anticipo

**{{project_terminology}}:** {{project.name}}
**Importe total del contrato:** {{contract.total}} €
**Importe del anticipo:** {{deposit.amount}} €
**Saldo pendiente:** {{contract.balance}} €

---

## Forma de pago: {{deposit.paymentMethod}}

---

Gracias por tu anticipo. Los trabajos comenzarán según lo planificado.

---

**Recibido por:** ______________________ **Fecha:** __________
''';

      case DocumentType.invoice:
        return '''# Factura {{invoice.number}}

**{{project_terminology}}:** {{project.name}}
{{#if project.purchaseOrderNumber}}**Pedido de compra:** {{project.purchaseOrderNumber}}
{{/if}}
---

{{#if pricing}}## Conceptos

| Descripción | Cant. | Precio | Importe |
|-------------|-----|------|--------|
{{#lineItems}}
| {{description}} | {{quantity}} | {{rate}} € | {{amount}} € |
{{/lineItems}}

---

**Subtotal:** {{invoice.subtotal}} €
**Impuesto ({{invoice.taxPercent}}%):** {{invoice.taxAmount}} €
**Total:** {{invoice.total}} €

---

{{/if}}### Condiciones de pago
El pago vence a los 30 días de la fecha de la factura.

Gracias por tu confianza.
''';

      case DocumentType.progressInvoice:
        return '''# Certificación parcial {{invoice.number}}

**{{project_terminology}}:** {{project.name}}
{{#if project.purchaseOrderNumber}}**Pedido de compra:** {{project.purchaseOrderNumber}}
{{/if}}**Periodo de facturación:** {{invoice.billingPeriod}}

---

## Resumen del avance

**Valor total del contrato:** {{contract.total}} €
**Facturado anteriormente:** {{invoice.previousBillings}} €
**Esta factura:** {{invoice.currentAmount}} €
**Total facturado hasta la fecha:** {{invoice.totalBilled}} €
**Pendiente:** {{contract.remaining}} €

---

{{#if pricing}}## Trabajo realizado en este periodo

| Descripción | % completado | Importe |
|-------------|------------|--------|
{{#lineItems}}
| {{description}} | {{percentComplete}}% | {{amount}} € |
{{/lineItems}}

---

**Importe a pagar:** {{invoice.total}} €
**Fecha límite:** {{invoice.dueDate}}
{{/if}}''';

      case DocumentType.refund:
        return '''# Reembolso {{refund.number}}

**Operación original:** {{refund.originalTransaction}}

---

{{#if pricing}}## Detalles del reembolso

| Descripción | Importe |
|-------------|--------|
{{#lineItems}}
| {{description}} | {{amount}} € |
{{/lineItems}}

---

**Total del reembolso:** {{refund.total}} €

---

{{/if}}## Forma de reembolso: {{refund.method}}

---

## Motivo del reembolso

{{refund.reason}}
''';

      // ============ VENDOR ORDER TEMPLATES ============

      case DocumentType.purchaseOrder:
        return '''# Pedido de compra {{po.number}}

**Fecha de entrega:** {{po.deliveryDate}}

---

{{#if pricing}}## Detalles del pedido

| Artículo | Cantidad | Precio unitario | Total |
|------|----------|------------|-------|
{{#lineItems}}
| {{description}} | {{quantity}} | {{unitPrice}} € | {{total}} € |
{{/lineItems}}

---

**Subtotal:** {{po.subtotal}} €
**Impuesto:** {{po.tax}} €
**Total:** {{po.total}} €

---

{{/if}}## Dirección de envío
{{po.shippingAddress}}

## Notas
{{po.notes}}

---

**Autorizado por:** ______________________ **Fecha:** __________
''';

      case DocumentType.requestForBid:
        return '''# Petición de oferta

**Petición n.º:** {{rfb.number}}
**{{project_terminology}}:** {{project.name}}

---

## Alcance del trabajo

{{rfb.scopeOfWork}}

---

## Precios solicitados

Indica el precio de tu oferta para cada partida. Deja en blanco las que no puedas ofertar.

| Descripción | Cant. | Unidad | Precio ofertado | Total ofertado |
|-------------|-----|------|-----------|-----------|
{{#lineItems}}
| {{description}} | {{quantity}} | {{unit}} |  |  |
{{/lineItems}}

---

## Requisitos

{{#requirements}}
- {{requirement}}
{{/requirements}}

---

## Instrucciones para enviar la oferta

Envía tu oferta a:
{{workspace.name}}
{{workspace.email}}

Incluye:
- Plazos
- Referencias
- Certificados de seguro

---

**Fecha límite para preguntas:** {{rfb.questionsDueDate}}
**Contacto:** {{rfb.contact}}
''';

      // ============ VENDOR BILL TEMPLATES ============

      case DocumentType.bill:
        return '''# Factura recibida {{bill.number}}

---

{{#if pricing}}## Conceptos

| Descripción | Importe |
|-------------|--------|
{{#lineItems}}
| {{description}} | {{amount}} € |
{{/lineItems}}

---

**Total:** {{bill.total}} €

---

{{/if}}**Estado del pago:** {{bill.status}}
''';

      case DocumentType.vendorCredit:
        return '''# Abono de contrata {{credit.number}}

**Factura recibida original n.º:** {{credit.originalBill}}

---

{{#if pricing}}## Detalles del abono

| Descripción | Importe |
|-------------|--------|
{{#lineItems}}
| {{description}} | {{amount}} € |
{{/lineItems}}

---

**Total del abono:** {{credit.total}} €

---

{{/if}}## Motivo

{{credit.reason}}
''';

      case DocumentType.expense:
        return '''# Informe de gastos

**Empleado:** {{user.name}}
**{{project_terminology}}:** {{project.name}}

---

{{#if pricing}}## Gastos

| Fecha | Descripción | Categoría | Importe |
|------|-------------|----------|--------|
{{#expenses}}
| {{date}} | {{description}} | {{category}} | {{amount}} € |
{{/expenses}}

---

**Total de gastos:** {{expense.total}} €

---

{{/if}}## Aprobación

**Enviado por:** {{user.name}}
**Aprobado por:** ______________________
**Fecha:** __________
''';

      case DocumentType.vendorRefund:
        return '''# Reembolso de contrata {{refund.number}}

**Operación original:** {{refund.originalTransaction}}

---

{{#if pricing}}## Detalles del reembolso

| Descripción | Importe |
|-------------|--------|
{{#lineItems}}
| {{description}} | {{amount}} € |
{{/lineItems}}

---

**Total del reembolso:** {{refund.total}} €

---

{{/if}}## Motivo

{{refund.reason}}
''';

      case DocumentType.aiaPayApp:
        return '''# Solicitud de pago AIA (G702 / G703)

**Proyecto:** {{project.name}}
**Número de solicitud:** {{payApp.number}}
**Fecha de solicitud:** {{document.date}}
**Periodo hasta:** {{payApp.periodTo}}

---

## G702 — Solicitud y certificación de pago

| | Importe |
|---|---:|
| 1. Importe original del contrato | {{payApp.originalContractSum}} |
| 2. Variación neta por modificaciones de contrato | {{payApp.netChangeByCO}} |
| 3. Importe del contrato hasta la fecha (línea 1 + 2) | {{payApp.contractSumToDate}} |
| 4. Total ejecutado y acopiado hasta la fecha | {{payApp.totalCompletedAndStored}} |
| 5. Retención | {{payApp.retainage}} |
| 6. Total devengado menos retención | {{payApp.totalEarnedLessRetainage}} |
| 7. Menos certificaciones de pago anteriores | {{payApp.lessPreviousCertificates}} |
| 8. Pago actual a abonar | {{payApp.currentPaymentDue}} |
| 9. Saldo hasta la finalización, incluida la retención | {{payApp.balanceToFinish}} |

---

## G703 — Hoja de continuación (cuadro de precios)

Este documento se genera y se edita en el editor específico de solicitudes
de pago AIA. Al seleccionar esta plantilla se abrirá ese editor para que el
resumen G702 y las partidas del cuadro de precios G703 sigan sincronizados.
''';

      case DocumentType.aiaContract:
        return '''# Contrato AIA (A101 / A102)

**{{project_terminology}}:** {{project.name}}
**Fecha del contrato:** {{date.today}}

---

## Partes

**Propiedad:** {{customer.name}}
{{customer.address}}

**Contrata:** {{workspace.name}}
{{workspace.address}}

---

## Artículo 1 — El trabajo objeto de este contrato

La contrata ejecutará íntegramente el trabajo descrito en los documentos contractuales para el {{project_terminology}} identificado arriba.

---

{{#if pricing}}## Artículo 2 — Importe del contrato

La propiedad pagará a la contrata el importe del contrato por su ejecución.

| Descripción | Cant. | Precio | Importe |
|-------------|-----|------|--------|
{{#lineItems}}
| {{description}} | {{quantity}} | {{rate}} € | {{amount}} € |
{{/lineItems}}

---

**Subtotal:** {{invoice.subtotal}} €
**Impuesto ({{invoice.taxPercent}}%):** {{invoice.taxAmount}} €
**Importe del contrato:** {{invoice.total}} €

---

{{/if}}## Artículo 3 — Fecha de inicio y de terminación sustancial

La fecha de inicio del trabajo y la de terminación sustancial serán las establecidas en los documentos contractuales.

---

## Artículo 4 — Pagos parciales

Los pagos parciales y el pago final se realizarán conforme a las solicitudes de pago AIA G702/G703.

---

**Firma de la propiedad:** ______________________ **Fecha:** __________

**Firma de la contrata:** ______________________ **Fecha:** __________
''';

      case DocumentType.custom:
        return '''# Título del documento

---

## Contenido

Escribe aquí el contenido...

---

**Firma:** ______________________ **Fecha:** __________
''';
    }
  }
}
