import 'dart:typed_data';

import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'zona_service.dart';

const estadosIncidencia = {
  'abierta': 'Abierta',
  'en_curso': 'En curso',
  'en_pausa': 'En pausa',
  'restablecida': 'Servicio restablecido',
  'cerrada': 'Cerrada',
  'anulada': 'Anulada',
};

/// Cambios que admite cada estado, con el texto del botón. La base de datos aplica las mismas reglas.
const cambiosIncidencia = {
  'abierta': {
    'en_curso': 'Empezar',
    'restablecida': 'Servicio restablecido',
    'en_pausa': 'Pausar',
    'anulada': 'Anular',
  },
  'en_curso': {
    'restablecida': 'Servicio restablecido',
    'en_pausa': 'Pausar',
    'anulada': 'Anular',
  },
  'en_pausa': {
    'en_curso': 'Reanudar',
    'restablecida': 'Servicio restablecido',
    'anulada': 'Anular',
  },
  'restablecida': {'cerrada': 'Cerrar', 'en_curso': 'Reabrir'},
  'cerrada': {'en_curso': 'Reabrir'},
};

bool pideMotivo(String desde, String hasta) =>
    hasta == 'en_pausa' ||
    hasta == 'anulada' ||
    (hasta == 'en_curso' && (desde == 'restablecida' || desde == 'cerrada'));

const clasesActivo = {
  'nodo': 'Nodo',
  'tramo': 'Tramo',
  'elemento': 'Elemento',
};

const estadosActivo = {
  'previsto': 'Previsto',
  'en_servicio': 'En servicio',
  'fuera_de_servicio': 'Fuera de servicio',
  'retirado': 'Retirado',
};

const estadosTicket = {
  'por_revisar': 'Por revisar',
  'revisado': 'Revisado',
  'descartado': 'Descartado',
};

DateTime? fechaDe(Object? valor) =>
    valor == null ? null : DateTime.parse(valor as String).toLocal();

List<Fila> hijas(Fila fila, String clave) =>
    ((fila[clave] ?? const []) as List).cast<Fila>();

/// Plazo sin cumplir que vence antes, o nulo si no hay ninguno corriendo.
Fila? proximoPlazo(Iterable<Fila> plazos) {
  Fila? primero;
  for (final p in plazos) {
    if (p['cumplido_en'] != null || p['vence_en'] == null) continue;
    if (primero == null ||
        fechaDe(p['vence_en'])!.isBefore(fechaDe(primero['vence_en'])!)) {
      primero = p;
    }
  }
  return primero;
}

/// «Vence en 1 h 20 min» o «Vencido hace 2 d 3 h».
String textoVencimiento(DateTime vence, DateTime ahora) {
  final falta = vence.difference(ahora);
  final m = falta.inMinutes.abs();
  final d = m ~/ 1440, h = m % 1440 ~/ 60, min = m % 60;
  final cuanto = m == 0
      ? 'menos de un minuto'
      : [
          if (d > 0) '$d d',
          if (h > 0) '$h h',
          if (d == 0 && min > 0) '$min min',
        ].join(' ');
  return falta.isNegative ? 'Vencido hace $cuanto' : 'Vence en $cuanto';
}

String _simple(Object? texto) => '${texto ?? ''}'
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll(RegExp('[úü]'), 'u');

/// Si todas las palabras de [busqueda] aparecen en [valores], sin distinguir mayúsculas ni tildes.
bool coincide(String busqueda, Iterable<Object?> valores) {
  final texto = valores.map(_simple).join(' ');
  return _simple(busqueda).trim().split(RegExp(r'\s+')).every(texto.contains);
}

/// Alta con identificador propio. Si ya existe es que el intento anterior llegó y se perdió la respuesta:
/// se deja como está ahora el formulario.
Future<void> altaSinDuplicar(
    Future<void> Function() alta, Future<void> Function() repetida) async {
  try {
    await alta();
  } on PostgrestException catch (e) {
    // Solo el identificador propio: otra restricción única (un ticket ya convertido) es un rechazo de verdad.
    if (e.code != '23505' || !e.message.contains('_pkey')) rethrow;
    await repetida();
  }
}

/// El almacén solo admite nombres sencillos. La marca de tiempo evita que dos ficheros iguales choquen.
String nombreDeAdjunto(String nombre, DateTime momento) {
  final limpio = nombre
      .split(RegExp(r'[/\\]'))
      .last
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  return '${momento.millisecondsSinceEpoch}-${limpio.length > 100 ? limpio.substring(limpio.length - 100) : limpio}';
}

/// Si el plazo ya guardado se calculó con datos que no son los de ahora.
bool plazoDeOtrosDatos(Fila guardada, Fila datos) =>
    guardada['sla_estado'] == 'ok' &&
    (['zona_id', 'tipo_id', 'prioridad']
            .any((c) => guardada[c] != datos[c]) ||
        !DateTime.parse(guardada['inicio_en'] as String)
            .isAtSameMomentAs(DateTime.parse(datos['inicio_en'] as String)));

typedef Catalogos = ({
  List<Fila> zonas,
  List<Fila> tipos,
  List<Fila> activos,
  Map<String?, String> proyectos,
  Map<String?, String> personas,
  Map<String?, String> contratas,
  List<Fila> cuadrillas,
  Map<String?, String> habilidades,
});

/// Identificadores que una fila tiene en una tabla de relación, por ejemplo las personas de una cuadrilla.
Set<String> relacion(Fila fila, String tabla, String campo) =>
    {for (final m in hijas(fila, tabla)) m[campo] as String};

Set<String> miembrosDe(Fila cuadrilla) =>
    relacion(cuadrilla, 'cuadrilla_miembros', 'user_id');

/// A quién se asigna una orden (o se asignó, en el histórico): cuadrilla, persona y contrata.
String textoAsignacion(Fila f, Catalogos c) {
  final cuadrilla = f['cuadrilla_id'] == null
      ? null
      : c.cuadrillas
              .where((x) => x['id'] == f['cuadrilla_id'])
              .firstOrNull?['nombre'] as String? ??
          'cuadrilla no disponible';
  final partes = [
    if (cuadrilla != null) cuadrilla,
    if (f['assigned_to'] != null)
      c.personas[f['assigned_to']] ?? 'persona no disponible',
    if (f['vendor_id'] != null)
      c.contratas[f['vendor_id']] ?? 'contrata no disponible',
  ];
  return partes.isEmpty ? 'Sin asignar' : partes.join(' · ');
}

/// Incidencias, tickets del operador e infraestructura de red (MR-018, MR-023, MR-025).
/// Las reglas y los permisos los aplica la base de datos.
class IncidenciaService {
  IncidenciaService(this.empresa);

  final String empresa;
  final _bd = Supabase.instance.client;

  Future<bool> gestiona() async =>
      await _bd.rpc('gestiona_incidencias', params: {'p_workspace': empresa})
          as bool? ??
      false;

  /// shortcut: muestra las 200 últimas de las terminadas; paginar cuando se queden cortas.
  Future<List<Fila>> incidencias({required bool terminadas}) => _bd
      .from('incidencias')
      .select('*, incidencia_plazos(*)')
      .eq('workspace_id', empresa)
      .inFilter(
          'estado',
          terminadas
              ? const ['cerrada', 'anulada']
              : const ['abierta', 'en_curso', 'en_pausa', 'restablecida'])
      .order('numero', ascending: false)
      .limit(terminadas ? 200 : 1000);

  Future<Fila?> incidencia(String id) => _bd
      .from('incidencias')
      .select('*, incidencia_plazos(*), incidencia_pausas(*), '
          'incidencia_eventos(*), incidencia_activos(activo_id), '
          'tickets(id, origen, id_externo), '
          'work_orders(id, number, title, status, assigned_to)')
      .eq('id', id)
      .maybeSingle();

  /// [clave] es el identificador que tendrá: repetir el alta con la misma no la duplica.
  /// Devuelve un aviso si el alta ya había llegado y su plazo se calculó con otros datos.
  Future<String?> crear(Fila datos, {required String clave}) async {
    String? aviso;
    await altaSinDuplicar(
        () => _bd
            .from('incidencias')
            .insert({...datos, 'id': clave, 'workspace_id': empresa}),
        () async {
      final antes = await _bd
          .from('incidencias')
          .select('zona_id, tipo_id, prioridad, inicio_en, sla_estado')
          .eq('id', clave)
          .single();
      final cambios = {...datos}..remove('ticket_id');
      if (plazoDeOtrosDatos(antes, datos)) {
        cambios.remove('inicio_en');
        aviso = 'La incidencia ya se había creado en el primer intento y su plazo se calculó con aquellos datos. Si no es correcto, anúlala y créala de nuevo.';
      }
      await modificar(clave, cambios);
      // Sin plazo aplicado todavía: se resuelve con lo que dice ahora.
      if (antes['sla_estado'] != 'ok') await aplicarSla(clave);
    });
    return aviso;
  }

  Future<void> modificar(String id, Fila datos) =>
      _bd.from('incidencias').update(datos).eq('id', id);

  Future<void> cambiarEstado(String id, String estado, String? motivo) =>
      _bd.rpc('incidencia_cambiar_estado', params: {
        'p_incidencia': id,
        'p_estado': estado,
        'p_motivo': motivo,
      });

  Future<void> cumplir(String id, String objetivo, DateTime momento) =>
      _bd.rpc('incidencia_cumplir', params: {
        'p_incidencia': id,
        'p_objetivo': objetivo,
        'p_momento': momento.toUtc().toIso8601String(),
      });

  Future<void> aplicarSla(String id) =>
      _bd.rpc('incidencia_aplicar_sla', params: {'p_incidencia': id});

  Future<void> vincularActivo(String id, String activo, bool incluir) => incluir
      ? _bd.from('incidencia_activos').insert({
          'workspace_id': empresa,
          'incidencia_id': id,
          'activo_id': activo,
        })
      : _bd
          .from('incidencia_activos')
          .delete()
          .eq('incidencia_id', id)
          .eq('activo_id', activo);

  Future<List<Fila>> tickets() => _bd
      .from('tickets')
      .select('*, ticket_versiones(*), incidencias(id, numero, estado)')
      .eq('workspace_id', empresa)
      .order('updated_at', ascending: false)
      .limit(200);

  /// Adjuntos del ticket. No se pueden cambiar ni borrar: son parte del original.
  Future<List<FileObject>> adjuntos(String ticket) =>
      _bd.storage.from('tickets').list(path: '$empresa/$ticket');

  Future<void> adjuntar(String ticket, String nombre, Uint8List datos) =>
      _bd.storage.from('tickets').uploadBinary(
          '$empresa/$ticket/${nombreDeAdjunto(nombre, DateTime.now())}', datos,
          fileOptions: FileOptions(
              contentType:
                  lookupMimeType(nombre) ?? 'application/octet-stream'));

  /// Enlace de un minuto que descarga el fichero; nunca lo abre dentro de la web.
  Future<String> enlaceAdjunto(String ticket, String nombre) async {
    final enlace = Uri.parse(await _bd.storage
        .from('tickets')
        .createSignedUrl('$empresa/$ticket/$nombre', 60));
    return enlace.replace(queryParameters: {
      ...enlace.queryParameters,
      'download': nombre.replaceFirst(RegExp(r'^\d+-'), ''),
    }).toString();
  }

  /// Todos: el servidor entrega como mucho mil filas por consulta.
  Future<List<Fila>> activos() async {
    final todos = <Fila>[];
    while (true) {
      final parte = await _bd
          .from('activos_red')
          .select()
          .eq('workspace_id', empresa)
          .order('codigo')
          .range(todos.length, todos.length + 999);
      todos.addAll(parte);
      if (parte.length < 1000) return todos;
    }
  }

  Future<Map<String?, String>> _nombres(String tabla, String campo) async => {
        for (final f in await _bd
            .from(tabla)
            .select('id, $campo')
            .eq('workspace_id', empresa)
            .order(campo))
          f['id'] as String: f[campo] as String? ?? 'Sin nombre',
      };

  Future<Catalogos> catalogos() async {
    final zonas = ZonaService(empresa);
    final (z, t, a, p, m, c, q, h, g) = await (
      zonas.zonas(),
      zonas.tipos(),
      activos(),
      _nombres('projects', 'name'),
      zonas.personas(),
      _nombres('vendors', 'company_name'),
      _bd
          .from('cuadrillas')
          .select('*, cuadrilla_miembros(user_id), cuadrilla_zonas(zona_id), '
              'cuadrilla_habilidades(skill_id)')
          .eq('workspace_id', empresa)
          .order('nombre'),
      _nombres('skills', 'name'),
      zonas.agrupaciones(),
    ).wait;
    return (
      zonas: [
        for (final f in z)
          {
            ...f,
            // Zonas que reúne, si es operativa.
            'agrupa': [
              for (final x in g)
                if (x['operativa_id'] == f['id']) x['zona_id']
            ],
          }
      ],
      tipos: t,
      activos: a,
      proyectos: p,
      personas: m,
      contratas: c,
      cuadrillas: q,
      habilidades: h,
    );
  }

  /// Deja en [tabla] exactamente las filas de [despues] para ese [id].
  Future<void> relacionar(String tabla, String de, String id, String campo,
      Set<String> antes, Set<String> despues) async {
    final quitar = antes.difference(despues), poner = despues.difference(antes);
    if (quitar.isNotEmpty) {
      await _bd
          .from(tabla)
          .delete()
          .eq(de, id)
          .inFilter(campo, quitar.toList());
    }
    if (poner.isNotEmpty) {
      await _bd.from(tabla).insert([
        for (final p in poner) {'workspace_id': empresa, de: id, campo: p}
      ]);
    }
  }

  /// Guarda la cuadrilla y devuelve su identificador.
  Future<String> guardarCuadrilla(String? id, Fila datos) async => (await (id ==
              null
          ? _bd.from('cuadrillas').insert({...datos, 'workspace_id': empresa})
          : _bd.from('cuadrillas').update(datos).eq('id', id))
      .select('id')
      .single())['id'] as String;

  Future<Set<String>> habilidadesDeOrden(String orden) async => {
        for (final f in await _bd
            .from('orden_habilidades')
            .select('skill_id')
            .eq('work_order_id', orden))
          f['skill_id'] as String
      };

  Future<void> responderOrden(String orden, bool acepta, [String? motivo]) =>
      _bd.rpc('orden_responder', params: {
        'p_orden': orden,
        'p_acepta': acepta,
        'p_motivo': motivo,
      });
}
