enum FormFieldType {
  text,
  email,
  phone,
  textarea,
  number,
  date,
  select,
  multiSelect,
  checkbox,
  file,
  address,
  // Field-form specific types
  photo,
  inspectionItem,
  rating,
  datetime,
  // Layout & structure
  section,
  table,
  time,
}

extension FormFieldTypeExtension on FormFieldType {
  String get displayName {
    switch (this) {
      case FormFieldType.text:
        return 'Texto';
      case FormFieldType.email:
        return 'Correo';
      case FormFieldType.phone:
        return 'Teléfono';
      case FormFieldType.textarea:
        return 'Texto largo';
      case FormFieldType.number:
        return 'Número';
      case FormFieldType.date:
        return 'Fecha';
      case FormFieldType.select:
        return 'Lista desplegable';
      case FormFieldType.multiSelect:
        return 'Selección múltiple';
      case FormFieldType.checkbox:
        return 'Casilla de verificación';
      case FormFieldType.file:
        return 'Subida de archivo';
      case FormFieldType.address:
        return 'Dirección';
      case FormFieldType.photo:
        return 'Foto';
      case FormFieldType.inspectionItem:
        return 'Elemento de inspección';
      case FormFieldType.rating:
        return 'Valoración';
      case FormFieldType.datetime:
        return 'Fecha y hora';
      case FormFieldType.section:
        return 'Encabezado de sección';
      case FormFieldType.table:
        return 'Tabla';
      case FormFieldType.time:
        return 'Hora';
    }
  }

  String get icon {
    switch (this) {
      case FormFieldType.text:
        return 'text_fields';
      case FormFieldType.email:
        return 'email';
      case FormFieldType.phone:
        return 'phone';
      case FormFieldType.textarea:
        return 'notes';
      case FormFieldType.number:
        return 'numbers';
      case FormFieldType.date:
        return 'calendar_today';
      case FormFieldType.select:
        return 'arrow_drop_down_circle';
      case FormFieldType.multiSelect:
        return 'checklist';
      case FormFieldType.checkbox:
        return 'check_box';
      case FormFieldType.file:
        return 'attach_file';
      case FormFieldType.address:
        return 'location_on';
      case FormFieldType.photo:
        return 'photo_camera';
      case FormFieldType.inspectionItem:
        return 'fact_check';
      case FormFieldType.rating:
        return 'star';
      case FormFieldType.datetime:
        return 'schedule';
      case FormFieldType.section:
        return 'title';
      case FormFieldType.table:
        return 'table_chart';
      case FormFieldType.time:
        return 'access_time';
    }
  }
}
