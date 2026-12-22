enum DocumentStatus {
  draft,
  sent,
  viewed,
  signed,
  denied,
  changesRequested,
  pending,
  approved,
  responded,
  applied,
  notSelected,
  withdrawn,
}

extension DocumentStatusExtension on DocumentStatus {
  String get displayName {
    switch (this) {
      case DocumentStatus.draft:
        return 'Borrador';
      case DocumentStatus.sent:
        return 'Enviado';
      case DocumentStatus.viewed:
        return 'Visto';
      case DocumentStatus.signed:
        return 'Firmado';
      case DocumentStatus.denied:
        return 'Denegado';
      case DocumentStatus.changesRequested:
        return 'Cambios solicitados';
      case DocumentStatus.pending:
        return 'Pendiente de aprobación';
      case DocumentStatus.approved:
        return 'Aprobado';
      case DocumentStatus.responded:
        return 'Oferta recibida';
      case DocumentStatus.applied:
        return 'Aplicado';
      case DocumentStatus.notSelected:
        return 'No seleccionado';
      case DocumentStatus.withdrawn:
        return 'Retirado';
    }
  }

  /// The database value for this status (snake_case).
  String get dbValue {
    switch (this) {
      case DocumentStatus.changesRequested:
        return 'changes_requested';
      case DocumentStatus.notSelected:
        return 'not_selected';
      default:
        return name;
    }
  }

  /// Parse a database status string to enum value.
  static DocumentStatus fromDbValue(String? value) {
    if (value == null) return DocumentStatus.draft;
    if (value == 'changes_requested') return DocumentStatus.changesRequested;
    if (value == 'not_selected') return DocumentStatus.notSelected;
    return DocumentStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => DocumentStatus.draft,
    );
  }

  String get icon {
    switch (this) {
      case DocumentStatus.draft:
        return 'edit';
      case DocumentStatus.sent:
        return 'send';
      case DocumentStatus.viewed:
        return 'visibility';
      case DocumentStatus.signed:
        return 'check_circle';
      case DocumentStatus.denied:
        return 'cancel';
      case DocumentStatus.changesRequested:
        return 'edit_note';
      case DocumentStatus.pending:
        return 'hourglass_empty';
      case DocumentStatus.approved:
        return 'verified';
      case DocumentStatus.responded:
        return 'mark_email_read';
      case DocumentStatus.applied:
        return 'done_all';
      case DocumentStatus.notSelected:
        return 'block';
      case DocumentStatus.withdrawn:
        return 'do_not_disturb_on';
    }
  }
}
