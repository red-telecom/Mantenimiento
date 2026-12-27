import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/workspace_provider.dart';
import '../../services/supabase/settings_audit_service.dart';
import '../../theme/theme.dart';
import '../../utils/app_time_formatter.dart';
import '../../utils/etiquetas.dart';

import 'package:taskfleet_ops/widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart' show TituloPantalla;

class WorkspaceAuditLogScreen extends StatefulWidget {
  const WorkspaceAuditLogScreen({super.key});

  @override
  State<WorkspaceAuditLogScreen> createState() =>
      _WorkspaceAuditLogScreenState();
}

class _WorkspaceAuditLogScreenState extends State<WorkspaceAuditLogScreen> {
  final SupabaseSettingsAuditService _auditService =
      SupabaseSettingsAuditService();

  bool _isLoading = false;
  String? _error;
  String? _nextCursor;
  bool _isLoadingMore = false;
  List<SettingsAuditEvent> _events = [];

  String _selectedEventType = '';
  String _selectedActorUserId = '';
  DateTime? _dateFrom;
  DateTime? _dateTo;

  static const _acciones = <String, String>{
    'insert': 'Alta',
    'update': 'Cambio',
    'delete': 'Baja',
    'clave': 'Cambio de clave',
    'workspace.updated': 'Espacio de trabajo cambiado',
    'workspace_settings_profile.created': 'Perfil de ajustes creado',
    'workspace_settings_profile.renamed': 'Perfil de ajustes renombrado',
    'workspace_settings_profile.deleted': 'Perfil de ajustes eliminado',
    'workspace_settings_profile.applied': 'Perfil de ajustes aplicado',
    'workspace_member.added': 'Persona añadida',
    'workspace_member.removed': 'Persona retirada',
    'workspace_member.role_updated': 'Rol cambiado',
    'workspace_member.role_template_updated': 'Plantilla de rol cambiada',
    'workspace_member.skills_updated': 'Competencias cambiadas',
    'workspace_member.settings_updated': 'Ajustes de persona cambiados',
    'role_template.created': 'Rol creado',
    'role_template.updated': 'Permisos de rol cambiados',
    'role_template.deleted': 'Rol eliminado',
  };
  static const _destinos = <String, String>{
    'activos_red': 'Elemento de red',
    'agente_casos': 'Caso de prueba del agente',
    'agente_instrucciones': 'Instrucciones del agente',
    'almacenes': 'Almacén',
    'calendario_festivos': 'Festivo',
    'calendario_tramos': 'Horario',
    'calendarios': 'Calendario',
    'conocimientos': 'Conocimiento de ingeniería',
    'cuadrilla_disponibilidad': 'Disponibilidad de cuadrilla',
    'cuadrilla_miembros': 'Miembro de cuadrilla',
    'cuadrilla_zonas': 'Zona de cuadrilla',
    'cuadrillas': 'Cuadrilla',
    'equivalencia_reglas': 'Regla de equivalencia',
    'equivalencias': 'Equivalencia de partidas',
    'fichas_tecnicas': 'Ficha técnica',
    'ia_conexiones': 'Conexión de IA',
    'ia_funciones': 'Función de IA',
    'ia_presupuestos': 'Presupuesto de IA',
    'com_canales': 'Canal de comunicación',
    'inventory_stock_movements': 'Movimiento de material',
    'partida_catalogos': 'Catálogo de partidas',
    'partida_versiones': 'Versión de catálogo',
    'planes_preventivos': 'Plan preventivo',
    'role_template': 'Rol',
    'sla_asignaciones': 'Regla de SLA',
    'sla_avisos': 'Aviso de SLA',
    'sla_objetivos': 'Objetivo de SLA',
    'sla_politicas': 'Política de SLA',
    'sla_versiones': 'Versión de SLA',
    'tickets': 'Ticket',
    'tipos_infraestructura': 'Tipo de infraestructura',
    'workspace': 'Espacio de trabajo',
    'workspace_member': 'Persona',
    'workspace_settings_profile': 'Perfil de ajustes',
    'zona_agrupaciones': 'Agrupación de zonas',
    'zona_infraestructuras': 'Infraestructura de zona',
    'zonas': 'Zona',
  };

  static String _titulo(SettingsAuditEvent e) {
    final accion = _acciones[e.eventType] ?? etiqueta(e.eventType);
    return e.eventType.contains('.')
        ? accion
        : '$accion · ${_destinos[e.targetType] ?? etiqueta(e.targetType)}';
  }

  /// El nombre de lo cambiado, si el registro lo guarda.
  static String? _nombre(SettingsAuditEvent e) {
    final d = e.afterData ?? e.beforeData;
    final n = d?['nombre'] ?? d?['titulo'] ?? d?['name'] ?? d?['numero'];
    return n?.toString();
  }

  String? _loadedWorkspaceId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Re-run once the workspace hydrates. _loadInitial() from initState
    // captured a null workspace on cold load/refresh and set a permanent
    // "No workspace selected" error with no retry; listen:true re-fires here.
    final wid =
        Provider.of<AuthProvider>(context).appUser?.currentWorkspaceId;
    if (wid != null && wid.isNotEmpty && wid != _loadedWorkspaceId) {
      _loadedWorkspaceId = wid;
      _loadInitial();
    }
  }

  Future<void> _loadInitial() async {
    final workspaceId = context
        .read<AuthProvider>()
        .appUser
        ?.currentWorkspaceId;
    if (workspaceId == null || workspaceId.isEmpty) {
      setState(() {
        _error = 'No hay ningún espacio de trabajo seleccionado';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final page = await _auditService.getEvents(
        workspaceId: workspaceId,
        actorUserId: _selectedActorUserId.isEmpty ? null : _selectedActorUserId,
        eventType: _selectedEventType.isEmpty ? null : _selectedEventType,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        limit: 50,
      );
      if (!mounted) return;
      setState(() {
        _events = page.events;
        _nextCursor = page.nextCursor;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se han podido cargar los eventos de auditoría: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    final workspaceId = context
        .read<AuthProvider>()
        .appUser
        ?.currentWorkspaceId;
    if (workspaceId == null || workspaceId.isEmpty || _nextCursor == null) {
      return;
    }

    setState(() {
      _isLoadingMore = true;
    });

    try {
      final page = await _auditService.getEvents(
        workspaceId: workspaceId,
        actorUserId: _selectedActorUserId.isEmpty ? null : _selectedActorUserId,
        eventType: _selectedEventType.isEmpty ? null : _selectedEventType,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        beforeCreatedAt: _nextCursor,
        limit: 50,
      );
      if (!mounted) return;
      setState(() {
        _events.addAll(page.events);
        _nextCursor = page.nextCursor;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se ha podido cargar más: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initialDate = isFrom ? (_dateFrom ?? now) : (_dateTo ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _dateFrom = DateTime(picked.year, picked.month, picked.day);
      } else {
        _dateTo = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
      }
    });
    await _loadInitial();
  }

  Map<String, String> _actorOptions() {
    final options = <String, String>{};
    for (final event in _events) {
      options[event.actorUserId] = event.actorDisplayName;
    }
    return options;
  }

  void _showEventDetails(SettingsAuditEvent event) {
    final timezone = context.read<WorkspaceProvider>().timezone;
    final beforeJson = event.beforeData == null
        ? '—'
        : const JsonEncoder.withIndent('  ').convert(event.beforeData);
    final afterJson = event.afterData == null
        ? '—'
        : const JsonEncoder.withIndent('  ').convert(event.afterData);

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_titulo(event)),
        content: SizedBox(
          width: 720,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText('Autor: ${event.actorDisplayName}'),
                SelectableText('Identificador: ${event.targetId}'),
                SelectableText(
                  'Fecha: ${AppTimeFormatter.formatDateTime(event.createdAt, timezone: timezone)}',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Antes',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  beforeJson,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Después',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  afterJson,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final workspaceTimezone = context.watch<WorkspaceProvider>().timezone;
    final canView =
        authProvider.canManageUsers || authProvider.canAccessSettings;

    if (!canView) {
      return Scaffold(
        appBar: AppBar(title: const Text('Registro de auditoría')),
        body: const Center(
          child: Text(
            'No tienes permiso para ver el registro de auditoría del espacio de trabajo.',
          ),
        ),
      );
    }

    final actorOptions = _actorOptions();

    return Scaffold(
      appBar: AppBar(title: const TituloPantalla('Registro de auditoría del espacio de trabajo')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.base),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 260,
                  child: StackedField(
                    label: 'Tipo de evento',
                    child: DropdownButtonFormField<String>(
                      borderRadius: AppRadius.cardRadius,
                      initialValue: _selectedEventType,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('Todos los eventos'),
                        ),
                        for (final a in _acciones.entries)
                          DropdownMenuItem<String>(
                              value: a.key, child: Text(a.value)),
                      ],
                      onChanged: (value) async {
                        setState(() {
                          _selectedEventType = value ?? '';
                        });
                        await _loadInitial();
                      },
                    ),
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: StackedField(
                    label: 'Autor de la acción',
                    child: DropdownButtonFormField<String>(
                      borderRadius: AppRadius.cardRadius,
                      initialValue: _selectedActorUserId,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('Todos los autores'),
                        ),
                        ...actorOptions.entries.map(
                          (entry) => DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        ),
                      ],
                      onChanged: (value) async {
                        setState(() {
                          _selectedActorUserId = value ?? '';
                        });
                        await _loadInitial();
                      },
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: true),
                  icon: const Icon(Icons.event),
                  label: Text(
                    _dateFrom == null
                        ? 'De'
                        : DateFormat('yyyy-MM-dd').format(_dateFrom!),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: false),
                  icon: const Icon(Icons.event_available),
                  label: Text(
                    _dateTo == null
                        ? 'Hasta'
                        : DateFormat('yyyy-MM-dd').format(_dateTo!),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    setState(() {
                      _selectedEventType = '';
                      _selectedActorUserId = '';
                      _dateFrom = null;
                      _dateTo = null;
                    });
                    await _loadInitial();
                  },
                  child: const Text('Borrar filtros'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: SelectableText(_error!))
                : _events.isEmpty
                ? const Center(child: Text('No se han encontrado eventos de auditoría'))
                : ListView.separated(
                    itemCount: _events.length + (_nextCursor != null ? 1 : 0),
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      if (index == _events.length) {
                        return ListTile(
                          title: Center(
                            child: _isLoadingMore
                                ? const CircularProgressIndicator()
                                : OutlinedButton(
                                    onPressed: _loadMore,
                                    child: const Text('Cargar más'),
                                  ),
                          ),
                        );
                      }

                      final event = _events[index];
                      return ListTile(
                        title: Text(_titulo(event)),
                        subtitle: Text(
                          '${_nombre(event) == null ? '' : '${_nombre(event)} • '}${event.actorDisplayName} • ${AppTimeFormatter.formatDateTime(event.createdAt, timezone: workspaceTimezone)}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showEventDetails(event),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
