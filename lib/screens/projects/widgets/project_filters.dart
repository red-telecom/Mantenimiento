
enum ProjectSortOption {
  recent,
  nameAsc,
  nameDesc,
}

extension ProjectSortOptionLabel on ProjectSortOption {
  String get label {
    switch (this) {
      case ProjectSortOption.recent:
        return 'Recientes';
      case ProjectSortOption.nameAsc:
        return 'Nombre (A-Z)';
      case ProjectSortOption.nameDesc:
        return 'Nombre (Z-A)';
    }
  }
}
