import 'package:flutter/material.dart';

import '../../models/file_event.dart';
import '../../models/user.dart';
import '../../services/service_locator.dart';
import '../../theme/theme.dart';

/// Audit timeline for a single file. Reads live from `file_events`, which
/// every mutation-producing service already writes to (upload, metadata
/// edits, comments, markup). Filter chips let readers narrow the stream
/// by category.
class FileActivityFeed extends StatefulWidget {
  final String fileAttachmentId;
  final String workspaceId;

  const FileActivityFeed({
    super.key,
    required this.fileAttachmentId,
    required this.workspaceId,
  });

  @override
  State<FileActivityFeed> createState() => _FileActivityFeedState();
}

class _FileActivityFeedState extends State<FileActivityFeed> {
  final _eventService = ServiceLocator.fileEventService;
  final _userService = ServiceLocator.userService;

  FileEventCategory? _filter; // null = show all

  Map<String, AppUser> _userCache = const {};

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    final map = await _userService.getWorkspaceUsersMap(widget.workspaceId);
    if (!mounted) return;
    setState(() => _userCache = Map<String, AppUser>.from(map));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FileEvent>>(
      stream: _eventService.streamForFile(widget.fileAttachmentId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _errorBox('No se ha podido cargar la actividad: ${snapshot.error}');
        }
        final events = snapshot.data ?? const <FileEvent>[];
        final filtered = _filter == null
            ? events
            : events.where((e) => e.action.category == _filter).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.history,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Actividad',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                if (events.isNotEmpty)
                  Text(
                    '${events.length}',
                    style: TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _chip('Todas', null),
                _chip('Ediciones', FileEventCategory.uploadsAndEdits),
                _chip('Comentarios', FileEventCategory.comments),
                _chip('Anotaciones', FileEventCategory.markup),
                _chip('Uso compartido', FileEventCategory.sharing),
              ],
            ),
            const SizedBox(height: 10),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Text(
                  events.isEmpty
                      ? 'Todavía no hay actividad registrada.'
                      : 'No hay eventos en esta categoría.',
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 12,
                  ),
                ),
              )
            else
              ...filtered.map(_buildRow),
          ],
        );
      },
    );
  }

  Widget _chip(String label, FileEventCategory? category) {
    final selected = _filter == category;
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: selected,
      onSelected: (_) => setState(() => _filter = selected ? null : category),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildRow(FileEvent event) {
    final actor = event.actorId == null ? null : _userCache[event.actorId];
    final actorName = actor?.displayName ?? actor?.email ?? 'Alguien';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2, right: 10),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _iconColor(event.action).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _iconFor(event.action),
              size: 14,
              color: _iconColor(event.action),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 13),
                    children: [
                      TextSpan(
                        text: actorName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const TextSpan(text: ' '),
                      TextSpan(text: _titleFor(event)),
                    ],
                  ),
                ),
                Text(
                  _formatTime(event.createdAt),
                  style: TextStyle(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconFor(FileEventAction action) {
    switch (action) {
      case FileEventAction.uploaded:
        return Icons.upload;
      case FileEventAction.renamed:
        return Icons.edit;
      case FileEventAction.described:
        return Icons.short_text;
      case FileEventAction.moved:
        return Icons.drive_file_move;
      case FileEventAction.taggedAdded:
        return Icons.label;
      case FileEventAction.taggedRemoved:
        return Icons.label_off;
      case FileEventAction.deleted:
        return Icons.delete;
      case FileEventAction.commented:
        return Icons.comment;
      case FileEventAction.markedUp:
        return Icons.brush;
      case FileEventAction.revertedMarkup:
        return Icons.restart_alt;
      case FileEventAction.shared:
        return Icons.share;
      case FileEventAction.downloaded:
        return Icons.download;
      case FileEventAction.unknown:
        return Icons.circle;
    }
  }

  Color _iconColor(FileEventAction action) {
    switch (action.category) {
      case FileEventCategory.uploadsAndEdits:
        return AppColors.primary;
      case FileEventCategory.comments:
        return AppColors.secondary;
      case FileEventCategory.markup:
        return AppColors.warning;
      case FileEventCategory.sharing:
        return AppColors.success;
    }
  }

  String _titleFor(FileEvent event) {
    final p = event.payload;
    switch (event.action) {
      case FileEventAction.uploaded:
        return 'subió este archivo';
      case FileEventAction.renamed:
        final to = p['to'];
        return to == null ? 'cambió el nombre de este archivo' : 'cambió el nombre de este archivo a «$to»';
      case FileEventAction.described:
        return 'actualizó la descripción';
      case FileEventAction.moved:
        return 'movió este archivo a otra carpeta';
      case FileEventAction.taggedAdded:
        return 'añadió una etiqueta';
      case FileEventAction.taggedRemoved:
        return 'quitó una etiqueta';
      case FileEventAction.deleted:
        return 'eliminó este archivo';
      case FileEventAction.commented:
        final excerpt = p['excerpt'];
        return excerpt == null ? 'commented' : 'commented: "$excerpt"';
      case FileEventAction.markedUp:
        final count = p['shape_count'];
        return count == null
            ? 'añadió anotaciones'
            : 'añadió anotaciones ($count ${count == 1 ? 'forma' : 'formas'})';
      case FileEventAction.revertedMarkup:
        return 'restauró las anotaciones al original';
      case FileEventAction.shared:
        return 'compartió este archivo';
      case FileEventAction.downloaded:
        return 'descargó este archivo';
      case FileEventAction.unknown:
        return 'realizó una acción';
    }
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'ahora mismo';
    if (diff.inHours < 1) return 'hace ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'hace ${diff.inHours} h';
    if (diff.inDays < 7) return 'hace ${diff.inDays} d';
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Widget _errorBox(String msg) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(msg, style: TextStyle(color: AppColors.error, fontSize: 12)),
    );
  }
}
