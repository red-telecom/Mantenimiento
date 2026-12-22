import 'package:flutter_test/flutter_test.dart';
import 'package:taskfleet_ops/config/modulos.dart';

void main() {
  test('oculta los módulos ajenos y sus rutas anidadas', () {
    for (final ruta in [
      '/financials',
      '/vehicles/new',
      '/time',
      '/time-tracking/weekly',
      '/opportunities/1/edit',
      '/projects/1/budget',
      '/projects/1/plans/2/scan',
      '/portal',
      '/portal/projects/1',
      '/vendor-portal/work-orders',
      '/documents/create',
      '/sign/abc',
      '/settings/document-numbering',
    ]) {
      expect(rutaOculta(ruta), isTrue, reason: ruta);
    }
  });

  test('mantiene los módulos de mantenimiento', () {
    for (final ruta in [
      '/',
      '/projects',
      '/projects/new',
      '/projects/1',
      '/projects/1/schedule',
      '/projects/budget',
      '/tasks',
      '/work-orders',
      '/work-orders/1',
      '/incidents/1',
      '/inventory',
      '/equipment/1',
      '/timeline',
      '/sign-form/abc',
    ]) {
      expect(rutaOculta(ruta), isFalse, reason: ruta);
    }
  });
}
