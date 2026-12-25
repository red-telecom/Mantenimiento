import 'dart:convert';
import 'dart:typed_data';

/// Lectura de un correo guardado (.eml) o pegado, para proponer los campos de un aviso (MR-024).
///
/// Solo propone: la persona revisa antes de registrar. No conoce el formato de ningún operador; el identificador del
/// operador no se deduce hasta tener muestras reales (MR-003), que se añadirían en [proponerAviso].
class Correo {
  const Correo({
    this.asunto = '',
    this.remitente = '',
    this.fecha,
    this.messageId,
    this.texto = '',
    this.adjuntos = const [],
    this.errores = const [],
  });

  final String asunto, remitente, texto;
  final DateTime? fecha;
  final String? messageId;
  final List<({String nombre, Uint8List datos})> adjuntos;

  /// Partes que no se han podido leer. El original se guarda igualmente.
  final List<String> errores;
}

final _cabecera = RegExp(r'^([A-Za-z][A-Za-z0-9-]*)\s*:\s*(.*)$');

/// Lee un fichero .eml. Lanza [FormatException] si no es un correo.
Correo leerEml(Uint8List bytes) {
  // latin1 conserva cada byte: la codificación real se aplica después, parte por parte.
  final (cabeceras, cuerpo) = _separar(latin1.decode(bytes));
  if (!cabeceras.containsKey('from') && !cabeceras.containsKey('subject')) {
    throw const FormatException('El fichero no tiene cabeceras de correo');
  }
  final adjuntos = <({String nombre, Uint8List datos})>[];
  final errores = <String>[];
  final planos = <String>[], enriquecidos = <String>[];
  _parte(cabeceras, cuerpo, adjuntos, planos, enriquecidos, errores, 0);
  return Correo(
    asunto: _palabras(cabeceras['subject'] ?? ''),
    remitente: _palabras(cabeceras['from'] ?? ''),
    fecha: _fecha(cabeceras['date']),
    messageId: cabeceras['message-id']?.trim(),
    texto: (planos.isNotEmpty ? planos : enriquecidos.map(_sinEtiquetas))
        .join('\n')
        .trim(),
    adjuntos: adjuntos,
    errores: errores,
  );
}

const _nombresPegados = {
  'from': 'from',
  'de': 'from',
  'subject': 'subject',
  'asunto': 'subject',
  'date': 'date',
  'fecha': 'date',
  'enviado': 'date',
  'enviado el': 'date',
  'to': 'to',
  'para': 'to',
  'cc': 'cc',
};

/// Texto copiado de un programa de correo. Las cabeceras del principio se reconocen en castellano o inglés;
/// si no hay ninguna, todo es contenido.
Correo leerPegado(String pegado) {
  final lineas = const LineSplitter().convert(pegado.trim());
  final cabeceras = <String, String>{};
  var i = 0;
  for (; i < lineas.length; i++) {
    final linea = lineas[i].trim();
    final dos = linea.indexOf(':');
    if (dos < 0 || dos > 20) break; // sin esto, una línea enorme sin «:» atasca la expresión
    final m = RegExp(r'^\*?([A-Za-zñ ]+?)\*?\s*:\*?\s*(.*)$').firstMatch(linea);
    final nombre = m == null ? null : _nombresPegados[m[1]!.toLowerCase()];
    if (nombre == null) break;
    cabeceras[nombre] = m![2]!.trim();
  }
  return Correo(
    asunto: cabeceras['subject'] ?? '',
    remitente: cabeceras['from'] ?? '',
    fecha: _fecha(cabeceras['date']),
    texto: lineas.skip(i).join('\n').trim(),
  );
}

/// El mensaje de una conversación como punto de partida de un aviso. El identificador del operador no se deduce:
/// lo escribe la persona. El del mensaje hace que registrarlo otra vez no duplique, y el de un correo coincide con su .eml.
({Correo correo, bool esCorreo}) avisoDeMensaje(Map<String, dynamic> m) {
  final c = m['correo'] as Map?;
  return (
    correo: Correo(
      asunto: c?['asunto'] as String? ?? '',
      remitente: c?['de'] as String? ?? '',
      fecha: DateTime.tryParse(m['creado_en'] as String? ?? ''),
      messageId: c?['mensaje_id'] as String? ?? 'com:${m['id']}',
      texto: m['texto'] as String? ?? '',
    ),
    esCorreo: m['canal'] == 'correo',
  );
}

/// Campos propuestos para el alta del aviso.
({String origen, String asunto, String contenido}) proponerAviso(Correo c) {
  final dominio = RegExp(r'@([A-Za-z0-9.-]+)').firstMatch(c.remitente)?[1];
  return (
    origen: dominio?.toLowerCase() ?? c.remitente,
    asunto: c.asunto,
    contenido: c.texto,
  );
}

(Map<String, String>, String) _separar(String texto) {
  final corte = RegExp(r'\r?\n\r?\n').firstMatch(texto);
  final arriba = corte == null ? texto : texto.substring(0, corte.start);
  final partes = <String, StringBuffer>{};
  StringBuffer? ultima;
  // shortcut: cada cabecera se corta en [_topeCabecera]; ninguna de las que se leen se acerca.
  void anadir(String s) {
    final resto = _topeCabecera - ultima!.length;
    if (resto > 0) ultima.write(s.length > resto ? s.substring(0, resto) : s);
  }

  for (final linea in const LineSplitter().convert(arriba)) {
    if (ultima != null && (linea.startsWith(' ') || linea.startsWith('\t'))) {
      anadir(' ${linea.trim()}');
      continue;
    }
    final m = _cabecera.firstMatch(linea);
    if (m == null) continue;
    final nombre = m[1]!.toLowerCase();
    // Una cabecera repetida no sustituye a la primera, ni se le pegan sus continuaciones.
    final repetida = partes.containsKey(nombre);
    ultima = repetida ? StringBuffer() : partes.putIfAbsent(nombre, StringBuffer.new);
    anadir(m[2]!);
  }
  final cabeceras = {for (final e in partes.entries) e.key: e.value.toString()};
  return (cabeceras, corte == null ? '' : texto.substring(corte.end));
}

const _topeCabecera = 16000;

/// Parámetro de una cabecera, con o sin comillas y en la forma extendida `nombre*=utf-8''...`.
String? _parametro(String? cabecera, String nombre) {
  if (cabecera == null) return null;
  final extendido = RegExp("$nombre\\*=([\\w-]+)''([^;]+)", caseSensitive: false)
      .firstMatch(cabecera);
  if (extendido != null) {
    try {
      return Uri.decodeComponent(extendido[2]!.trim());
    } on ArgumentError {
      return extendido[2]!.trim();
    }
  }
  final m = RegExp('(?:^|;)\\s*$nombre=(?:"([^"]*)"|([^;\\s]+))',
          caseSensitive: false)
      .firstMatch(cabecera);
  final valor = m?[1] ?? m?[2];
  return valor == null ? null : _palabras(valor);
}

void _parte(
  Map<String, String> cabeceras,
  String cuerpo,
  List<({String nombre, Uint8List datos})> adjuntos,
  List<String> planos,
  List<String> enriquecidos,
  List<String> errores,
  int profundidad,
) {
  final tipo = cabeceras['content-type'] ?? 'text/plain';
  final clase = tipo.split(';').first.trim().toLowerCase();
  if (clase.startsWith('multipart/')) {
    final limite = _parametro(tipo, 'boundary');
    if (limite == null || profundidad > 8) {
      errores.add('Una parte del mensaje está mal formada');
      return;
    }
    final trozos = '\n$cuerpo'
        .split(RegExp('\\r?\\n--${RegExp.escape(limite)}'));
    for (final trozo in trozos.skip(1)) {
      if (trozo.startsWith('--')) break;
      final (c, b) = _separar(trozo.replaceFirst(RegExp(r'^[ \t]*\r?\n'), ''));
      _parte(c, b, adjuntos, planos, enriquecidos, errores, profundidad + 1);
    }
    return;
  }
  final disposicion = cabeceras['content-disposition'];
  var nombre = _parametro(disposicion, 'filename') ?? _parametro(tipo, 'name');
  if (nombre == null && clase == 'message/rfc822') nombre = 'mensaje.eml';
  final Uint8List datos;
  try {
    datos = _decodificar(cuerpo, cabeceras['content-transfer-encoding']);
  } on FormatException {
    errores.add('No se puede leer ${nombre ?? 'una parte del mensaje'}');
    return;
  }
  if (nombre != null ||
      (disposicion?.trim().toLowerCase().startsWith('attachment') ?? false) ||
      !clase.startsWith('text/')) {
    adjuntos.add((nombre: nombre ?? 'adjunto-${adjuntos.length + 1}', datos: datos));
    return;
  }
  final texto = _texto(datos, _parametro(tipo, 'charset'));
  (clase == 'text/html' ? enriquecidos : planos).add(texto);
}

Uint8List _decodificar(String cuerpo, String? codificacion) {
  switch (codificacion?.trim().toLowerCase()) {
    case 'base64':
      return base64.decode(base64.normalize(cuerpo.replaceAll(RegExp(r'\s'), '')));
    case 'quoted-printable':
      return _qp(cuerpo);
    default:
      return latin1.encode(cuerpo);
  }
}

Uint8List _qp(String texto) {
  final limpio = texto.replaceAll(RegExp(r'=\r?\n'), '');
  final salida = <int>[];
  for (var i = 0; i < limpio.length; i++) {
    if (limpio[i] == '=' && i + 2 < limpio.length) {
      final n = int.tryParse(limpio.substring(i + 1, i + 3), radix: 16);
      if (n != null) {
        salida.add(n);
        i += 2;
        continue;
      }
    }
    salida.add(limpio.codeUnitAt(i) & 0xff);
  }
  return Uint8List.fromList(salida);
}

// shortcut: solo UTF-8 y latin1/windows-1252 aproximado; añadir otras codificaciones si aparecen en las muestras.
String _texto(List<int> datos, String? codificacion) {
  final c = codificacion?.toLowerCase() ?? '';
  if (c.startsWith('iso-8859') || c.startsWith('windows-125')) {
    return latin1.decode(datos);
  }
  return utf8.decode(datos, allowMalformed: true);
}

/// Palabras codificadas de las cabeceras: `=?utf-8?B?...?=`.
String _palabras(String valor) {
  final patron = RegExp(r'=\?([^?]+)\?([bBqQ])\?([^?]*)\?=');
  // El espacio entre dos palabras codificadas no forma parte del texto.
  final unido = valor.replaceAll(RegExp(r'\?=\s+=\?'), '?==?');
  if (!patron.hasMatch(unido)) {
    // Cabecera sin codificar: puede venir en UTF-8.
    try {
      return utf8.decode(latin1.encode(valor));
    } catch (_) {
      return valor;
    }
  }
  return unido.replaceAllMapped(patron, (m) {
    try {
      final datos = m[2]!.toLowerCase() == 'b'
          ? base64.decode(base64.normalize(m[3]!))
          : _qp(m[3]!.replaceAll('_', ' '));
      return _texto(datos, m[1]);
    } on FormatException {
      return m[0]!;
    }
  }).trim();
}

const _meses = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// Fecha de la cabecera (RFC 5322). Otros formatos quedan sin fecha: no se adivinan.
DateTime? _fecha(String? valor) {
  final m = RegExp(r'(\d{1,2}) ([A-Za-z]{3}) (\d{4}) (\d{2}):(\d{2})(?::(\d{2}))? *([+-]\d{4}|GMT|UTC|UT)')
      .firstMatch(valor ?? '');
  if (m == null) return null;
  final mes = _meses.indexOf(m[2]!.toLowerCase()) + 1;
  if (mes == 0) return null;
  var f = DateTime.utc(int.parse(m[3]!), mes, int.parse(m[1]!), int.parse(m[4]!),
      int.parse(m[5]!), int.parse(m[6] ?? '0'));
  final zona = m[7]!;
  if (zona.startsWith('+') || zona.startsWith('-')) {
    final d = Duration(
        hours: int.parse(zona.substring(1, 3)),
        minutes: int.parse(zona.substring(3)));
    f = zona.startsWith('+') ? f.subtract(d) : f.add(d);
  }
  return f;
}

/// Texto de un HTML en una sola pasada: con expresiones regulares, miles de `<` sin cerrar congelan la interfaz.
String _sinEtiquetas(String html) {
  final salida = StringBuffer();
  final sinCierre = <String>{};
  var i = 0;
  while (i < html.length) {
    final abre = html.indexOf('<', i);
    final cierra = abre < 0 ? -1 : html.indexOf('>', abre);
    if (cierra < 0) break;
    salida.write(html.substring(i, abre));
    i = cierra + 1;
    final etiqueta = html.substring(abre + 1, cierra);
    final oculta = RegExp(r'(style|script)', caseSensitive: false).matchAsPrefix(etiqueta)?[1]?.toLowerCase();
    if (oculta != null && !sinCierre.contains(oculta)) {
      final fin = html.indexOf(RegExp('</$oculta>', caseSensitive: false), i);
      if (fin < 0) {
        sinCierre.add(oculta);
      } else {
        i = fin + oculta.length + 3;
      }
    } else if (RegExp(r'^(br\s*/?|/(p|div|tr|li|h\d))$', caseSensitive: false).hasMatch(etiqueta)) {
      salida.write('\n');
    }
  }
  salida.write(html.substring(i));
  return salida
      .toString()
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
}
