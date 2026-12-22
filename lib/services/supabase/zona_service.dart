import 'package:supabase_flutter/supabase_flutter.dart';

typedef Fila = Map<String, dynamic>;

const nivelesZona = {
  'comunidad': 'Comunidad autónoma',
  'provincia': 'Provincia',
  'localidad': 'Localidad',
  'operativa': 'Zona operativa',
};

/// Nivel que puede contener cada nivel de zona, si contiene alguno.
const nivelInferior = {'comunidad': 'provincia', 'provincia': 'localidad'};

/// Lista en orden de árbol, con la profundidad de cada fila. Sirve para zonas y para tipos y subtipos.
List<({Fila fila, int profundidad})> enArbol(List<Fila> filas) {
  final hijos = <String?, List<Fila>>{};
  for (final f in filas) {
    hijos.putIfAbsent(f['superior_id'] as String?, () => []).add(f);
  }
  final salida = <({Fila fila, int profundidad})>[];
  void baja(String? superior, int profundidad) {
    for (final f in hijos[superior] ?? const <Fila>[]) {
      salida.add((fila: f, profundidad: profundidad));
      baja(f['id'] as String, profundidad + 1);
    }
  }

  baja(null, 0);
  return salida;
}

/// Zonas, tipos de infraestructura y asignaciones con vigencia (MR-015 a MR-017).
/// Las reglas y los permisos los aplica la base de datos.
class ZonaService {
  ZonaService(this._empresa);

  final String _empresa;
  final _bd = Supabase.instance.client;

  /// Personas de la empresa, con el nombre que se muestra.
  Future<Map<String?, String>> personas() async {
    final miembros = await _bd
        .from('workspace_members')
        .select('user_id')
        .eq('workspace_id', _empresa);
    final personas = await _bd
        .from('users')
        .select('id, display_name, email')
        .inFilter('id', [for (final m in miembros) m['user_id'] as String])
        .order('display_name');
    return {
      for (final p in personas)
        p['id'] as String:
            (p['display_name'] ?? p['email'] ?? 'Sin nombre') as String,
    };
  }

  Future<List<Fila>> zonas() =>
      _bd.from('zonas').select().eq('workspace_id', _empresa).order('nombre');

  Future<List<Fila>> tipos() => _bd
      .from('tipos_infraestructura')
      .select()
      .eq('workspace_id', _empresa)
      .order('nombre');

  Future<List<Fila>> asignaciones() => _bd
      .from('zona_infraestructuras')
      .select()
      .eq('workspace_id', _empresa)
      .order('vigente_desde', ascending: false);

  Future<List<Fila>> agrupaciones() =>
      _bd.from('zona_agrupaciones').select().eq('workspace_id', _empresa);

  Future<void> guardar(String tabla, Fila datos, {String? id}) => id == null
      ? _bd.from(tabla).insert({...datos, 'workspace_id': _empresa})
      : _bd.from(tabla).update(datos).eq('id', id);

  Future<void> borrar(String tabla, String id) =>
      _bd.from(tabla).delete().eq('id', id);

  Future<void> agrupar(String operativa, String zona, bool incluir) => incluir
      ? _bd.from('zona_agrupaciones').insert({
          'workspace_id': _empresa,
          'operativa_id': operativa,
          'zona_id': zona,
        })
      : _bd
          .from('zona_agrupaciones')
          .delete()
          .eq('operativa_id', operativa)
          .eq('zona_id', zona);
}
