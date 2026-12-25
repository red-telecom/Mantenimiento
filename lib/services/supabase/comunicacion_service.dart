import 'dart:typed_data';

import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'incidencia_service.dart' show nombreDeAdjunto;
import 'zona_service.dart';

const nombresCanal = {
  'whatsapp': 'WhatsApp',
  'telegram': 'Telegram',
  'correo': 'Correo',
};

const vistasBandeja = {
  'todas': 'Todas',
  'sin_leer': 'Sin leer',
  'pendientes': 'Pendientes',
  'mias': 'Asignadas a mí',
  'sin_asignar': 'Sin asignar',
  'resueltas': 'Resueltas',
};

/// Quién lleva la conversación en este momento.
const atenciones = {
  'agente': 'La atiende el agente',
  'revision': 'Pendiente de revisión',
  'asignada': 'Asignada',
  'persona': 'Solo persona',
  'resuelta': 'Resuelta',
};

const estadosEnvio = {
  'pendiente': 'En cola',
  'enviando': 'Enviando',
  'enviado': 'Enviado',
  'entregado': 'Entregado',
  'leido': 'Leído',
  'desconocido': 'Sin confirmar',
  'fallido': 'No enviado',
  'cancelado': 'Cancelado',
};

const estadosCanal = {
  'sin_configurar': 'Sin conectar',
  'parado': 'Parado',
  'arrancando': 'Arrancando',
  'esperando_qr': 'Falta escanear el código',
  'conectado': 'Conectado',
  'error': 'Con errores',
};

/// Lo que el agente puede hacer en un canal, con el nombre de la función de IA que gasta.
const funcionesCanal = {
  'consulta': 'Consultas técnicas',
  'diagnostico': 'Diagnóstico',
  'vision': 'Fotografías',
  'transcripcion': 'Notas de voz',
};

const sucesosConversacion = {
  'asumir': 'Asume la conversación',
  'asignar': 'Asigna la conversación',
  'devolver': 'La devuelve al agente',
  'solo_persona': 'Aparta al agente',
  'resolver': 'La da por resuelta',
  'reabrir': 'La reabre',
  'contacto': 'Cambia los datos del contacto',
  'vincular': 'Vincula',
  'desvincular': 'Quita el vínculo',
  'revocar': 'Retira la vinculación de un canal',
  'verificar': 'Vincula su cuenta',
};

const maximoAdjuntoChat = 20 * 1024 * 1024; // el mismo límite que el almacén

/// Solo lo que un navegador enseña sin ejecutar nada; el resto se descarga.
bool seVeEnNavegador(String mime) =>
    const {'image/jpeg', 'image/png', 'image/webp', 'image/gif'}
        .contains(mime) ||
    mime.startsWith('audio/');

/// Resumen del último mensaje para la lista.
String vistaPrevia(Fila? ultimo) {
  if (ultimo == null) return 'Sin mensajes';
  final texto = (ultimo['texto'] as String).replaceAll(RegExp(r'\s+'), ' ').trim();
  final mime = ultimo['adjunto'] as String?;
  final cuerpo = texto.isNotEmpty
      ? texto
      : mime == null
          ? 'Mensaje sin texto'
          : mime.startsWith('image/')
              ? 'Fotografía'
              : mime.startsWith('audio/')
                  ? 'Nota de voz'
                  : 'Documento';
  return ultimo['direccion'] == 'entrante'
      ? cuerpo
      : '${ultimo['autor'] == 'agente' ? 'Agente' : 'Respuesta'}: $cuerpo';
}

/// Enlace que abre el chat con el código de vinculación ya escrito.
Uri enlaceVinculacion(String canal, String cuenta, String codigo) =>
    canal == 'telegram'
        ? Uri.https('t.me', '/${cuenta.replaceFirst('@', '')}', {'start': codigo})
        : Uri.https('wa.me', '/${cuenta.replaceAll(RegExp(r'\D'), '')}',
            {'text': 'VINCULAR $codigo'});

/// Filtros que se envían: solo los elegidos.
Fila filtroBandeja(Map<String, String?> f) => {
      for (final e in f.entries)
        if (e.value != null && e.value!.trim().isNotEmpty) e.key: e.value!.trim(),
    };

/// Junta lo que ya se veía con lo recién leído, sin repetir y por orden de llegada.
List<Fila> juntarMensajes(List<Fila> antes, List<Fila> nuevos) {
  final todos = {
    for (final m in antes) m['id']: m,
    for (final m in nuevos) m['id']: m,
  }.values.toList();
  return todos
    ..sort((a, b) => DateTime.parse(a['creado_en'] as String)
        .compareTo(DateTime.parse(b['creado_en'] as String)));
}

/// Conversaciones de WhatsApp y Telegram (MR-063). Las reglas y los permisos los aplica la base de datos.
class ComunicacionService {
  ComunicacionService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  Future<Fila> bandeja(Fila filtro, int limite) async =>
      (await _bd.rpc('com_bandeja', params: {
        'p_workspace': empresa,
        'p_filtro': filtro,
        'p_limite': limite,
      }) as Map)
          .cast();

  Future<int> pendientes() async => await _bd
      .rpc('com_pendientes', params: {'p_workspace': empresa}) as int;

  Future<Fila> conversacion(String id) async => (await _bd
          .rpc('com_conversacion', params: {'p_conversacion': id}) as Map)
      .cast();

  /// Los sesenta últimos, o los sesenta anteriores a [antes].
  Future<List<Fila>> hilo(String id, {String? antes}) => _filas('com_hilo',
      {'p_conversacion': id, if (antes != null) 'p_antes': antes});

  Future<void> leer(String id, {bool leida = true}) => _bd.rpc('com_leer',
      params: {'p_conversacion': id, 'p_leida': leida});

  Future<void> atender(String id, String accion, {String? persona}) =>
      _bd.rpc('com_atender', params: {
        'p_conversacion': id,
        'p_accion': accion,
        'p_persona': persona,
      });

  /// Sin [canal] es una nota interna. Repetir con el mismo [mensaje] no lo duplica.
  Future<void> escribir(String id, String mensaje, String texto,
      {String? canal, Fila? adjunto}) async {
    await _bd.rpc('com_escribir', params: {
      'p_conversacion': id,
      'p_id': mensaje,
      'p_texto': texto,
      'p_canal': canal,
      'p_adjunto': adjunto,
    });
    if (canal != null) enviarCola();
  }

  Future<void> reenviar(String mensaje) async {
    await _bd.rpc('com_reenviar', params: {'p_mensaje': mensaje});
    enviarCola();
  }

  /// Adelanta el envío. Si falla no se pierde nada: el servidor vacía la cola cada pocos segundos.
  void enviarCola() => _bd.functions
      .invoke('comunicaciones', body: {'accion': 'enviar'})
      .then((_) {}, onError: (_) {});

  /// Sube un fichero y devuelve cómo nombrarlo en el mensaje.
  Future<Fila> subir(String id, String nombre, Uint8List datos) async {
    final ruta = '$empresa/$id/${nombreDeAdjunto(nombre, DateTime.now())}';
    await _bd.storage.from('comunicaciones').uploadBinary(ruta, datos,
        fileOptions: FileOptions(
            contentType: lookupMimeType(nombre) ?? 'application/octet-stream'));
    return {'ruta': ruta, 'nombre': nombre};
  }

  /// Enlace temporal. Con [descarga] nunca se abre dentro de la web.
  Future<String> enlace(Fila adjunto, {bool descarga = false}) async {
    final e = Uri.parse(await _bd.storage
        .from('comunicaciones')
        .createSignedUrl(adjunto['ruta'] as String, 3600));
    return descarga
        ? e.replace(queryParameters: {
            ...e.queryParameters,
            'download': adjunto['nombre'] as String,
          }).toString()
        : e.toString();
  }

  /// Vuelve a pedir al canal un fichero que no se pudo descargar.
  Future<void> reintentarAdjunto(String adjunto) async {
    await _bd.rpc('com_reintentar_adjunto', params: {'p_adjunto': adjunto});
    enviarCola();
  }

  Future<void> vincular(String id, String tipo, String entidad,
          {bool quitar = false}) =>
      _bd.rpc('com_vincular', params: {
        'p_conversacion': id,
        'p_tipo': tipo,
        'p_entidad': entidad,
        'p_quitar': quitar,
      });

  Future<void> guardarContacto(String id, String? nombre, String? contrata) =>
      _bd.rpc('com_guardar_contacto', params: {
        'p_conversacion': id,
        'p_nombre': nombre,
        'p_contrata': contrata,
      });

  Future<void> revocar(String identidad) =>
      _bd.rpc('com_revocar', params: {'p_identidad': identidad});

  Future<List<Fila>> historial(String tipo, String entidad) => _filas(
      'com_historial',
      {'p_workspace': empresa, 'p_tipo': tipo, 'p_entidad': entidad});

  Future<List<Fila>> plantillas() =>
      _filas('com_plantillas', {'p_workspace': empresa});

  /// Sin [texto] se borra.
  Future<void> guardarPlantilla(String? id, String nombre, String? texto) =>
      _bd.rpc('com_guardar_plantilla', params: {
        'p_workspace': empresa,
        'p_id': id,
        'p_nombre': nombre,
        'p_texto': texto,
      });

  /// Tickets, incidencias y órdenes abiertas a los que se puede vincular una conversación.
  Future<List<Fila>> vinculables() async {
    final (tickets, incidencias, ordenes) = await (
      _bd
          .from('tickets')
          .select('id, id_externo, asunto')
          .eq('workspace_id', empresa)
          .neq('estado', 'descartado')
          .order('created_at', ascending: false)
          .limit(500),
      _bd
          .from('incidencias')
          .select('id, numero, titulo')
          .eq('workspace_id', empresa)
          .not('estado', 'in', '(cerrada,anulada)')
          .order('numero', ascending: false)
          .limit(500),
      _bd
          .from('work_orders')
          .select('id, number, title')
          .eq('workspace_id', empresa)
          .not('status', 'in', '(completed,cancelled)')
          .order('created_at', ascending: false)
          .limit(500),
    ).wait;
    return [
      for (final t in tickets)
        {
          'tipo': 'ticket',
          'id': t['id'],
          'texto': 'Ticket ${t['id_externo'] ?? 'sin identificador'} · ${t['asunto']}',
        },
      for (final i in incidencias)
        {
          'tipo': 'incidencia',
          'id': i['id'],
          'texto': 'INC-${i['numero']} · ${i['titulo']}',
        },
      for (final o in ordenes)
        {
          'tipo': 'orden',
          'id': o['id'],
          'texto': '${o['number']} · ${o['title']}',
        },
    ];
  }

  Future<Fila> canales() async => (await _bd
          .rpc('com_canales_panel', params: {'p_workspace': empresa}) as Map)
      .cast();

  Future<void> guardarCanal(String tipo, Fila cambios) =>
      _bd.rpc('com_guardar_canal',
          params: {'p_workspace': empresa, 'p_tipo': tipo, 'p': cambios});

  /// Conectar, comprobar, reiniciar o desconectar. La credencial solo viaja al servidor, que la guarda cifrada.
  Future<Fila> operarCanal(String tipo, String operacion, {String? clave}) async {
    try {
      final r = await _bd.functions.invoke('comunicaciones', body: {
        'accion': 'canal',
        'empresa': empresa,
        'canal': tipo,
        'operacion': operacion,
        if (clave != null) 'clave': clave,
      });
      return (r.data as Map).cast();
    } on FunctionException catch (e) {
      final d = e.details;
      throw PostgrestException(
          message: d is Map && d['error'] is String
              ? d['error'] as String
              : 'El servicio de comunicaciones no responde',
          code: '23514');
    }
  }

  Future<List<Fila>> misCanales() =>
      _filas('com_mis_canales', {'p_workspace': empresa});

  /// De un solo uso; caduca a los diez minutos.
  Future<String> codigo(String canal) async => await _bd.rpc('com_codigo',
      params: {'p_workspace': empresa, 'p_canal': canal}) as String;

  Future<void> desvincularMio(String canal) =>
      _bd.rpc('com_desvincular_mio', params: {'p_canal': canal});

  Future<List<Fila>> _filas(String funcion, Fila datos) async =>
      ((await _bd.rpc(funcion, params: datos)) as List).cast<Fila>();
}
