import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'zona_service.dart';

const estadosConocimiento = {
  'borrador': 'Borrador',
  'revision': 'En revisión',
  'publicada': 'Publicada',
  'sustituida': 'Sustituida',
  'retirada': 'Retirada',
};

const tiposFichero = {
  'pdf': 'application/pdf',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'md': 'text/markdown',
};
const maximoFichero = 15 * 1024 * 1024;

/// Por qué no se puede subir un fichero, o null si es válido.
String? rechazoFichero(String nombre, int bytes) {
  final extension = nombre.split('.').last.toLowerCase();
  if (!nombre.contains('.') || !tiposFichero.containsKey(extension)) {
    return 'Solo se admiten PDF, DOCX, XLSX y MD.';
  }
  if (bytes == 0) return 'El fichero está vacío.';
  return bytes > maximoFichero ? 'El fichero supera los 15 MB.' : null;
}

/// «Manual X, versión 2, página 4».
String cita(Fila fuente) => [
      fuente['titulo'],
      'versión ${fuente['numero']}',
      if ((fuente['ubicacion'] as String?)?.isNotEmpty ?? false)
        fuente['ubicacion'],
    ].join(', ');

/// La versión que representa a cada documento o pregunta: la que está en preparación y, si no hay, la más reciente.
List<List<Fila>> porSeries(List<Fila> versiones) {
  final series = <Object?, List<Fila>>{};
  for (final v in versiones) {
    (series[v['serie']] ??= []).add(v);
  }
  for (final s in series.values) {
    s.sort((a, b) => (b['numero'] as int).compareTo(a['numero'] as int));
  }
  return series.values.toList()
    ..sort((a, b) => (a.first['titulo'] as String)
        .toLowerCase()
        .compareTo((b.first['titulo'] as String).toLowerCase()));
}

/// Aviso sobre la vigencia de una versión publicada, o null si no hay nada que decir.
String? avisoVigencia(Fila v, DateTime ahora) {
  if (v['estado'] != 'publicada') return null;
  final hoy = DateTime.utc(ahora.year, ahora.month, ahora.day);
  int? dias(String clave) => v[clave] == null
      ? null
      : DateTime.parse('${v[clave]}T00:00:00Z').difference(hoy).inDays;
  final hasta = dias('vigente_hasta'), desde = dias('vigente_desde');
  if (hasta != null && hasta < 0) return 'Caducado: ya no se encuentra';
  if (hasta != null && hasta <= 30) {
    return switch (hasta) {
      0 => 'Caduca hoy',
      1 => 'Caduca mañana',
      _ => 'Caduca en $hasta días',
    };
  }
  return desde != null && desde > 0 ? 'Todavía no vigente' : null;
}

/// Líneas que cambian entre dos textos: (−1 quitada, 0 igual, 1 añadida).
List<(int, String)> diferencias(String antes, String ahora) {
  final a = antes.split('\n'), b = ahora.split('\n');
  final l = [
    for (var i = 0; i <= a.length; i++) List.filled(b.length + 1, 0)
  ];
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      l[i][j] = a[i] == b[j]
          ? l[i + 1][j + 1] + 1
          : (l[i + 1][j] >= l[i][j + 1] ? l[i + 1][j] : l[i][j + 1]);
    }
  }
  final r = <(int, String)>[];
  var i = 0, j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i] == b[j]) {
      r.add((0, a[i++]));
      j++;
    } else if (j == b.length || (i < a.length && l[i + 1][j] >= l[i][j + 1])) {
      r.add((-1, a[i++]));
    } else {
      r.add((1, b[j++]));
    }
  }
  return r;
}

/// Conocimiento técnico e instrucciones del agente (MR-052 a MR-056).
class ConocimientoService {
  ConocimientoService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  /// shortcut: hasta 1000 versiones; paginar cuando la biblioteca se acerque.
  Future<List<Fila>> versiones() => _bd
      .from('conocimientos')
      .select()
      .eq('workspace_id', empresa)
      .order('created_at', ascending: false)
      .limit(1000);

  /// Con [documento], busca solo en esa versión publicada.
  Future<Fila> consultar(String pregunta, String? zona, String? tipo,
          [String? documento]) async =>
      await _bd.rpc('agente_consultar', params: {
        'p_workspace': empresa,
        'p_pregunta': pregunta,
        'p_zona': zona,
        'p_tipo': tipo,
        if (documento != null) 'p_documento': documento,
      }) as Fila;

  Future<Fila> telegram() async => await _bd
      .rpc('telegram_estado', params: {'p_workspace': empresa}) as Fila;
  Future<void> autorizarTelegram(bool si) => _bd.rpc('telegram_autorizar',
      params: {'p_workspace': empresa, 'p_autorizado': si});
  Future<void> desvincularTelegram() => _bd.rpc('telegram_desvincular');

  /// De un solo uso; caduca a los diez minutos.
  Future<String> codigoTelegram() async => await _bd
      .rpc('telegram_codigo', params: {'p_workspace': empresa}) as String;

  Future<void> valorar(String consulta, bool util, String? comentario) =>
      _bd.rpc('agente_valorar', params: {
        'p_id': consulta,
        'p_util': util,
        'p_comentario': comentario,
      });

  Future<List<Fila>> sinRespuesta() => _bd
      .from('agente_consultas')
      .select()
      .eq('workspace_id', empresa)
      .isFilter('resuelta_con', null)
      .or('fuentes.eq.[],util.is.false')
      .order('created_at', ascending: false)
      .limit(200);

  static const pagina = 100;

  Future<List<Fila>> consultas(
      {String? persona, String? resultado, int desde = 0}) {
    var q = _bd.from('agente_consultas').select().eq('workspace_id', empresa);
    if (persona != null) q = q.eq('autor_id', persona);
    q = switch (resultado) {
      'sin_fuentes' => q.eq('fuentes', '[]'),
      'util' => q.eq('util', true),
      'no_util' => q.eq('util', false),
      'sin_valorar' => q.isFilter('util', null),
      _ => q,
    };
    return q
        .order('created_at', ascending: false)
        .order('id')
        .range(desde, desde + pagina - 1);
  }

  /// Texto de los fragmentos citados que todavía se pueden leer.
  Future<Map<Object?, String>> textos(Iterable<String> fragmentos) async {
    if (fragmentos.isEmpty) return const {};
    final r = await _bd
        .from('conocimiento_fragmentos')
        .select('id, texto')
        .inFilter('id', fragmentos.toList());
    return {for (final f in r) f['id']: f['texto'] as String};
  }

  /// Lo que se ha leído de un documento, para revisarlo antes de publicarlo.
  Future<List<Fila>> leido(String conocimiento) => _bd
      .from('conocimiento_fragmentos')
      .select('ubicacion, texto')
      .eq('conocimiento_id', conocimiento)
      .order('orden');

  Future<void> aPregunta(String consulta) =>
      _bd.rpc('agente_a_pregunta', params: {'p_id': consulta});

  Future<void> guardar(String? id, Fila datos) => id == null
      ? _bd
          .from('conocimientos')
          .insert({...datos, 'clase': 'pregunta', 'workspace_id': empresa})
      : _cambiar(id, datos);

  /// Sin filas cambiadas es que la versión ya no es un borrador.
  Future<void> _cambiar(String id, Fila datos) async {
    final r =
        await _bd.from('conocimientos').update(datos).eq('id', id).select('id');
    if (r.isEmpty) {
      throw const PostgrestException(
          message: 'Esta versión ya no es un borrador. Vuelve a abrirla',
          code: '23514');
    }
  }

  /// Sube el fichero y pide leer su texto. Sin [id] crea el documento.
  Future<void> subir(
      String? id, String nombre, Uint8List datos, Fila campos) async {
    final extension = nombre.split('.').last.toLowerCase();
    final ruta = '$empresa/${const Uuid().v4()}.$extension';
    await _bd.storage.from('conocimiento').uploadBinary(ruta, datos,
        fileOptions: FileOptions(contentType: tiposFichero[extension]));
    final fila = {
      ...campos,
      'ruta': ruta,
      'fichero': nombre,
      'bytes': datos.length,
    };
    if (id == null) {
      final r = await _bd
          .from('conocimientos')
          .insert({
            ...fila,
            'clase': 'documento',
            'extraccion': 'pendiente',
            'workspace_id': empresa,
          })
          .select('id')
          .single();
      id = r['id'] as String;
    } else {
      await _cambiar(id, fila);
    }
    // Si la lectura falla, el documento queda como pendiente y se puede volver a leer.
    try {
      await leer(id);
    } on FunctionException catch (_) {}
  }

  Future<void> leer(String id) =>
      _bd.functions.invoke('conocimiento-extraer', body: {'id': id});

  Future<void> pasar(String id, String estado, [String? motivo]) =>
      _bd.rpc('conocimiento_pasar',
          params: {'p_id': id, 'p_estado': estado, 'p_motivo': motivo});

  Future<void> nuevaVersion(String id) =>
      _bd.rpc('conocimiento_nueva_version', params: {'p_id': id});

  Future<void> borrar(String id) =>
      _bd.from('conocimientos').delete().eq('id', id);

  Future<Uri> original(String conocimiento) async {
    final f = await _bd
        .from('conocimientos')
        .select('ruta')
        .eq('id', conocimiento)
        .single();
    return Uri.parse(await _bd.storage
        .from('conocimiento')
        .createSignedUrl(f['ruta'] as String, 300));
  }

  Future<List<Fila>> instrucciones() => _bd
      .from('agente_instrucciones')
      .select()
      .eq('workspace_id', empresa)
      .order('numero', ascending: false)
      .limit(500);

  Future<void> guardarInstrucciones(
          String? tipo, String texto, String? nota, Object? visto) =>
      _bd.rpc('agente_guardar', params: {
        'p_workspace': empresa,
        'p_tipo': tipo,
        'p_texto': texto,
        'p_nota': nota,
        'p_visto': visto,
      });

  Future<void> pasarInstrucciones(String id, String estado) =>
      _bd.rpc('agente_pasar', params: {'p_id': id, 'p_estado': estado});

  Future<Fila> preparar(
          String pregunta, String? zona, String? tipo, String? prueba) async =>
      await _bd.rpc('agente_preparar', params: {
        'p_workspace': empresa,
        'p_pregunta': pregunta,
        'p_zona': zona,
        'p_tipo': tipo,
        'p_prueba': prueba,
      }) as Fila;

  /// Ejecuta los casos con el borrador, o con lo que está en uso, y guarda el resultado.
  Future<void> probar(String? instruccion) => _bd.rpc('agente_probar',
      params: {'p_workspace': empresa, 'p_prueba': instruccion});

  Future<List<Fila>> pruebas() => _bd
      .from('agente_pruebas')
      .select()
      .eq('workspace_id', empresa)
      .order('created_at', ascending: false)
      .limit(50);

  Future<List<Fila>> casos() => _bd
      .from('agente_casos')
      .select()
      .eq('workspace_id', empresa)
      .order('created_at');

  Future<void> crearCaso(Fila caso) =>
      _bd.from('agente_casos').insert({...caso, 'workspace_id': empresa});

  Future<void> borrarCaso(String id) =>
      _bd.from('agente_casos').delete().eq('id', id);
}
