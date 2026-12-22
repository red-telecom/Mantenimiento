import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/api_key_service.dart';
import '../../theme/theme.dart';
import '../../utils/user_facing_error.dart';

/// Admin management of workspace API keys for the MCP server / public API.
/// Keys connect external AI assistants (Claude, ChatGPT, any MCP client) to
/// this workspace.
class ApiKeysScreen extends StatefulWidget {
  const ApiKeysScreen({super.key});

  @override
  State<ApiKeysScreen> createState() => _ApiKeysScreenState();
}

class _ApiKeysScreenState extends State<ApiKeysScreen> {
  final _service = ApiKeyService();
  static final _dateFormat = DateFormat('d MMM yyyy');

  List<WorkspaceApiKey> _keys = const [];
  bool _loading = true;
  String? _error;

  String? get _workspaceId =>
      context.read<AuthProvider>().appUser?.currentWorkspaceId;

  String get _mcpEndpoint => '${SupabaseConfig.url}/functions/v1/mcp-server';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final workspaceId = _workspaceId;
    if (workspaceId == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final keys = await _service.listKeys(workspaceId);
      if (!mounted) return;
      setState(() {
        _keys = keys;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = UserFacingError.uiMessage(e, action: 'cargar las claves de API');
      });
    }
  }

  Future<void> _createKey() async {
    final workspaceId = _workspaceId;
    if (workspaceId == null) return;

    final nameController = TextEditingController();
    var allowWrite = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Nueva clave de API'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  hintText: 'p. ej., Conector de Claude',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Permitir escritura'),
                subtitle: const Text(
                  'Desactivado = solo lectura (informes, listas). Activado, también permite crear tareas.',
                ),
                value: allowWrite,
                onChanged: (v) => setDialogState(() => allowWrite = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final name = nameController.text.trim();
    if (name.isEmpty) return;

    try {
      final key = await _service.createKey(
        workspaceId: workspaceId,
        name: name,
        scopes: allowWrite ? const ['read', 'write'] : const ['read'],
      );
      if (!mounted) return;
      await _showKeyOnce(key);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(UserFacingError.uiMessage(e, action: 'crear la clave de API')),
        ),
      );
    }
  }

  Future<void> _showKeyOnce(String key) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Clave de API creada'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Copia esta clave ahora: no se volverá a mostrar.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            _copyableBox(ctx, key),
            const SizedBox(height: 16),
            const Text('Punto de conexión MCP para tu asistente de IA:'),
            const SizedBox(height: 6),
            _copyableBox(ctx, _mcpEndpoint),
            const SizedBox(height: 10),
            Text(
              'En Claude (o cualquier cliente MCP), añade un conector personalizado con esta URL y la clave como token Bearer.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Terminada'),
          ),
        ],
      ),
    );
  }

  Widget _copyableBox(BuildContext ctx, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.secondarySurface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 18),
            tooltip: 'Copiar',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Copiado'),
                    duration: Duration(seconds: 1),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _revoke(WorkspaceApiKey key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Revocar «${key.name}»?'),
        content: const Text(
          'Cualquier asistente de IA o integración que use esta clave perderá el acceso de inmediato. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Conservar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Revocar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.revokeKey(key.id);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(UserFacingError.uiMessage(e, action: 'revocar la clave')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthProvider>().canManageUsers;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Claves de API'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: _createKey,
              icon: const Icon(Icons.add),
              label: const Text('Nueva clave'),
            )
          : null,
      body: !isAdmin
          ? const Center(
              child: Text('Solo los administradores del espacio de trabajo pueden gestionar las claves de API.'),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.base),
                    children: [
                      Card(
                        color: AppColors.infoLight,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.base),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Conecta asistentes de IA a este espacio de trabajo',
                                style:
                                    TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Las claves de API permiten que asistentes compatibles con MCP (Claude, ChatGPT, …) lean tus proyectos, el informe de obra en curso, el flujo de caja y el catálogo, y creen tareas si tienen permiso de escritura.',
                                style: TextStyle(fontSize: 13),
                              ),
                              const SizedBox(height: 10),
                              _copyableBox(context, _mcpEndpoint),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ),
                      if (_keys.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(AppSpacing.xl),
                            child: Center(
                              child: Text(
                                'Todavía no hay claves de API. Crea una para conectar un asistente de IA.',
                              ),
                            ),
                          ),
                        )
                      else
                        ..._keys.map(_keyTile),
                    ],
                  ),
                ),
    );
  }

  Widget _keyTile(WorkspaceApiKey key) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          key.isRevoked ? Icons.key_off : Icons.key,
          color: key.isRevoked ? AppColors.textTertiary : AppColors.info,
        ),
        title: Row(
          children: [
            Flexible(child: Text(key.name)),
            const SizedBox(width: 8),
            if (key.isRevoked)
              _chip('Revocada', AppColors.error)
            else if (key.scopes.contains('write'))
              _chip('Lectura y escritura', AppColors.warning)
            else
              _chip('Solo lectura', AppColors.success),
          ],
        ),
        subtitle: Text(
          '${key.keyPrefix}…  ·  creada el ${_dateFormat.format(key.createdAt)}${key.lastUsedAt != null ? '  ·  último uso el ${_dateFormat.format(key.lastUsedAt!)}' : '  ·  sin usar'}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: key.isRevoked
            ? null
            : TextButton(
                onPressed: () => _revoke(key),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                child: const Text('Revocar'),
              ),
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style:
            TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
