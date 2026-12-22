import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../services/service_locator.dart';
import '../services/supabase/search_service.dart';
import '../theme/theme.dart';

/// Buscador global de la aplicación
class SmartSearchBar extends StatefulWidget {
  final String workspaceId;
  final String? projectId; // If provided, prioritizes project-specific results
  final bool expanded; // If true, shows as expanded search bar
  final Function(SearchResult)? onResultSelected;

  const SmartSearchBar({
    super.key,
    required this.workspaceId,
    this.projectId,
    this.expanded = false,
    this.onResultSelected,
  });

  @override
  State<SmartSearchBar> createState() => _SmartSearchBarState();
}

class _SmartSearchBarState extends State<SmartSearchBar> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _searchService = ServiceLocator.searchService;
  final _layerLink = LayerLink();

  OverlayEntry? _overlayEntry;
  List<SearchResult> _results = [];
  bool _isLoading = false;
  Timer? _debounceTimer;
  int _selectedIndex = -1;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _debounceTimer?.cancel();
    _removeOverlay();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      if (_controller.text.isNotEmpty) {
        _showOverlay();
      }
    } else {
      // Delay removal to allow click on results
      Future.delayed(const Duration(milliseconds: 200), () {
        if (!_focusNode.hasFocus) {
          _removeOverlay();
        }
      });
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();

    if (query.isEmpty) {
      setState(() {
        _results = [];
      });
      _removeOverlay();
      return;
    }

    // Show the overlay right away so the user sees immediate feedback
    // (AI suggestions, intent hints, or the "no matches yet" placeholder
    // while the debounced search query is still in flight). Previously
    // the overlay only appeared after _performSearch returned, which on
    // an empty workspace meant typing produced no visible feedback at all.
    _showOverlay();

    // Debounce the actual search
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _performSearch(query);
    });
  }

  Future<void> _performSearch(String query) async {
    if (query.isEmpty) return;

    setState(() => _isLoading = true);

    try {
      final results = await _searchService.search(
        query,
        widget.workspaceId,
        limit: 15,
      );

      if (mounted) {
        setState(() {
          _results = results;
          _isLoading = false;
          _selectedIndex = -1;
        });
        _showOverlay();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showOverlay() {
    _removeOverlay();

    // Always show the overlay when there's a query and we're done debouncing:
    // even with no matches, render a "No matches — ask the AI Assistant"
    // empty state. Suppressing it on empty results made the search bar feel
    // broken on workspaces with no data (you'd type and nothing happened).
    if (_controller.text.trim().isEmpty) {
      return;
    }

    _overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        width: 400,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 45),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(AppRadius.r12),
            child: _buildResultsList(),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;

    final totalItems = _results.length;

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (totalItems == 0) return;
      setState(() {
        _selectedIndex = (_selectedIndex + 1) % totalItems;
      });
      _showOverlay();
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (totalItems == 0) return;
      setState(() {
        _selectedIndex = (_selectedIndex - 1 + totalItems) % totalItems;
      });
      _showOverlay();
    } else if (event.logicalKey == LogicalKeyboardKey.enter) {
      _submitCurrentQuery();
    } else if (event.logicalKey == LogicalKeyboardKey.escape) {
      _focusNode.unfocus();
      _removeOverlay();
    }
  }

  void _submitCurrentQuery() {
    if (_controller.text.trim().isEmpty) return;

    _removeOverlay(); // Always remove overlay on Enter

    if (_selectedIndex >= 0) {
      _handleResultSelected(_results[_selectedIndex]);
    }
  }

  void _handleResultSelected(SearchResult result) {
    _removeOverlay();
    _controller.clear();
    _focusNode.unfocus();

    if (widget.onResultSelected != null) {
      widget.onResultSelected!(result);
    } else if (result.route.isNotEmpty) {
      context.go(result.route);
    }
  }



  Widget _buildResultsList() {
    if (_results.isEmpty && !_isLoading) {
      // Non-question empty: show a friendly "no matches" + AI fallback
      // instead of nothing (otherwise the search bar feels broken on
      // workspaces with no data, since the overlay just doesn't appear).
      return Container(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sin resultados para «${_controller.text.trim()}»',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Prueba con otra palabra.',
              style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
            ),
          ],
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(maxHeight: 400),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),


          // Regular results section
          if (_results.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Text(
                'Resultados',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: _results.length,
                itemBuilder: (context, index) {
                  return _buildResultTile(
                    _results[index],
                    index,
                  );
                },
              ),
            ),
          ],

        ],
      ),
    );
  }

  Widget _buildResultTile(
    SearchResult result,
    int index,
  ) {
    final isSelected = index == _selectedIndex;

    return InkWell(
      onTap: () {
        _handleResultSelected(result);
      },
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 10),
        color: isSelected ? AppColors.surfaceAlt : null,
        child: Row(
          children: [
            _buildTypeIcon(result.type),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.title,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (result.subtitle != null || result.parentName != null)
                    Text(
                      result.parentName != null
                          ? '${result.parentName} - ${result.subtitle ?? ""}'
                          : result.subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            _buildTypeBadge(result.type),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeIcon(SearchResultType type) {

    IconData icon;
    Color color;

    switch (type) {
      case SearchResultType.project:
        icon = Icons.folder_outlined;
        color = AppColors.info;
        break;
      case SearchResultType.task:
        icon = Icons.task_alt;
        color = AppColors.success;
        break;
      case SearchResultType.customer:
        icon = Icons.person_outline;
        color = AppColors.warning;
        break;
      case SearchResultType.vendor:
        icon = Icons.store_outlined;
        color = AppColors.financialAccent;
        break;
      case SearchResultType.document:
        icon = Icons.description_outlined;
        color = AppColors.invoiceAccent;
        break;
      case SearchResultType.opportunity:
        icon = Icons.trending_up;
        color = AppColors.secondary;
        break;
      case SearchResultType.asset:
        icon = Icons.handyman_outlined;
        color = AppColors.planAccent;
        break;
      case SearchResultType.catalogItem:
        icon = Icons.inventory_2_outlined;
        color = AppColors.secondaryDark;
        break;
      case SearchResultType.teamMember:
        icon = Icons.badge_outlined;
        color = AppColors.messageAccent;
        break;
      case SearchResultType.aiSuggestion:
        icon = Icons.search;
        color = AppColors.info;
        break;
    }

    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(icon, size: 16, color: color),
    );
  }

  Widget _buildTypeBadge(SearchResultType type) {
    if (type == SearchResultType.aiSuggestion) {
      return const SizedBox.shrink();
    }

    String label;
    Color color;

    switch (type) {
      case SearchResultType.project:
        label = 'Proyecto';
        color = AppColors.info;
        break;
      case SearchResultType.task:
        label = 'Tarea';
        color = AppColors.success;
        break;
      case SearchResultType.customer:
        label = 'Cliente';
        color = AppColors.warning;
        break;
      case SearchResultType.vendor:
        label = 'Contrata';
        color = AppColors.financialAccent;
        break;
      case SearchResultType.document:
        label = 'Doc.';
        color = AppColors.invoiceAccent;
        break;
      case SearchResultType.opportunity:
        label = 'Oportunidad';
        color = AppColors.secondary;
        break;
      case SearchResultType.asset:
        label = 'Equipos';
        color = AppColors.planAccent;
        break;
      case SearchResultType.catalogItem:
        label = 'Catálogo';
        color = AppColors.secondaryDark;
        break;
      case SearchResultType.teamMember:
        label = 'Equipo';
        color = AppColors.messageAccent;
        break;
      default:
        return const SizedBox.shrink();
    }

    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final chrome = ChromeColors.of(context);
    return CompositedTransformTarget(
      link: _layerLink,
      child: KeyboardListener(
        focusNode: FocusNode(),
        onKeyEvent: _handleKeyEvent,
        child: SizedBox(
          width: widget.expanded ? 350 : 200,
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            onChanged: _onSearchChanged,
            onSubmitted: (_) => _submitCurrentQuery(),
            decoration: InputDecoration(
              hintText: 'Buscar...',
              hintStyle: chrome.isDark
                  ? const TextStyle(color: AppColors.textTertiary)
                  : null,
              prefixIcon: Icon(
                Icons.search,
                size: 20,
                color: chrome.isDark ? AppColors.textTertiary : null,
              ),
              suffixIcon: _controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _controller.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                borderSide: BorderSide.none,
              ),
              filled: true,
              fillColor: chrome.isDark
                  ? AppColors.surface
                  : Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.3),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 0,
                horizontal: AppSpacing.md,
              ),
              isDense: true,
            ),
          ),
        ),
      ),
    );
  }
}

enum _AiScopeType { workspace, project, customer, task }

class _AiScopeResolution {
  final _AiScopeType type;
  final SearchResult? result;
  final List<SearchResult> options;
  final String source;

  const _AiScopeResolution._({
    required this.type,
    required this.source,
    this.result,
    this.options = const [],
  });

  factory _AiScopeResolution.workspace({String source = 'workspace'}) {
    return _AiScopeResolution._(
      type: _AiScopeType.workspace,
      source: source,
    );
  }

  factory _AiScopeResolution.resolved(
    SearchResult result, {
    required String source,
  }) {
    return _AiScopeResolution._(
      type: _scopeTypeForResult(result.type),
      result: result,
      source: source,
    );
  }

  factory _AiScopeResolution.ambiguous(
    List<SearchResult> options, {
    String source = 'ambiguous',
  }) {
    return _AiScopeResolution._(
      type: _AiScopeType.workspace,
      options: options,
      source: source,
    );
  }

  bool get isAmbiguous => options.isNotEmpty;

  String get displayLabel {
    return switch (type) {
      _AiScopeType.project => 'Proyecto: ${result?.title ?? ''}'.trim(),
      _AiScopeType.customer => 'Cliente: ${result?.title ?? ''}'.trim(),
      _AiScopeType.task => 'Tarea: ${result?.title ?? ''}'.trim(),
      _AiScopeType.workspace => 'Resumen del espacio de trabajo',
    };
  }
}

class _ScoredSearchResult {
  final SearchResult result;
  final double score;

  const _ScoredSearchResult(this.result, this.score);
}

class _AiEntityClassification {
  final String entityType;
  final String? entityHint;
  final double confidence;

  const _AiEntityClassification({
    required this.entityType,
    this.entityHint,
    this.confidence = 0,
  });

  bool get isResolvable =>
      entityType == 'project' ||
      entityType == 'customer' ||
      entityType == 'task' ||
      entityType == 'workspace';

  factory _AiEntityClassification.fromJson(Map<String, dynamic> json) {
    final rawType = (json['entityType'] ?? json['entity_type'] ?? 'unknown')
        .toString()
        .trim()
        .toLowerCase();
    final normalizedType = switch (rawType) {
      'client' => 'customer',
      'job' => 'project',
      'item' => 'task',
      _ => rawType,
    };
    final rawConfidence = json['confidence'];
    final confidence = rawConfidence is num
        ? rawConfidence.toDouble()
        : double.tryParse(rawConfidence?.toString() ?? '') ?? 0;
    final hint = json['entityHint'] ?? json['entity_hint'];

    return _AiEntityClassification(
      entityType: normalizedType,
      entityHint: hint?.toString().trim().isEmpty ?? true
          ? null
          : hint.toString().trim(),
      confidence: confidence.clamp(0, 1).toDouble(),
    );
  }
}

_AiScopeType _scopeTypeForResult(SearchResultType type) {
  return switch (type) {
    SearchResultType.project => _AiScopeType.project,
    SearchResultType.customer => _AiScopeType.customer,
    SearchResultType.task => _AiScopeType.task,
    _ => _AiScopeType.workspace,
  };
}

String _searchResultTypeLabel(SearchResultType type) {
  return switch (type) {
    SearchResultType.project => 'Proyecto',
    SearchResultType.task => 'Tarea',
    SearchResultType.customer => 'Cliente',
    SearchResultType.vendor => 'Contrata',
    SearchResultType.document => 'Documento',
    SearchResultType.opportunity => 'Oportunidad',
    SearchResultType.asset => 'Equipos',
    SearchResultType.catalogItem => 'Catálogo',
    SearchResultType.teamMember => 'Equipo',
    SearchResultType.aiSuggestion => 'AI',
  };
}

IconData _searchResultTypeIcon(SearchResultType type) {
  return switch (type) {
    SearchResultType.project => Icons.folder_outlined,
    SearchResultType.task => Icons.task_alt,
    SearchResultType.customer => Icons.person_outline,
    SearchResultType.vendor => Icons.store_outlined,
    SearchResultType.document => Icons.description_outlined,
    SearchResultType.opportunity => Icons.trending_up,
    SearchResultType.asset => Icons.handyman_outlined,
    SearchResultType.catalogItem => Icons.inventory_2_outlined,
    SearchResultType.teamMember => Icons.badge_outlined,
    SearchResultType.aiSuggestion => Icons.auto_awesome_outlined,
  };
}

