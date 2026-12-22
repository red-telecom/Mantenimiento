import '../models/user_role.dart';

/// Module group used to section the permission matrix.
enum ModuleGroup { core, financial, contactsDocs, system }

const Map<ModuleGroup, String> moduleGroupLabels = {
  ModuleGroup.core: 'Operaciones',
  ModuleGroup.financial: 'Económico',
  ModuleGroup.contactsDocs: 'Contactos y documentos',
  ModuleGroup.system: 'Sistema',
};

/// Módulos en orden de presentación. Las claves son las de la función
/// seed_default_workspace_role_templates de la base de datos.
const List<String> orderedModuleKeys = [
  'projects',
  'properties',
  'tasks',
  'work_orders',
  'field_reports',
  'time_tracking',
  'inventory',
  'assets',
  'estimating',
  'customer_invoices',
  'vendor_bills',
  'change_orders',
  'budget',
  'customers',
  'vendors',
  'documents',
  'bid_requests',
  'team',
  'reports',
  'knowledge',
  'knowledge_review',
  'agent_prompt',
  'agent_prompt_review',
  'settings',
];

const Map<String, ModuleGroup> moduleGroups = {
  'projects': ModuleGroup.core,
  'properties': ModuleGroup.core,
  'tasks': ModuleGroup.core,
  'work_orders': ModuleGroup.core,
  'field_reports': ModuleGroup.core,
  'time_tracking': ModuleGroup.core,
  'inventory': ModuleGroup.core,
  'assets': ModuleGroup.core,
  'estimating': ModuleGroup.financial,
  'customer_invoices': ModuleGroup.financial,
  'vendor_bills': ModuleGroup.financial,
  'change_orders': ModuleGroup.financial,
  'budget': ModuleGroup.financial,
  'customers': ModuleGroup.contactsDocs,
  'vendors': ModuleGroup.contactsDocs,
  'documents': ModuleGroup.contactsDocs,
  'bid_requests': ModuleGroup.contactsDocs,
  'team': ModuleGroup.system,
  'reports': ModuleGroup.system,
  'knowledge': ModuleGroup.core,
  'knowledge_review': ModuleGroup.core,
  'agent_prompt': ModuleGroup.core,
  'agent_prompt_review': ModuleGroup.core,
  'settings': ModuleGroup.system,
};

const Map<String, String> modulePermissionLabels = {
  'projects': 'Trabajos',
  'properties': 'Emplazamientos',
  'tasks': 'Tareas',
  'work_orders': 'Órdenes de trabajo',
  'field_reports': 'Partes e inspecciones',
  'time_tracking': 'Horas',
  'inventory': 'Almacén',
  'assets': 'Equipos y vehículos',
  'estimating': 'Ofertas',
  'customer_invoices': 'Facturas emitidas',
  'vendor_bills': 'Facturas y pedidos de contratas',
  'change_orders': 'Modificados',
  'budget': 'Costes',
  'customers': 'Clientes',
  'vendors': 'Contratas',
  'documents': 'Documentos',
  'bid_requests': 'Peticiones de oferta',
  'team': 'Equipo',
  'reports': 'Informes',
  'knowledge': 'Conocimiento técnico',
  'knowledge_review': 'Publicar conocimiento',
  'agent_prompt': 'Instrucciones del agente',
  'agent_prompt_review': 'Publicar instrucciones',
  'settings': 'Ajustes',
};

const Map<String, String> modulePermissionDescriptions = {
  'projects':
      'Crear y gestionar trabajos: estado, alcance y asignaciones.',
  'properties':
      'Gestionar emplazamientos y sus zonas.',
  'tasks':
      'Crear, asignar y completar tareas y comentarlas.',
  'work_orders':
      'Emitir, asignar y cerrar órdenes de trabajo.',
  'field_reports':
      'Registrar partes diarios, inspecciones, listas y formularios.',
  'time_tracking':
      'Registrar las horas propias. Las ajenas requieren además Informes o Equipo.',
  'inventory':
      'Gestionar materiales, movimientos, pedidos y catálogo.',
  'assets':
      'Gestionar equipos, vehículos y su mantenimiento.',
  'estimating':
      'Preparar y enviar ofertas.',
  'customer_invoices':
      'Crear y enviar facturas.',
  'vendor_bills':
      'Registrar y revisar facturas y pedidos de contratas.',
  'change_orders':
      'Crear y aprobar cambios de alcance o precio.',
  'budget':
      'Ver y editar costes y partidas.',
  'customers':
      'Gestionar clientes y contactos.',
  'vendors':
      'Gestionar contratas, contactos y subcontratos.',
  'documents':
      'Subir, compartir y gestionar ficheros y documentos.',
  'bid_requests':
      'Pedir ofertas a contratas y revisarlas.',
  'team':
      'Ver a las personas del equipo y sus asignaciones.',
  'reports':
      'Consultar y exportar informes.',
  'knowledge':
      'Consultar los documentos y preguntas publicados. Con edición, preparar versiones nuevas.',
  'knowledge_review':
      'Con edición, publicar, devolver y retirar versiones.',
  'agent_prompt':
      'Ver las instrucciones y sus pruebas. Con edición, preparar cambios.',
  'agent_prompt_review':
      'Con edición, publicar instrucciones y volver a una versión anterior.',
  'settings':
      'Configurar el espacio de trabajo.',
};

const List<String> modulePermissionLevels = ['none', 'read', 'write'];

const Map<String, String> modulePermissionLevelLabels = {
  'none': 'Sin acceso',
  'read': 'Ver',
  'write': 'Editar',
};

/// CRUD flags that a given level implies, for matrix display.
/// write → {C,R,E,D}; read → {R}; none → {}.
const Map<String, Set<String>> modulePermissionLevelCrud = {
  'none': <String>{},
  'read': {'R'},
  'write': {'C', 'R', 'E', 'D'},
};

const List<String> crudOrder = ['C', 'R', 'E', 'D'];

/// Modules a given role can access by default (read or write).
/// Modules not listed are granted 'none'.
/// Uses the keys from [orderedModuleKeys].
Map<String, String> defaultPermissionsForRole(UserRole role) {
  Map<String, String> withDefault(
    Map<String, String> overrides, {
    String fallback = 'none',
  }) {
    return {
      for (final key in orderedModuleKeys) key: overrides[key] ?? fallback,
    };
  }

  switch (role) {
    case UserRole.masterAdmin:
      return withDefault(const {}, fallback: 'write');
    case UserRole.admin:
      return withDefault(const {'settings': 'read'}, fallback: 'write');
    case UserRole.projectManager:
      return withDefault(const {
        'projects': 'write',
        'properties': 'write',
        'tasks': 'write',
        'time_tracking': 'write',
        'estimating': 'read',
        'customer_invoices': 'read',
        'vendor_bills': 'read',
        'change_orders': 'write',
        'budget': 'read',
        'customers': 'read',
        'vendors': 'read',
        'documents': 'write',
        'bid_requests': 'write',
        'work_orders': 'write',
        'field_reports': 'write',
        'inventory': 'read',
        'assets': 'write',
        'team': 'read',
        'reports': 'read',
        'settings': 'none',
      });
    case UserRole.fieldTechnician:
      return withDefault(const {
        'projects': 'read',
        'properties': 'read',
        'tasks': 'write',
        'time_tracking': 'write',
        'work_orders': 'write',
        'field_reports': 'write',
        'inventory': 'read',
        'assets': 'read',
        'documents': 'read',
        'team': 'read',
      });
    case UserRole.client:
      return withDefault(const {
        'projects': 'read',
        'properties': 'read',
        'customer_invoices': 'read',
        'change_orders': 'read',
        'customers': 'read',
        'documents': 'read',
      });
    case UserRole.vendor:
      return withDefault(const {
        'vendor_bills': 'read',
        'vendors': 'read',
        'documents': 'read',
        'bid_requests': 'write',
      });
  }
}

Map<String, String> normalizeModulePermissions(
  Map<String, String> permissions,
) {
  final normalized = <String, String>{};
  for (final module in orderedModuleKeys) {
    final value = permissions[module] ?? 'none';
    normalized[module] = modulePermissionLevels.contains(value)
        ? value
        : 'read';
  }
  return normalized;
}
