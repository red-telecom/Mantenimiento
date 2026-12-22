const _etiquetas = <String, String>{
  'not_started': 'Sin empezar', 'in_progress': 'En curso', 'working_on_it': 'En ello', 'on_hold': 'En pausa', 'blocked': 'Bloqueado',
  'stuck': 'Atascado', 'complete': 'Terminado', 'completed': 'Terminado', 'done': 'Terminado', 'cancelled': 'Cancelado', 'canceled': 'Cancelado',
  'draft': 'Borrador', 'submitted': 'Enviado', 'sent': 'Enviado', 'viewed': 'Visto', 'signed': 'Firmado', 'approved': 'Aprobado',
  'rejected': 'Rechazado', 'denied': 'Denegado', 'pending': 'Pendiente', 'issued': 'Emitido', 'paid': 'Pagado', 'expired': 'Caducado',
  'awarded': 'Adjudicado', 'open': 'Abierto', 'closed': 'Cerrado', 'resolved': 'Resuelto', 'scheduled': 'Programado', 'passed': 'Superado',
  'failed': 'No superado', 'requires_followup': 'Requiere seguimiento', 'active': 'Activo', 'inactive': 'Inactivo', 'archived': 'Archivado',
  'lead': 'Posible', 'bidding': 'En oferta', 'proposal_sent': 'Propuesta enviada', 'lost': 'Perdido', 'returned': 'Devuelto', 'overdue': 'Vencido',
  'low': 'Baja', 'medium': 'Media', 'normal': 'Normal', 'high': 'Alta', 'urgent': 'Urgente', 'critical': 'Crítica',
  'pass': 'Correcto', 'fail': 'Fallo', 'na': 'No procede',
  'pre_construction': 'Previa al trabajo', 'progress': 'De seguimiento', 'punch': 'De remates', 'final': 'Final', 'safety': 'De seguridad',
  'quality': 'De calidad', 'code': 'Normativa', 'warranty': 'De garantía', 'other': 'Otros', 'workmanship': 'Ejecución', 'labor': 'Mano de obra',
  'materials': 'Materiales', 'equipment': 'Equipos', 'manufacturer': 'Del fabricante', 'extended': 'Ampliada',
  'available': 'Disponible', 'assigned': 'Asignado', 'maintenance': 'En mantenimiento', 'retired': 'Retirado',
  'contractor': 'Contratista', 'client': 'Cliente', 'witness': 'Testigo',
  'project': 'Proyecto', 'task': 'Tarea', 'customer': 'Cliente', 'vendor': 'Contrata', 'user': 'Usuario', 'document': 'Documento',
  'work_order': 'Orden de trabajo', 'purchase_order': 'Pedido de compra', 'change_order': 'Modificación de contrato', 'invoice': 'Factura',
  'progress_invoice': 'Factura parcial', 'quotation': 'Presupuesto', 'bill': 'Factura de proveedor', 'expense': 'Gasto', 'credit': 'Abono',
  'deposit': 'Anticipo', 'refund': 'Reembolso', 'vendor_credit': 'Abono de proveedor', 'vendor_refund': 'Reembolso de proveedor',
  'observation': 'Observación', 'instruction': 'Instrucción', 'update': 'Novedad', 'issue': 'Problema', 'resolution': 'Solución',
  'each': 'ud.', 'meter': 'm', 'box': 'caja', 'case': 'cajón', 'gallon': 'galón', 'liter': 'litro', 'sqft': 'pie²', 'sqm': 'm²', 'lbs': 'lb', 'kg': 'kg', 'roll': 'rollo',
  'request_for_bid': 'Solicitud de oferta', 'bid_request': 'Solicitud de oferta', 'service_agreement': 'Contrato de servicio', 'custom': 'Personalizado',
};

/// Texto en castellano de un valor interno (`in_progress`, `purchaseOrder`…).
/// Si no se conoce, devuelve el propio valor con espacios y mayúscula inicial.
String etiqueta(String valor) {
  if (valor.isEmpty) return valor;
  final clave = valor
      .replaceAllMapped(RegExp('([a-z])([A-Z])'), (m) => '${m[1]}_${m[2]}')
      .replaceAll(' ', '_')
      .toLowerCase();
  final libre = valor.replaceAll('_', ' ');
  return _etiquetas[clave] ?? '${libre[0].toUpperCase()}${libre.substring(1)}';
}
