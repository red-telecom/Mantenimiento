import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'zona_service.dart';

const proveedoresIa = {
  'openrouter': 'OpenRouter',
  'opencode_go': 'OpenCode Go',
  'openai': 'OpenAI',
  'anthropic': 'Anthropic',
  'gemini': 'Google Gemini',
  'deepseek': 'DeepSeek',
  'compatible': 'Otro compatible',
};

const funcionesIa = {
  'consulta': 'Consultas técnicas',
  'diagnostico': 'Diagnóstico complejo',
  'vision': 'Análisis de imágenes',
  'clasificacion': 'Clasificación de tickets',
  'busqueda': 'Búsqueda por significado',
  'documental': 'Análisis de documentos',
  'informes': 'Informes de incidencias',
  'transcripcion': 'Transcripción de notas de voz',
  'asistente': 'Asistente de la ayuda',
};

const capacidadesIa = {
  'texto': 'Texto',
  'imagen': 'Imágenes',
  'json': 'Datos estructurados',
  'vectores': 'Búsqueda (vectores)',
  'audio': 'Audio',
};

/// Desde dónde se ha pedido.
const canalesIa = {
  'aplicacion': 'Aplicación',
  'whatsapp': 'WhatsApp',
  'telegram': 'Telegram',
};

const costesIa = {
  'pendiente': 'Pendiente de coste',
  'definitivo': 'Definitivo',
  'proveedor': 'Lo factura el proveedor',
  'sin_cargo': 'Sin cargo',
};

/// Euros con los decimales que hacen falta para que un importe pequeño no parezca cero.
String euros(num? n) {
  if (n == null) return '—';
  final a = n.abs();
  final decimales = a == 0 || a >= 1 ? 2 : (a >= 0.01 ? 4 : 6);
  return '${NumberFormat.decimalPatternDigits(locale: 'es_ES', decimalDigits: decimales).format(n)} €';
}

String entero(num? n) =>
    n == null ? '—' : NumberFormat.decimalPattern('es_ES').format(n);

/// Filas del CSV de consumo. Los costes solo vienen si los pide quien presta el servicio.
List<List<Object?>> filasConsumo(List<Fila> operaciones,
    {required bool economia, required String Function(Object?) seguro}) {
  Object? n(Object? v) => v is num ? '$v'.replaceAll('.', ',') : v;
  return [
    [
      'Operación', 'Petición', 'Intento', 'Fecha', 'Persona', 'Canal',
      'Conversación', 'Función',
      'Conexión', 'Proveedor', 'Modelo', 'Tokens de entrada',
      'Tokens de salida', 'Gratuito', 'Estado', 'Estado del coste',
      'Importe facturable (€)', 'Estimación con clave propia (€)',
      'Duración (ms)', //
      if (economia) ...[
        'Coste', 'Moneda', 'Cambio a euros', 'Fecha del cambio',
        'Coste (€)', 'Multiplicador', 'Origen del coste', //
      ]
    ],
    for (final o in operaciones)
      [
        o['id'], o['peticion'], o['intento'], o['fecha'],
        seguro(o['persona'] ?? 'Servidor'),
        canalesIa[o['canal']], o['conversacion_id'],
        funcionesIa[o['funcion']],
        o['gestion'] == 'operador' ? 'Del servicio' : 'Propia',
        seguro([proveedoresIa[o['tipo']], o['proveedor']].nonNulls.join(' · ')),
        seguro(o['modelo']),
        o['entrada'], o['salida'], o['gratuito'] == true ? 'Sí' : 'No',
        o['estado'], costesIa[o['coste_estado']],
        n(o['importe']), n(o['estimado']), o['duracion_ms'], //
        if (economia) ...[
          n(o['coste']), o['moneda'], n(o['cambio']), o['cambio_fecha'],
          n(o['coste_euros']), n(o['multiplicador']), o['coste_fuente'], //
        ]
      ]
  ];
}

/// Administración y uso de la inteligencia artificial (MR-058 a MR-061).
class IaService {
  IaService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  /// Las claves y las llamadas a proveedores pasan solo por la función del servidor.
  Future<Fila> llamar(String accion, Fila datos) async {
    try {
      final r = await _bd.functions
          .invoke('ia', body: {'accion': accion, 'empresa': empresa, ...datos});
      return (r.data as Map).cast();
    } on FunctionException catch (e) {
      final d = e.details;
      throw PostgrestException(
          message: d is Map && d['error'] is String
              ? d['error'] as String
              : 'El servicio de inteligencia artificial no responde',
          code: '23514');
    }
  }

  Future<Set<String>> disponibles() async =>
      ((await _bd.rpc('ia_disponibles', params: {'p_workspace': empresa}))
              as List)
          .cast<String>()
          .toSet();

  Future<bool> opera() async =>
      await _bd.rpc('ia_opera', params: {'p_workspace': empresa}) == true;

  Future<Fila> panel() async =>
      (await _bd.rpc('ia_panel', params: {'p_workspace': empresa}) as Map)
          .cast();

  Future<String> guardarConexion(String? id, Fila datos) async =>
      await _bd.rpc('ia_guardar_conexion',
          params: {'p_workspace': empresa, 'p_id': id, 'p': datos}) as String;

  Future<Fila> clave(String conexion, String clave) =>
      llamar('clave', {'conexion': conexion, 'clave': clave});

  Future<Fila> comprobar(String conexion) =>
      llamar('comprobar', {'conexion': conexion});

  Future<void> cambiarConexion(String id, bool activa, bool autorizada) =>
      _bd.rpc('ia_cambiar_conexion', params: {
        'p_id': id,
        'p_activa': activa,
        'p_autorizada': autorizada,
      });

  Future<void> condiciones(String id, String nota) =>
      _bd.rpc('ia_condiciones', params: {'p_id': id, 'p_nota': nota});

  Future<void> borrarConexion(String id) =>
      _bd.rpc('ia_borrar_conexion', params: {'p_id': id});

  Future<List<Fila>> modelos(
          String conexion, String texto, bool gratuitos) async =>
      ((await _bd.rpc('ia_buscar_modelos', params: {
        'p_conexion': conexion,
        'p_texto': texto,
        'p_gratuitos': gratuitos,
      })) as List)
          .cast<Fila>();

  Future<void> cambiarModelo(String id, bool habilitado, [Fila? datos]) =>
      _bd.rpc('ia_cambiar_modelo', params: {
        'p_id': id,
        'p_habilitado': habilitado,
        'p_datos': datos,
      });

  Future<void> guardarFuncion(String funcion, Fila datos) =>
      _bd.rpc('ia_guardar_funcion', params: {
        'p_workspace': empresa,
        'p_funcion': funcion,
        'p': datos,
      });

  Future<void> guardarPresupuesto(num limite, List<int> avisos) =>
      _bd.rpc('ia_guardar_presupuesto', params: {
        'p_workspace': empresa,
        'p_limite': limite,
        'p_avisos': avisos,
      });

  Fila _periodo(DateTime desde, DateTime hasta) => {
        'p_workspace': empresa,
        'p_desde': DateFormat('yyyy-MM-dd').format(desde),
        'p_hasta': DateFormat('yyyy-MM-dd').format(hasta),
      };

  Future<Fila> consumo(DateTime desde, DateTime hasta) async =>
      (await _bd.rpc('ia_consumo', params: _periodo(desde, hasta)) as Map)
          .cast();

  /// La base entrega mil filas por petición: se piden todas las páginas para que el CSV salga completo.
  Future<List<Fila>> detalle(DateTime desde, DateTime hasta,
      {bool economia = false}) async {
    final todas = <Fila>[];
    while (true) {
      final r = ((await _bd.rpc('ia_detalle', params: {
        ..._periodo(desde, hasta),
        'p_economia': economia,
      }).range(todas.length, todas.length + 999)) as List)
          .cast<Fila>();
      todas.addAll(r);
      if (r.length < 1000) return todas;
    }
  }

  Future<Fila> informe(DateTime mes) async =>
      (await _bd.rpc('ia_informe', params: {
        'p_workspace': empresa,
        'p_mes': DateFormat('yyyy-MM-dd').format(mes),
      }) as Map)
          .cast();

  Future<Fila> economia(DateTime desde, DateTime hasta) async =>
      (await _bd.rpc('ia_economia', params: _periodo(desde, hasta)) as Map)
          .cast();

  Future<void> fijarTarifa(num multiplicador, String? nota) =>
      _bd.rpc('ia_fijar_tarifa', params: {
        'p_workspace': empresa,
        'p_multiplicador': multiplicador,
        'p_nota': nota,
      });

  Future<void> conciliar(String operacion, num coste, String moneda) =>
      _bd.rpc('ia_conciliar_a_mano', params: {
        'p_id': operacion,
        'p_coste': coste,
        'p_moneda': moneda,
      });

  /// Redacta la respuesta de una consulta ya registrada. Repetirlo devuelve la misma sin volver a gastar.
  Future<Fila> responder(String consulta, String funcion,
          {Uint8List? imagen, String? tipoImagen}) =>
      llamar('responder', {
        'consulta': consulta,
        'funcion': funcion,
        if (imagen != null)
          'imagen': {'tipo': tipoImagen, 'datos': base64Encode(imagen)},
      });
}

/// Tipo de una imagen por su contenido; nulo si no es de las admitidas.
String? tipoDeImagen(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0xFF && b[1] == 0xD8) return 'image/jpeg';
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E) return 'image/png';
  return String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(b.sublist(8, 12)) == 'WEBP'
      ? 'image/webp'
      : null;
}
