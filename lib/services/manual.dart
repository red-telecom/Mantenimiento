import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/user_role.dart';
import '../providers/auth_provider.dart';

/// Quién usa cada artículo. Ordena la ayuda; lo que se ve lo deciden los permisos.
const perfilesAyuda = {
  'administracion': 'Administración',
  'coordinacion': 'Coordinación',
  'ingenieria': 'Ingeniería',
  'tecnico': 'Trabajo en campo',
};

class Paso {
  Paso(Map<String, dynamic> j)
      : texto = j['texto'],
        ruta = j['ruta'],
        control = j['control'];

  final String texto;

  /// Pantalla donde se da el paso, si cambia.
  final String? ruta;

  /// Rótulo exacto del botón o campo que señala «Guíame».
  final String? control;
}

class Articulo {
  Articulo(Map<String, dynamic> j)
      : id = j['id'],
        titulo = j['titulo'],
        modulo = j['modulo'],
        ruta = j['ruta'],
        permiso = (j['permiso'] as List?)?.cast(),
        perfiles = (j['perfiles'] as List).cast(),
        para = j['para'],
        requisitos = j['requisitos'],
        pasos = [for (final p in j['pasos'] as List) Paso(p)],
        ejemplo = j['ejemplo'],
        avisos = (j['avisos'] as List? ?? const []).cast(),
        problemas = [
          for (final p in j['problemas'] as List? ?? const [])
            (p['si'] as String, p['entonces'] as String),
        ],
        palabras = (j['palabras'] as List? ?? const []).cast(),
        relacionados = (j['relacionados'] as List? ?? const []).cast();

  final String id, titulo, modulo, ruta, para;
  final String? requisitos, ejemplo;
  final List<String>? permiso;
  final List<String> perfiles, avisos, palabras, relacionados;
  final List<Paso> pasos;
  final List<(String, String)> problemas;
}

class Novedad {
  Novedad(Map<String, dynamic> j)
      : fecha = DateTime.parse(j['fecha']),
        titulo = j['titulo'],
        texto = j['texto'],
        articulo = j['articulo'];

  final DateTime fecha;
  final String titulo, texto;
  final String? articulo;
}

/// Manual de uso de la aplicación (MR-064). Va dentro de la propia compilación: no puede hablar de otra versión.
/// Aquí solo está lo que puede ver quien lo lee.
class Manual {
  Manual(Map<String, dynamic> j, bool Function(String modulo, String nivel) puede)
      : modulos = {
          for (final m in (j['modulos'] as Map<String, dynamic>).entries)
            m.key: (m.value['nombre'] as String, m.value['ruta'] as String),
        } {
    for (final a in j['articulos'] as List) {
      final articulo = Articulo(a);
      final p = articulo.permiso;
      if (p == null || puede(p[0], p[1])) articulos[articulo.id] = articulo;
    }
    novedades = [
      for (final n in j['novedades'] as List)
        if (n['articulo'] == null || articulos.containsKey(n['articulo']))
          Novedad(n),
    ];
    Map<String, List<Articulo>> porPerfil(String clave) => {
          for (final p in perfilesAyuda.keys)
            p: [
              for (final id in j[clave][p] as List)
                if (articulos[id] != null) articulos[id]!,
            ],
        };
    inicio = porPerfil('inicio');
    formacion = porPerfil('formacion');
  }

  static Map<String, dynamic>? _json;

  static Future<Manual> leer(AuthProvider acceso) async {
    _json ??= jsonDecode(await rootBundle
        .loadString('supabase/functions/_shared/manual.json', cache: false));
    final p = acceso.effectivePermissions;
    // Como gestiona_incidencias en la base de datos: quien solo ve su trabajo asignado escribe en él, pero no gestiona el de otros.
    final soloSuyo = !p.isAdmin &&
        acceso.rolePermissions?.legacyMemberRole == UserRole.fieldTechnician;
    return Manual(
        _json!,
        (modulo, nivel) => nivel == 'gestiona'
            ? !soloSuyo && p.hasModuleAccess(modulo, 'write')
            : p.hasModuleAccess(modulo, nivel));
  }

  /// Nombre y ruta de cada módulo.
  final Map<String, (String, String)> modulos;
  final articulos = <String, Articulo>{};
  late final List<Novedad> novedades;
  late final Map<String, List<Articulo>> inicio;

  /// Recorrido de formación de cada perfil, en el orden en que se aprende.
  late final Map<String, List<Articulo>> formacion;

  List<Articulo> deModulo(String modulo) =>
      [...articulos.values.where((a) => a.modulo == modulo)];

  /// Artículos de la pantalla [ubicacion]: primero los suyos, después los del módulo.
  List<Articulo> dePantalla(Uri ubicacion) {
    bool dentro(String ruta) {
      final r = Uri.parse(ruta).path;
      return ubicacion.path == r || (r != '/' && ubicacion.path.startsWith('$r/'));
    }

    final suyos = articulos.values.where((a) => dentro(a.ruta)).toList()
      ..sort((a, b) => b.ruta.length - a.ruta.length);
    final modulo = suyos.firstOrNull?.modulo;
    return [
      ...suyos,
      ...articulos.values
          .where((a) => a.modulo == modulo && !suyos.contains(a)),
    ];
  }

  /// Los que contienen lo que se busca, de más a menos parecido. Pesa más el título que el resto del texto.
  List<Articulo> buscar(String texto) {
    final buscadas = palabrasDe(texto);
    if (buscadas.isEmpty) return const [];
    final puntos = <Articulo, double>{};
    for (final a in articulos.values) {
      final zonas = [
        (6.0, '${a.titulo} ${a.palabras.join(' ')}'),
        (3.0, '${a.para} ${modulos[a.modulo]?.$1}'),
        (
          1.0,
          [
            for (final p in a.pasos) p.texto,
            ...a.avisos,
            for (final (si, entonces) in a.problemas) '$si $entonces',
          ].join(' ')
        ),
      ].map((z) => (z.$1, palabrasDe(z.$2))).toList();
      var total = 0.0, halladas = 0;
      for (final b in buscadas) {
        final mejor = zonas
            .where((z) => z.$2.any((w) => w.startsWith(b)))
            .firstOrNull
            ?.$1;
        if (mejor == null) continue;
        total += mejor;
        halladas++;
      }
      // Con frases largas basta la mitad de las palabras; con una o dos hacen falta todas.
      if (halladas > 0 && halladas * 2 >= buscadas.length && (buscadas.length > 2 || halladas == buscadas.length)) {
        puntos[a] = total * halladas / buscadas.length;
      }
    }
    return puntos.keys.toList()
      ..sort((a, b) => puntos[b]!.compareTo(puntos[a]!));
  }
}

const _vacias = {
  'como', 'para', 'por', 'que', 'una', 'uno', 'unos', 'unas', 'los', 'las', 'del', 'con', 'sin', 'donde', 'cuando', //
  'puedo', 'quiero', 'hago', 'hacer', 'hay', 'esta', 'este', 'esto', 'mis', 'sus', 'the', 'necesito', 'ver', 'sobre', 'desde', //
};

/// Palabras con significado, sin tildes y con el plural y la terminación verbal recortados.
Set<String> palabrasDe(String texto) => {
      for (final w in texto
          .toLowerCase()
          .replaceAllMapped(RegExp('[áéíóúüñ]'),
              (m) => 'aeiouun'['áéíóúüñ'.indexOf(m[0]!)])
          .split(RegExp('[^a-z0-9]+')))
        if ((w.length > 2 || w == 'ia') && !_vacias.contains(w))
          w
              .replaceFirst(RegExp(r'(?<=...)(es|s)$'), '')
              .replaceFirst(RegExp(r'(?<=...)(ar|er|ir|o|a|e)$'), ''),
    };

/// Cambia al pasar a otra empresa o al cargarse otros permisos: entonces hay que volver a leer el manual.
Object accesoDe(AuthProvider acceso) =>
    (acceso.appUser?.currentWorkspaceId, acceso.rolePermissions);

/// Perfil de ayuda que se propone a quien entra. Se puede cambiar en la pantalla.
String perfilDe(AuthProvider acceso) {
  final p = acceso.effectivePermissions;
  if (p.isAdmin) return 'administracion';
  if (acceso.isFieldMode) return 'tecnico';
  return p.hasModuleAccess('knowledge_review', 'write') ||
          (p.hasModuleAccess('knowledge', 'write') &&
              !p.hasModuleAccess('work_orders', 'write'))
      ? 'ingenieria'
      : 'coordinacion';
}

/// Si [actual] es la pantalla [ruta], con sus parámetros.
bool enPantalla(Uri actual, String ruta) {
  final r = Uri.parse(ruta);
  return r.path == actual.path &&
      r.queryParameters.entries
          .every((e) => actual.queryParameters[e.key] == e.value);
}
