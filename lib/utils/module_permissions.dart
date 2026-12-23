import '../models/user_role.dart';

/// Module group used to section the permission matrix.
enum ModuleGroup { core, financial, contactsDocs, system }

const Map<ModuleGroup, String> moduleGroupLabels = {
  ModuleGroup.core: 'Operaciones',
  ModuleGroup.financial: 'Costes',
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
  'inventory',
  'assets',
  'budget',
  'customers',
  'vendors',
  'documents',
  'team',
  'reports',
  'knowledge',
  'knowledge_review',
  'agent_prompt',
  'agent_prompt_review',
  'ai_admin',
  'communications',
  'channels_admin',
  'settings',
];

const Map<String, ModuleGroup> moduleGroups = {
  'projects': ModuleGroup.core,
  'properties': ModuleGroup.core,
  'tasks': ModuleGroup.core,
  'work_orders': ModuleGroup.core,
  'field_reports': ModuleGroup.core,
  'inventory': ModuleGroup.core,
  'assets': ModuleGroup.core,
  'budget': ModuleGroup.financial,
  'customers': ModuleGroup.contactsDocs,
  'vendors': ModuleGroup.contactsDocs,
  'documents': ModuleGroup.contactsDocs,
  'team': ModuleGroup.system,
  'reports': ModuleGroup.system,
  'knowledge': ModuleGroup.core,
  'knowledge_review': ModuleGroup.core,
  'agent_prompt': ModuleGroup.core,
  'agent_prompt_review': ModuleGroup.core,
  'ai_admin': ModuleGroup.system,
  'communications': ModuleGroup.core,
  'channels_admin': ModuleGroup.system,
  'settings': ModuleGroup.system,
};

const Map<String, String> modulePermissionLabels = {
  'projects': 'Trabajos',
  'properties': 'Emplazamientos',
  'tasks': 'Tareas',
  'work_orders': 'Órdenes de trabajo',
  'field_reports': 'Partes e inspecciones',
  'inventory': 'Almacén',
  'assets': 'Equipos y vehículos',
  'budget': 'Costes',
  'customers': 'Clientes',
  'vendors': 'Contratas',
  'documents': 'Documentos',
  'team': 'Equipo',
  'reports': 'Informes',
  'knowledge': 'Conocimiento técnico',
  'knowledge_review': 'Publicar conocimiento',
  'agent_prompt': 'Instrucciones del agente',
  'agent_prompt_review': 'Publicar instrucciones',
  'ai_admin': 'Inteligencia artificial',
  'communications': 'Comunicaciones',
  'channels_admin': 'Canales de comunicación',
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
  'inventory':
      'Gestionar materiales, movimientos, pedidos y catálogo.',
  'assets':
      'Gestionar equipos, vehículos y su mantenimiento.',
  'budget':
      'Ver y editar costes y partidas.',
  'customers':
      'Gestionar clientes y contactos.',
  'vendors':
      'Gestionar contratas y sus contactos.',
  'documents':
      'Subir, compartir y gestionar ficheros y documentos.',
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
  'ai_admin':
      'Ver conexiones, modelos y consumo. Con edición, configurarlos y fijar límites.',
  'communications':
      'Leer las conversaciones de WhatsApp y Telegram. Con edición, responderlas y asignarlas.',
  'channels_admin':
      'Ver el estado de los canales. Con edición, conectarlos, activarlos y fijar sus límites.',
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
        'budget': 'read',
        'customers': 'read',
        'vendors': 'read',
        'documents': 'write',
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
        'customers': 'read',
        'documents': 'read',
      });
    case UserRole.vendor:
      return withDefault(const {
        'vendors': 'read',
        'documents': 'read',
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

/// Módulos retirados que la base todavía conoce.
const _retiredModuleKeys = [
  'time_tracking',
  'estimating',
  'customer_invoices',
  'vendor_bills',
  'change_orders',
  'bid_requests',
];

/// Permisos para guardar. Si falta una clave, la base aplica el nivel por
/// defecto del rol (a veces «write»): las retiradas se guardan como «none».
Map<String, String> modulePermissionsForDb(Map<String, String> permissions) => {
  for (final key in _retiredModuleKeys) key: 'none',
  ...normalizeModulePermissions(permissions),
};
