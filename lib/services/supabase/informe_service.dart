import 'package:supabase_flutter/supabase_flutter.dart';

import '../../utils/etiquetas.dart';
import 'incidencia_service.dart';
import 'material_service.dart';
import 'partida_service.dart' show motivosExcepcion;
import 'red_service.dart' show sinFormula;
import 'revision_service.dart' show estadosRevision;
import 'zona_service.dart';

/// Informes de MR-045. La base de datos entrega las filas que cada persona puede ver; aquí solo se les da nombre.
const informes = {
  'trabajos': 'Trabajos',
  'materiales': 'Material por orden',
  'saldos': 'Material en poder de contratas y cuadrillas',
  'calidad': 'Calidad: lo que falta o no cuadra',
  'partidas': 'Partidas: propuesta, diferencias y rectificaciones',
  'auditoria': 'Auditoría de cambios',
};

/// Módulo que hace falta leer, además de Informes.
const moduloDeInforme = {
  'trabajos': 'work_orders',
  'materiales': 'inventory',
  'saldos': 'inventory',
  'calidad': 'work_orders',
  'partidas': 'budget',
  'auditoria': 'settings',
};

class InformeService {
  InformeService(this.empresa);

  final String empresa;

  Future<List<Fila>> informe(String cual,
          {required DateTime desde,
          required DateTime hasta,
          String? contrata,
          String? zona}) async =>
      ((await Supabase.instance.client.rpc(
              cual == 'partidas' ? 'informe_partidas' : 'informe',
              params: {
        'p_workspace': empresa,
        if (cual != 'partidas') 'p_informe': cual,
        'p_desde': desde.toIso8601String().substring(0, 10),
        'p_hasta': hasta.toIso8601String().substring(0, 10),
        'p_contrata': contrata,
        'p_zona': zona,
      })) as List)
          .cast<Fila>();
}

String _fecha(Object? v) {
  final f = fechaDe(v);
  if (f == null) return '';
  String dos(int n) => '$n'.padLeft(2, '0');
  return '${dos(f.day)}/${dos(f.month)}/${f.year} ${dos(f.hour)}:${dos(f.minute)}';
}

String _cantidad(Object? v) => v == null ? '' : cantidadTexto(v as num);

/// Texto seguro para una celda: sin saltos de línea (el CSV no los entrecomilla todos) y sin fórmulas. Los números,
/// también los negativos, se quedan como están.
String _celda(String v) {
  final t = v.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  return RegExp(r'^-?\d+(,\d+)?$').hasMatch(t) ? t : sinFormula(t);
}

/// Cabecera y filas de un informe, ya en texto. La primera columna identifica la fila.
/// [nombre] traduce los identificadores de contrata, cuadrilla, zona, tipo y persona.
List<List<String>> tablaInforme(
    String cual, List<Fila> filas, String Function(Object? id) nombre) {
  String estado(Object? v) => v == null ? '' : etiqueta(v as String);
  String unidad(Fila f) => etiqueta(f['unidad'] as String? ?? '');
  final columnas = <String, String Function(Fila)>{
    if (cual == 'trabajos' || cual == 'calidad' || cual == 'materiales')
      'Orden': (f) => f['orden'] as String? ?? 'Sin orden',
    if (cual == 'calidad') 'Problema': (f) => f['problema'] as String,
    if (cual == 'trabajos' || cual == 'calidad')
      'Título': (f) => f['titulo'] as String? ?? '',
    if (cual == 'materiales' || cual == 'saldos') ...{
      'Material': (f) => f['articulo'] as String,
      'Unidad': unidad,
    },
    if (cual == 'saldos') ...{
      'Contrata': (f) => nombre(f['vendor_id']),
      'Cuadrilla': (f) => nombre(f['cuadrilla_id']),
      'Entregado': (f) => _cantidad(f['entregado']),
      'Devuelto': (f) => _cantidad(f['devuelto']),
      'Consumido': (f) => _cantidad(f['consumido']),
      'En su poder': (f) => _cantidad(f['saldo']),
    },
    if (cual == 'materiales') ...{
      'Contrata': (f) => nombre(f['vendor_id']),
      'Entregado': (f) => _cantidad(f['entregado']),
      'Devuelto': (f) => _cantidad(f['devuelto']),
      'Consumido Fibraport': (f) => _cantidad(f['consumido']),
      'Consumido de la contrata': (f) => _cantidad(f['consumido_contrata']),
      'Diferencia': (f) => _cantidad(f['diferencia']),
      'Aviso': (f) => f['aviso'] as String? ?? '',
    },
    if (cual == 'partidas') ...{
      'Orden': (f) => f['orden'] as String? ?? '',
      'Apartado': (f) => const {
            'declarada': 'Declarado',
            'propuesta': 'Propuesta',
            'sin_correspondencia': 'Sin correspondencia',
            'sin_anotar': 'Sin partidas anotadas',
          }[f['seccion']]!,
      'Código': (f) => f['codigo'] as String? ?? '',
      'Descripción': (f) => f['descripcion'] as String? ?? '',
      'Unidad': (f) => f['unidad'] as String? ?? '',
      'Cantidad': (f) => _cantidad(f['cantidad']),
      'Versión anterior': (f) => _cantidad(f['anterior']),
      'Diferencia': (f) => _cantidad(f['diferencia']),
      'Por qué': (f) =>
          motivosExcepcion[f['causa']] ?? f['causa'] as String? ?? '',
      'Versión': (f) => '${f['version'] ?? ''}',
      'Rectificación': (f) => f['rectificacion'] as String? ?? '',
      'Revisión': (f) => estadosRevision[f['revision']] ?? '',
      'Incidencia': (f) => '${f['incidencia'] ?? ''}',
      'Ticket externo': (f) => f['ticket'] as String? ?? '',
      'Contrata': (f) => nombre(f['vendor_id']),
      'Zona': (f) => nombre(f['zona_id']),
    },
    if (const {'trabajos', 'calidad', 'materiales'}.contains(cual)) ...{
      'Estado': (f) => estado(f['estado']),
      'Incidencia': (f) => '${f['incidencia'] ?? ''}',
      'Ticket externo': (f) => f['ticket'] as String? ?? '',
      'Zona': (f) => nombre(f['zona_id']),
      'Tipo': (f) => nombre(f['tipo_id']),
    },
    if (cual == 'trabajos') ...{
      'Contrata': (f) => nombre(f['vendor_id']),
      'Cuadrilla': (f) => nombre(f['cuadrilla_id']),
      'Creada': (f) => _fecha(f['creada']),
      'Terminada': (f) => _fecha(f['terminada']),
    },
    if (cual == 'auditoria') ...{
      'Momento': (f) => _fecha(f['momento']),
      'Quién': (f) => nombre(f['autor_id']),
      'Qué': (f) => f['objeto'] as String,
      'Cambio': (f) => const {
            'insert': 'Alta',
            'update': 'Cambio',
            'delete': 'Baja',
            'anulacion': 'Anulación',
          }[f['accion']] ??
          f['accion'] as String,
      'Antes': (f) => f['antes'] == null ? '' : '${f['antes']}',
      'Después': (f) => f['despues'] == null ? '' : '${f['despues']}',
      'Identificador': (f) => f['target_id'] as String,
    },
  };
  return [
    [...columnas.keys],
    for (final f in filas)
      [for (final c in columnas.values) _celda(c(f))],
  ];
}
