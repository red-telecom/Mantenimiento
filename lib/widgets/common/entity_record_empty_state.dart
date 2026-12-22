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
          ? 'No se han encontrado $entityPluralLabel en el archivo'
          : 'No se han encontrado $entityPluralLabel',
      defaultTitle: 'Aún no hay $entityPluralLabel',
      filteredSubtitle: isArchivedView
          ? 'Prueba a cambiar los filtros o vuelve a $entityPluralLabel en activo'
          : 'Prueba a cambiar los filtros o la búsqueda',
      defaultSubtitle: 'Añade tu primer registro de $entitySingularLabel para empezar',
      onClearFilters: onClearFilters,
      createLabel: isArchivedView
          ? 'Mostrar ${_capitalize(entityPluralLabel)} en activo'
          : 'Crear tu primer registro de ${_capitalize(entitySingularLabel)}',
      onCreate: isArchivedView ? onShowActive : onCreate,
    );
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}
