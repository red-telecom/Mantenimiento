import 'package:csv/csv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'budget_export_io.dart' if (dart.library.html) 'budget_export_web.dart'
    as platform_export;

enum RawDataExportType {
  projects,
  catalog,
  tasks,
  customers,
}

extension RawDataExportTypeX on RawDataExportType {
  String get label {
    switch (this) {
      case RawDataExportType.projects:
        return 'Proyectos';
      case RawDataExportType.catalog:
        return 'Catálogo';
      case RawDataExportType.tasks:
        return 'Tareas';
      case RawDataExportType.customers:
        return 'Clientes';
    }
  }

  String get filePrefix {
    switch (this) {
      case RawDataExportType.projects:
        return 'projects_raw';
      case RawDataExportType.catalog:
        return 'catalog_raw';
      case RawDataExportType.tasks:
        return 'tasks_raw';
      case RawDataExportType.customers:
        return 'customers_raw';
    }
  }

  String get templateFilePrefix {
    switch (this) {
      case RawDataExportType.projects:
        return 'projects_import_template';
      case RawDataExportType.catalog:
        return 'catalog_import_template';
      case RawDataExportType.tasks:
        return 'tasks_import_template';
      case RawDataExportType.customers:
        return 'customers_import_template';
    }
  }
}

class RawDataExportService {
  final SupabaseClient _supabase = Supabase.instance.client;
  static const int _pageSize = 1000;

  Future<void> exportType({
    required RawDataExportType type,
    required String workspaceId,
  }) async {
    final csv = await _buildCsv(type: type, workspaceId: workspaceId);
    await platform_export.exportCsv(
      csv.content,
      csv.fileName,
      'MantenimientoRed: exportación de ${type.label}',
    );
  }

  Future<void> exportAll(String workspaceId) async {
    final files = <MapEntry<String, String>>[];
    for (final type in RawDataExportType.values) {
      final csv = await _buildCsv(type: type, workspaceId: workspaceId);
      files.add(MapEntry(csv.fileName, csv.content));
    }

    await platform_export.exportMultipleCsv(
      files,
      'MantenimientoRed: exportación de datos sin procesar',
      'Exportaciones CSV sin procesar de proyectos, catálogo, tareas y clientes.',
    );
  }

  Future<void> exportTemplateType(RawDataExportType type) async {
    final csv = _buildTemplateCsv(type);
    await platform_export.exportCsv(
      csv.content,
      csv.fileName,
      'MantenimientoRed: plantilla de importación de ${type.label}',
    );
  }

  Future<void> exportAllTemplates() async {
    final files = <MapEntry<String, String>>[];
    for (final type in RawDataExportType.values) {
      final csv = _buildTemplateCsv(type);
      files.add(MapEntry(csv.fileName, csv.content));
    }
    await platform_export.exportMultipleCsv(
      files,
      'Plantillas de importación de MantenimientoRed',
      'Plantillas CSV con encabezados y filas de ejemplo para proyectos, catálogo, tareas y clientes.',
    );
  }

  List<CsvColumnGuide> getColumnGuide(RawDataExportType type) {
    switch (type) {
      case RawDataExportType.projects:
        return const [
          CsvColumnGuide('id', 'Identificador único del proyecto en MantenimientoRed.'),
          CsvColumnGuide('name', 'Nombre del proyecto que se muestra en la app.'),
          CsvColumnGuide(
            'status',
            'Etapa del proyecto (bidding, active, complete).',
          ),
          CsvColumnGuide('customer_id', 'ID del cliente vinculado (client_id).'),
          CsvColumnGuide('customer_name', 'Nombre legible del cliente o empresa.'),
          CsvColumnGuide('address', 'Dirección del emplazamiento del proyecto.'),
          CsvColumnGuide(
            'start_date',
            'Fecha y hora previstas de inicio del proyecto (ISO).',
          ),
          CsvColumnGuide(
            'target_completion_date',
            'Fecha y hora previstas de finalización (ISO).',
          ),
          CsvColumnGuide('created_at', 'Marca de tiempo de creación del registro (ISO UTC).'),
          CsvColumnGuide('updated_at', 'Marca de tiempo de la última actualización (ISO UTC).'),
        ];
      case RawDataExportType.catalog:
        return const [
          CsvColumnGuide('id', 'Identificador único del artículo del catálogo.'),
          CsvColumnGuide('name', 'Nombre del artículo del catálogo.'),
          CsvColumnGuide('description', 'Descripción del artículo del catálogo.'),
          CsvColumnGuide('sku', 'SKU o código usado para las búsquedas.'),
          CsvColumnGuide('category', 'Etiqueta de la categoría del catálogo.'),
          CsvColumnGuide('unit', 'Etiqueta de la unidad para el precio.'),
          CsvColumnGuide('base_cost', 'Coste predeterminado por unidad.'),
          CsvColumnGuide('default_price', 'Precio de venta predeterminado por unidad.'),
          CsvColumnGuide('markup', 'Porcentaje de margen sobre coste de este artículo.'),
          CsvColumnGuide('margin', 'Porcentaje de margen de este artículo.'),
          CsvColumnGuide('taxable', 'Indica si el artículo está sujeto a impuestos (true/false).'),
          CsvColumnGuide(
            'cost_type_name',
            'Etiqueta opcional del tipo de coste interno.',
          ),
          CsvColumnGuide(
            'cost_code_name',
            'Etiqueta opcional del código de coste interno.',
          ),
          CsvColumnGuide('image_url', 'URL opcional de la imagen de referencia.'),
          CsvColumnGuide('item_type', 'Tipo de elemento en la jerarquía.'),
          CsvColumnGuide('parent_id', 'ID del artículo superior del catálogo.'),
          CsvColumnGuide('hierarchy_level', 'Profundidad en la jerarquía del catálogo.'),
          CsvColumnGuide(
            'sort_order',
            'Orden entre elementos del mismo grupo superior.',
          ),
          CsvColumnGuide('created_at', 'Marca de tiempo de creación del registro (ISO UTC).'),
          CsvColumnGuide('updated_at', 'Marca de tiempo de la última actualización (ISO UTC).'),
        ];
      case RawDataExportType.tasks:
        return const [
          CsvColumnGuide('id', 'Identificador único de la tarea.'),
          CsvColumnGuide('project_id', 'ID del proyecto al que pertenece.'),
          CsvColumnGuide('project_name', 'Nombre legible del proyecto.'),
          CsvColumnGuide('title', 'Título de la tarea.'),
          CsvColumnGuide(
            'status',
            'Estado de la tarea (not_started, working_on_it, done, stuck).',
          ),
          CsvColumnGuide('priority', 'Prioridad de la tarea (low, medium, high).'),
          CsvColumnGuide('assignee_id', 'ID del usuario responsable principal.'),
          CsvColumnGuide('assignee_name', 'Nombre o correo del usuario responsable principal.'),
          CsvColumnGuide('due_date', 'Fecha y hora límite de la tarea (ISO).'),
          CsvColumnGuide('start_date', 'Fecha y hora de inicio de la tarea (ISO).'),
          CsvColumnGuide('completed_at', 'Marca de tiempo de finalización de la tarea (ISO).'),
          CsvColumnGuide('progress', 'Porcentaje de avance de la tarea (0-100).'),
          CsvColumnGuide('estimated_hours', 'Duración estimada en horas.'),
          CsvColumnGuide('created_at', 'Marca de tiempo de creación del registro (ISO UTC).'),
          CsvColumnGuide('updated_at', 'Marca de tiempo de la última actualización (ISO UTC).'),
        ];
      case RawDataExportType.customers:
        return const [
          CsvColumnGuide('id', 'Identificador único del cliente.'),
          CsvColumnGuide('company_name', 'Nombre de la empresa cliente.'),
          CsvColumnGuide('customer_type', 'Clasificación del tipo de cliente.'),
          CsvColumnGuide('primary_contact_name', 'Nombre completo del contacto principal.'),
          CsvColumnGuide(
            'primary_contact_email',
            'Correo del contacto principal.',
          ),
          CsvColumnGuide(
            'primary_contact_phone',
            'Teléfono del contacto principal.',
          ),
          CsvColumnGuide('address', 'Dirección postal.'),
          CsvColumnGuide('city', 'Localidad.'),
          CsvColumnGuide('state', 'Provincia.'),
          CsvColumnGuide('zip_code', 'Código postal.'),
          CsvColumnGuide('is_active', 'Indica si el cliente está activo (true/false).'),
          CsvColumnGuide('created_at', 'Marca de tiempo de creación del registro (ISO UTC).'),
          CsvColumnGuide('updated_at', 'Marca de tiempo de la última actualización (ISO UTC).'),
        ];
    }
  }

  List<RawDataExportType> get exportTypes => RawDataExportType.values;

  Future<_CsvExport> _buildCsv({
    required RawDataExportType type,
    required String workspaceId,
  }) async {
    switch (type) {
      case RawDataExportType.projects:
        return _buildProjectsCsv(workspaceId);
      case RawDataExportType.catalog:
        return _buildCatalogCsv(workspaceId);
      case RawDataExportType.tasks:
        return _buildTasksCsv(workspaceId);
      case RawDataExportType.customers:
        return _buildCustomersCsv(workspaceId);
    }
  }

  _CsvExport _buildTemplateCsv(RawDataExportType type) {
    final headers = getColumnGuide(type).map((c) => c.column).toList();
    final sample = _sampleTemplateRow(type);
    final rows = <List<dynamic>>[headers, sample];

    return _CsvExport(
      fileName: '${type.templateFilePrefix}_${_timestampTag()}.csv',
      content: const ListToCsvConverter().convert(rows),
    );
  }

  Future<_CsvExport> _buildProjectsCsv(String workspaceId) async {
    final rows = await _fetchWorkspaceRows(
      table: 'projects',
      workspaceId: workspaceId,
      select:
          'id,name,status,client_id,customer_name,address,start_date,target_completion_date,created_at,updated_at',
      orderBy: const ['updated_at'],
    );

    const headers = [
      'id',
      'name',
      'status',
      'customer_id',
      'customer_name',
      'address',
      'start_date',
      'target_completion_date',
      'created_at',
      'updated_at',
    ];

    final csvRows = <List<dynamic>>[
      headers,
      ...rows.map(
        (row) => [
          _csvValue(row['id']),
          _csvValue(row['name']),
          _csvValue(row['status']),
          _csvValue(row['client_id']),
          _csvValue(row['customer_name']),
          _csvValue(row['address']),
          _csvValue(row['start_date']),
          _csvValue(row['target_completion_date']),
          _csvValue(row['created_at']),
          _csvValue(row['updated_at']),
        ],
      ),
    ];

    return _CsvExport(
      fileName: _fileNameFor(RawDataExportType.projects),
      content: const ListToCsvConverter().convert(csvRows),
    );
  }

  Future<_CsvExport> _buildCatalogCsv(String workspaceId) async {
    final rows = await _fetchWorkspaceRows(
      table: 'catalog_items',
      workspaceId: workspaceId,
      select:
          'id,name,description,sku,category,unit,unit_cost,unit_price,markup,margin,is_taxable,cost_type_name,cost_code_name,image_url,item_type,parent_id,hierarchy_level,sort_order,created_at,updated_at',
      orderBy: const ['parent_id', 'sort_order', 'name'],
    );

    const headers = [
      'id',
      'name',
      'description',
      'sku',
      'category',
      'unit',
      'base_cost',
      'default_price',
      'markup',
      'margin',
      'taxable',
      'cost_type_name',
      'cost_code_name',
      'image_url',
      'item_type',
      'parent_id',
      'hierarchy_level',
      'sort_order',
      'created_at',
      'updated_at',
    ];

    final csvRows = <List<dynamic>>[
      headers,
      ...rows.map(
        (row) => [
          _csvValue(row['id']),
          _csvValue(row['name']),
          _csvValue(row['description']),
          _csvValue(row['sku']),
          _csvValue(row['category']),
          _csvValue(row['unit']),
          _csvValue(row['unit_cost']),
          _csvValue(row['unit_price']),
          _csvValue(row['markup']),
          _csvValue(row['margin']),
          _csvValue(row['is_taxable']),
          _csvValue(row['cost_type_name']),
          _csvValue(row['cost_code_name']),
          _csvValue(row['image_url']),
          _csvValue(row['item_type']),
          _csvValue(row['parent_id']),
          _csvValue(row['hierarchy_level']),
          _csvValue(row['sort_order']),
          _csvValue(row['created_at']),
          _csvValue(row['updated_at']),
        ],
      ),
    ];

    return _CsvExport(
      fileName: _fileNameFor(RawDataExportType.catalog),
      content: const ListToCsvConverter().convert(csvRows),
    );
  }

  Future<_CsvExport> _buildTasksCsv(String workspaceId) async {
    final projectNames = await _fetchProjectNameMap(workspaceId);
    final rows = await _fetchWorkspaceRows(
      table: 'tasks',
      workspaceId: workspaceId,
      select:
          'id,project_id,title,status,priority,assigned_to_ids,start_date,due_date,completed_at,progress,estimated_duration,is_complete,created_at,updated_at',
      orderBy: const ['updated_at'],
    );

    final assignedIds = <String>{};
    for (final row in rows) {
      final ids = row['assigned_to_ids'];
      if (ids is List) {
        for (final id in ids) {
          if (id != null && id.toString().isNotEmpty) {
            assignedIds.add(id.toString());
          }
        }
      }
    }
    final userNames = await _fetchUserNameMap(assignedIds.toList());

    const headers = [
      'id',
      'project_id',
      'project_name',
      'title',
      'status',
      'priority',
      'assignee_id',
      'assignee_name',
      'due_date',
      'start_date',
      'completed_at',
      'progress',
      'estimated_hours',
      'created_at',
      'updated_at',
    ];

    final csvRows = <List<dynamic>>[
      headers,
      ...rows.map((row) {
        final projectId = row['project_id']?.toString() ?? '';
        final assigneeId = _firstAssignedId(row['assigned_to_ids']);
        return [
          _csvValue(row['id']),
          projectId,
          _csvValue(projectNames[projectId]),
          _csvValue(row['title']),
          _csvValue(row['status']),
          _csvValue(row['priority']),
          assigneeId,
          _csvValue(userNames[assigneeId]),
          _csvValue(row['due_date']),
          _csvValue(row['start_date']),
          _csvValue(row['completed_at']),
          _csvValue(row['progress']),
          _csvValue(row['estimated_duration']),
          _csvValue(row['created_at']),
          _csvValue(row['updated_at']),
        ];
      }),
    ];

    return _CsvExport(
      fileName: _fileNameFor(RawDataExportType.tasks),
      content: const ListToCsvConverter().convert(csvRows),
    );
  }

  Future<_CsvExport> _buildCustomersCsv(String workspaceId) async {
    final rows = await _fetchWorkspaceRows(
      table: 'customers',
      workspaceId: workspaceId,
      select:
          'id,company_name,customer_type,address,city,state,zip_code,is_active,created_at,updated_at',
      orderBy: const ['updated_at'],
    );

    final contactsByCustomer = await _fetchPrimaryContacts(
      rows
          .map((row) => row['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList(),
    );

    const headers = [
      'id',
      'company_name',
      'customer_type',
      'primary_contact_name',
      'primary_contact_email',
      'primary_contact_phone',
      'address',
      'city',
      'state',
      'zip_code',
      'is_active',
      'created_at',
      'updated_at',
    ];

    final csvRows = <List<dynamic>>[
      headers,
      ...rows.map((row) {
        final id = row['id']?.toString() ?? '';
        final contact = contactsByCustomer[id];
        return [
          _csvValue(id),
          _csvValue(row['company_name']),
          _csvValue(row['customer_type']),
          _csvValue(contact?['name']),
          _csvValue(contact?['email']),
          _csvValue(contact?['phone']),
          _csvValue(row['address']),
          _csvValue(row['city']),
          _csvValue(row['state']),
          _csvValue(row['zip_code']),
          _csvValue(row['is_active']),
          _csvValue(row['created_at']),
          _csvValue(row['updated_at']),
        ];
      }),
    ];

    return _CsvExport(
      fileName: _fileNameFor(RawDataExportType.customers),
      content: const ListToCsvConverter().convert(csvRows),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchWorkspaceRows({
    required String table,
    required String workspaceId,
    required String select,
    List<String> orderBy = const [],
  }) async {
    final allRows = <Map<String, dynamic>>[];
    var from = 0;

    while (true) {
      dynamic query =
          _supabase.from(table).select(select).eq('workspace_id', workspaceId);

      for (final col in orderBy) {
        query = query.order(col);
      }

      final batch = await query.range(from, from + _pageSize - 1);
      final rows = (batch as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();

      allRows.addAll(rows);
      if (rows.length < _pageSize) {
        break;
      }
      from += _pageSize;
    }

    return allRows;
  }

  Future<Map<String, String>> _fetchProjectNameMap(String workspaceId) async {
    final rows = await _fetchWorkspaceRows(
      table: 'projects',
      workspaceId: workspaceId,
      select: 'id,name',
      orderBy: const ['name'],
    );

    final map = <String, String>{};
    for (final row in rows) {
      final id = row['id']?.toString();
      if (id == null || id.isEmpty) continue;
      map[id] = row['name']?.toString() ?? '';
    }
    return map;
  }

  Future<Map<String, String>> _fetchUserNameMap(List<String> userIds) async {
    if (userIds.isEmpty) return {};
    final map = <String, String>{};

    for (var i = 0; i < userIds.length; i += 100) {
      final end = (i + 100 < userIds.length) ? i + 100 : userIds.length;
      final chunk = userIds.sublist(i, end);

      final response = await _supabase
          .from('users')
          .select('id,display_name,email')
          .inFilter('id', chunk);

      for (final row in response) {
        final r = Map<String, dynamic>.from(row);
        final id = r['id']?.toString();
        if (id == null || id.isEmpty) continue;
        map[id] = r['display_name']?.toString() ??
            r['email']?.toString() ??
            'Usuario desconocido';
      }
    }

    return map;
  }

  Future<Map<String, Map<String, dynamic>>> _fetchPrimaryContacts(
    List<String> customerIds,
  ) async {
    if (customerIds.isEmpty) return {};
    final byCustomer = <String, List<Map<String, dynamic>>>{};

    for (var i = 0; i < customerIds.length; i += 100) {
      final end = (i + 100 < customerIds.length) ? i + 100 : customerIds.length;
      final chunk = customerIds.sublist(i, end);

      final response = await _supabase
          .from('customer_contacts')
          .select('customer_id,name,email,phone,is_primary,created_at')
          .inFilter('customer_id', chunk);

      for (final row in response) {
        final r = Map<String, dynamic>.from(row);
        final customerId = r['customer_id']?.toString();
        if (customerId == null || customerId.isEmpty) continue;
        byCustomer.putIfAbsent(customerId, () => []).add(r);
      }
    }

    final primary = <String, Map<String, dynamic>>{};
    byCustomer.forEach((customerId, contacts) {
      contacts.sort((a, b) {
        final aPrimary = a['is_primary'] == true ? 0 : 1;
        final bPrimary = b['is_primary'] == true ? 0 : 1;
        if (aPrimary != bPrimary) return aPrimary.compareTo(bPrimary);
        final aCreated = a['created_at']?.toString() ?? '';
        final bCreated = b['created_at']?.toString() ?? '';
        return aCreated.compareTo(bCreated);
      });
      primary[customerId] = contacts.first;
    });

    return primary;
  }

  String _firstAssignedId(dynamic value) {
    if (value is List && value.isNotEmpty) {
      return value.first?.toString() ?? '';
    }
    return '';
  }

  String _csvValue(dynamic value) {
    if (value == null) return '';
    if (value is List) {
      return value.map((v) => v?.toString() ?? '').join(';');
    }
    if (value is DateTime) {
      return value.toIso8601String();
    }
    return value.toString();
  }

  String _fileNameFor(RawDataExportType type) =>
      '${type.filePrefix}_${_timestampTag()}.csv';

  List<String> _sampleTemplateRow(RawDataExportType type) {
    switch (type) {
      case RawDataExportType.projects:
        return [
          'proj_001',
          'Reparación urgente de fibra - Calle Mayor',
          'active',
          'cust_001',
          'Redes Ejemplo S.L.',
          'Calle Mayor, 1, 28000 Madrid',
          '2026-02-01T08:00:00Z',
          '2026-03-15T17:00:00Z',
          '2026-02-01T08:00:00Z',
          '2026-02-20T15:30:00Z',
        ];
      case RawDataExportType.catalog:
        return [
          'cat_001',
          'Cable de fibra 12 FO',
          'Cable estándar monomodo G.657',
          'DW-120',
          'Materiales',
          'sheet',
          '14.50',
          '22.00',
          '51.72',
          '34.09',
          'true',
          'Material',
          '09-29-00',
          '',
          'item',
          '',
          '0',
          '0',
          '2026-02-01T08:00:00Z',
          '2026-02-20T15:30:00Z',
        ];
      case RawDataExportType.tasks:
        return [
          'task_001',
          'proj_001',
          'Reparación urgente de fibra - Calle Mayor',
          'Instalar equipos de medición',
          'working_on_it',
          'high',
          'user_001',
          'Juana Capataz',
          '2026-02-05T17:00:00Z',
          '2026-02-04T08:00:00Z',
          '',
          '35',
          '6',
          '2026-02-04T08:00:00Z',
          '2026-02-04T10:30:00Z',
        ];
      case RawDataExportType.customers:
        return [
          'cust_001',
          'Redes Ejemplo S.L.',
          'commercial',
          'Jorge Sánchez',
          'jordan.smith@example.com',
          '+1-555-123-4567',
          'Avenida de Ejemplo, 5',
          'Madrid',
          'NY',
          '10036',
          'true',
          '2026-01-10T12:00:00Z',
          '2026-02-20T15:30:00Z',
        ];
    }
  }

  String _timestampTag() {
    final now = DateTime.now();
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${now.year}${pad(now.month)}${pad(now.day)}_${pad(now.hour)}${pad(now.minute)}${pad(now.second)}';
  }
}

class _CsvExport {
  final String fileName;
  final String content;

  _CsvExport({required this.fileName, required this.content});
}

class CsvColumnGuide {
  final String column;
  final String description;

  const CsvColumnGuide(this.column, this.description);
}
