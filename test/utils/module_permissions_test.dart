import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/models/user_role.dart';
import 'package:taskfleet_ops/utils/module_permissions.dart';

void main() {
  test('todos los módulos tienen grupo, nombre y descripción', () {
    final claves = orderedModuleKeys.toSet();
    expect(moduleGroups.keys.toSet(), claves);
    expect(modulePermissionLabels.keys.toSet(), claves);
    expect(modulePermissionDescriptions.keys.toSet(), claves);
  });

  test('al guardar, los módulos retirados quedan sin acceso', () {
    final guardado = modulePermissionsForDb({
      'projects': 'read',
      'time_tracking': 'write',
    });
    expect(guardado['projects'], 'read');
    expect(guardado['time_tracking'], 'none');
    expect(guardado['estimating'], 'none');
    expect(orderedModuleKeys, isNot(contains('time_tracking')));
  });

  test('un rol externo no escribe en ningún módulo', () {
    for (final rol in [UserRole.client, UserRole.vendor]) {
      expect(defaultPermissionsForRole(rol).values, isNot(contains('write')));
    }
  });
}
