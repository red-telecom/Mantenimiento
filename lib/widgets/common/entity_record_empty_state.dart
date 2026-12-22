import 'package:flutter/material.dart';

import 'entity_empty_state.dart';

class EntityRecordEmptyState extends StatelessWidget {
  final bool hasFilters;
  final bool isArchivedView;
  final Animation<double> animation;
  final IconData defaultIcon;
  final String entityPluralLabel;
  final String entitySingularLabel;
  final VoidCallback onClearFilters;
  final VoidCallback onCreate;
  final VoidCallback onShowActive;

  const EntityRecordEmptyState({
    super.key,
    required this.hasFilters,
    required this.isArchivedView,
    required this.animation,
    required this.defaultIcon,
    required this.entityPluralLabel,
    required this.entitySingularLabel,
    required this.onClearFilters,
    required this.onCreate,
    required this.onShowActive,
  });

  @override
  Widget build(BuildContext context) {
    return EntityEmptyState(
      hasFilters: hasFilters,
      animation: animation,
      filteredIcon: Icons.search_off,
      defaultIcon: defaultIcon,
      filteredTitle: isArchivedView
          ? 'Sin resultados: $entityPluralLabel en el archivo'
          : 'Sin resultados: $entityPluralLabel',
      defaultTitle: 'Aún no hay $entityPluralLabel',
      filteredSubtitle: isArchivedView
          ? 'Prueba a cambiar los filtros o vuelve a la lista activa'
          : 'Prueba a cambiar los filtros o la búsqueda',
      defaultSubtitle: 'Crea el primer registro para empezar',
      onClearFilters: onClearFilters,
      createLabel: isArchivedView
          ? 'Mostrar $entityPluralLabel en activo'
          : 'Crear $entitySingularLabel',
      onCreate: isArchivedView ? onShowActive : onCreate,
    );
  }
}
