import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/sla_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/common/form_popup_footer.dart';
import '../../widgets/common/form_popup_scaffold.dart';
import '../../widgets/forms/stacked_field.dart';
import 'configuracion_comun.dart';

const _dias = [
  'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo', //
];

List<Fila> _hijas(Fila fila, String clave) =>
    (fila[clave] as List).cast<Fila>();

/// Configuración de plazos de servicio: políticas, reglas de asignación y calendarios.
class SlaScreen extends StatefulWidget {
  const SlaScreen({super.key});

  @override
  State<SlaScreen> createState() => _SlaScreenState();
}

class _SlaScreenState extends State<SlaScreen> {
  SlaService? _servicio;
  late ZonaService _zonaServicio;
  bool _puedeEditar = false;
  Object? _error;
  List<Fila>? _politicas;
  List<Fila> _calendarios = [], _reglas = [], _zonas = [], _tipos = [];

  @override
  void initState() {
    super.initState();
    final acceso = context.read<AuthProvider>();
    final empresa = acceso.appUser?.currentWorkspaceId;
    _puedeEditar =
        acceso.effectivePermissions.hasModuleAccess('settings', 'write');
    if (empresa != null) {
      _servicio = SlaService(empresa);
      _zonaServicio = ZonaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    try {
      final r = await Future.wait([
        s.politicas(),
        s.calendarios(),
        s.reglas(),
        _zonaServicio.zonas(),
        _zonaServicio.tipos(),
      ]);
      if (!mounted) return;
      setState(() {
        _error = null;
        _politicas = r[0];
        _calendarios = r[1];
        _reglas = r[2];
        _zonas = r[3];
        _tipos = r[4];
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<bool> _aplicar(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: _cargar);

  Future<void> _eliminar(String tabla, Fila fila, String nombre) async {
    if (await confirmarBorrado(context, nombre)) {
      await _aplicar(() => _zonaServicio.borrar(tabla, fila['id'] as String),
          'eliminar «$nombre»');
    }
  }

  String _nombre(List<Fila> filas, Object? id) {
    for (final f in filas) {
      if (f['id'] == id) return f['nombre'] as String;
    }
    return 'No disponible';
  }

  bool _enUso(Fila calendario) => _politicas!.any((p) =>
      _hijas(p, 'sla_versiones').any((v) =>
          v['publicada_en'] != null &&
          v['calendario_id'] == calendario['id']));

  /// Ventana de formulario. [enviar] devuelve un aviso si algo no es válido, o nulo si se ha guardado.
  Future<void> _formulario({
    required IconData icono,
    required String titulo,
    required String boton,
    required List<Widget> Function(BuildContext, StateSetter) campos,
    required Future<String?> Function() enviar,
  }) {
    String? aviso;
    var ocupado = false;
    return showFormPopup<void>(
      context,
      icon: icono,
      title: titulo,
      width: 520,
      builder: (contexto, desplazamiento) => StatefulBuilder(
        builder: (contexto, refrescar) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                controller: desplazamiento,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in campos(contexto, refrescar))
                      Padding(
                          padding: const EdgeInsets.only(bottom: 16), child: c),
                    if (aviso != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(aviso!,
                            style: TextStyle(
                                color: Theme.of(contexto).colorScheme.error)),
                      ),
                  ],
                ),
              ),
            ),
            FormPopupFooter(
              submitLabel: boton,
              busy: ocupado,
              onSubmit: () async {
                refrescar(() {
                  aviso = null;
                  ocupado = true;
                });
                String? resultado;
                try {
                  resultado = await enviar();
                } catch (e) {
                  resultado = mensajeDeRechazo(e, 'guardar los cambios');
                }
                if (!contexto.mounted) return;
                if (resultado == null) {
                  Navigator.pop(contexto);
                  await _cargar();
                } else {
                  refrescar(() {
                    aviso = resultado;
                    ocupado = false;
                  });
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _desplegable(String etiqueta, String? valor, Map<String?, String> opciones,
          ValueChanged<String?> alCambiar) =>
      StackedField(
        label: etiqueta,
        child: DropdownButtonFormField<String?>(
          initialValue: valor,
          isExpanded: true,
          items: [
            for (final o in opciones.entries)
              DropdownMenuItem(value: o.key, child: Text(o.value)),
          ],
          onChanged: alCambiar,
        ),
      );

  Widget _botonFecha(BuildContext contexto, String etiqueta, DateTime fecha,
          ValueChanged<DateTime> alCambiar) =>
      StackedField(
        label: etiqueta,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.event_outlined),
          label: Text(fechaCorta(fecha)),
          onPressed: () async {
            final f = await pedirFecha(contexto, fecha);
            if (f != null) alCambiar(f);
          },
        ),
      );

  Widget _interruptorActivo(bool valor, ValueChanged<bool> alCambiar) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('En uso'),
        subtitle: const Text(
            'Al desactivar, deja de ofrecerse y se conserva el histórico.'),
        value: valor,
        onChanged: alCambiar,
      );

  Map<String?, String> _opcionesArbol(List<Fila> filas, String vacio) => {
        null: vacio,
        for (final n in enArbol(filas))
          n.fila['id'] as String:
              '${'   ' * n.profundidad}${n.fila['nombre']}',
      };

  Map<String?, String> get _opcionesPrioridad => {
        null: 'Cualquier prioridad',
        for (final p in WorkOrderPriority.values) p.wireValue: p.label,
      };

  // Calendarios -------------------------------------------------------------

  Future<void> _editarCalendario([Fila? c]) async {
    final nombre = TextEditingController(text: c?['nombre'] as String?);
    final zona = TextEditingController(
        text: c?['zona_horaria'] as String? ?? 'Europe/Madrid');
    var continuo = c?['continuo'] as bool? ?? false;
    var activo = c?['activo'] as bool? ?? true;
    final fijo = c != null && _enUso(c);
    final horario = [
      for (var d = 1; d <= 7; d++)
        TextEditingController(text: c == null ? '' : _textoDia(c, d)),
    ];
    await _formulario(
      icono: Icons.calendar_month_outlined,
      titulo: c == null ? 'Nuevo calendario' : 'Editar calendario',
      boton: c == null ? 'Crear' : 'Guardar',
      campos: (_, refrescar) => [
        StackedField(
            label: 'Nombre',
            child: TextField(controller: nombre, autofocus: true)),
        if (fijo)
          const Text(
              'Una versión publicada usa este calendario, así que su horario ya no se cambia. Los festivos sí se pueden añadir.'),
        StackedField(
            label: 'Zona horaria',
            child: TextField(controller: zona, enabled: !fijo)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('24 horas, todos los días'),
          subtitle: const Text('Incluye los festivos.'),
          value: continuo,
          onChanged: fijo ? null : (v) => refrescar(() => continuo = v),
        ),
        if (!continuo) ...[
          const Text(
              'Escribe las horas de cada día, por ejemplo 08:00-14:00, 16:00-18:00. Deja vacío el día sin servicio.'),
          for (var d = 0; d < 7; d++)
            StackedField(
                label: _dias[d],
                child: TextField(controller: horario[d], enabled: !fijo)),
        ],
        if (c != null)
          _interruptorActivo(activo, (v) => refrescar(() => activo = v)),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe un nombre.';
        final tramos = <Fila>[];
        if (!continuo && !fijo) {
          for (var d = 0; d < 7; d++) {
            final leidos = leerTramos(horario[d].text);
            if (leidos == null) {
              return 'Revisa el horario del ${_dias[d].toLowerCase()}.';
            }
            for (final t in leidos) {
              tramos.add({
                'dia': d + 1,
                'desde': horaDeMinutos(t.desde),
                'hasta': horaDeMinutos(t.hasta),
              });
            }
          }
          if (tramos.isEmpty) return 'Indica el horario de algún día.';
        }
        await _servicio!.guardarCalendario({
          'nombre': nombre.text.trim(),
          'zona_horaria': zona.text.trim(),
          'continuo': continuo,
          'activo': activo,
        }, fijo ? null : tramos, id: c?['id'] as String?);
        return null;
      },
    );
  }

  String _textoDia(Fila calendario, int dia) {
    String hora(Object? h) => (h as String).substring(0, 5);
    final tramos = [
      for (final t in _hijas(calendario, 'calendario_tramos'))
        if (t['dia'] == dia) '${hora(t['desde'])}-${hora(t['hasta'])}'
    ]..sort();
    return tramos.join(', ');
  }

  Future<void> _anadirFestivo(Fila c) async {
    final nombre = TextEditingController();
    var fecha = DateTime.now();
    await _formulario(
      icono: Icons.event_busy_outlined,
      titulo: 'Festivo en ${c['nombre']}',
      boton: 'Añadir',
      campos: (contexto, refrescar) => [
        _botonFecha(
            contexto, 'Fecha', fecha, (f) => refrescar(() => fecha = f)),
        StackedField(
            label: 'Nombre (opcional)', child: TextField(controller: nombre)),
      ],
      enviar: () async {
        await _zonaServicio.guardar('calendario_festivos', {
          'calendario_id': c['id'],
          'fecha': fechaIso(fecha),
          'nombre': nombre.text.trim().isEmpty ? null : nombre.text.trim(),
        });
        return null;
      },
    );
  }

  Widget _filaCalendario(Fila c) {
    final festivos = _hijas(c, 'calendario_festivos')
      ..sort((a, b) => (a['fecha'] as String).compareTo(b['fecha'] as String));
    final fijo = _enUso(c);
    return ExpansionTile(
      key: PageStorageKey(c['id']),
      leading: const Icon(Icons.calendar_month_outlined),
      title: Text(c['nombre'] as String),
      subtitle: Text([
        c['continuo'] == true ? '24 horas, todos los días' : 'Con horario',
        c['zona_horaria'] as String,
        if (c['activo'] != true) 'Inactivo',
      ].join(' · ')),
      childrenPadding: const EdgeInsets.fromLTRB(40, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (c['continuo'] != true) ...[
          for (var d = 1; d <= 7; d++)
            Text(
                '${_dias[d - 1]}: ${_textoDia(c, d).isEmpty ? 'sin servicio' : _textoDia(c, d)}'),
          for (final f in festivos)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                  'Festivo ${fechaCorta(DateTime.parse(f['fecha'] as String))}'),
              subtitle:
                  f['nombre'] == null ? null : Text(f['nombre'] as String),
              trailing: _puedeEditar && !fijo
                  ? IconButton(
                      tooltip: 'Quitar festivo',
                      icon: const Icon(Icons.close),
                      onPressed: () => _aplicar(
                          () => _zonaServicio.borrar(
                              'calendario_festivos', f['id'] as String),
                          'quitar el festivo'),
                    )
                  : null,
            ),
        ],
        if (_puedeEditar)
          Wrap(spacing: 8, children: [
            if (c['continuo'] != true)
              TextButton(
                  onPressed: () => _anadirFestivo(c),
                  child: const Text('Añadir festivo')),
            TextButton(
                onPressed: () => _editarCalendario(c),
                child: const Text('Editar')),
            TextButton(
                onPressed: () =>
                    _eliminar('calendarios', c, c['nombre'] as String),
                child: const Text('Eliminar')),
          ]),
      ],
    );
  }

  // Políticas y versiones -----------------------------------------------------

  Future<void> _editarPolitica([Fila? p]) async {
    final nombre = TextEditingController(text: p?['nombre'] as String?);
    final descripcion =
        TextEditingController(text: p?['descripcion'] as String?);
    var activa = p?['activa'] as bool? ?? true;
    await _formulario(
      icono: Icons.timer_outlined,
      titulo: p == null ? 'Nueva política' : 'Editar política',
      boton: p == null ? 'Crear' : 'Guardar',
      campos: (_, refrescar) => [
        StackedField(
            label: 'Nombre',
            child: TextField(controller: nombre, autofocus: true)),
        StackedField(
            label: 'Descripción (opcional)',
            child: TextField(controller: descripcion, maxLines: 2)),
        if (p != null)
          _interruptorActivo(activa, (v) => refrescar(() => activa = v)),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe un nombre.';
        await _zonaServicio.guardar(
            'sla_politicas',
            {
              'nombre': nombre.text.trim(),
              'descripcion': descripcion.text.trim().isEmpty
                  ? null
                  : descripcion.text.trim(),
              'activa': activa,
            },
            id: p?['id'] as String?);
        return null;
      },
    );
  }

  /// Borrador nuevo, copiado de [origen] si se indica, o edición de un borrador.
  Future<void> _editarVersion(Fila politica, {Fila? borrador, Fila? origen}) async {
    final base = borrador ?? origen;
    final previos = {
      if (base != null)
        for (final o in _hijas(base, 'sla_objetivos'))
          o['objetivo']: o['minutos'] as int
    };
    final plazos = {
      for (final o in objetivosSla.keys)
        o: TextEditingController(
            text: previos[o] == null
                ? ''
                : '${previos[o]! ~/ 60}:${(previos[o]! % 60).toString().padLeft(2, '0')}')
    };
    var calendario = base?['calendario_id'] as String?;
    final fecha = borrador?['vigente_desde'] as String?;
    var desde = fecha == null
        ? DateUtils.dateOnly(DateTime.now())
        : DateTime.parse(fecha).toLocal();
    await _formulario(
      icono: Icons.timer_outlined,
      titulo: borrador == null
          ? 'Nueva versión de ${politica['nombre']}'
          : 'Borrador de ${politica['nombre']}',
      boton: 'Guardar borrador',
      campos: (contexto, refrescar) => [
        _desplegable(
            'Calendario',
            calendario,
            {
              for (final c in _calendarios)
                if (c['activo'] == true || c['id'] == calendario)
                  c['id'] as String: c['nombre'] as String
            },
            (v) => refrescar(() => calendario = v)),
        _botonFecha(contexto, 'Se aplica desde', desde,
            (f) => refrescar(() => desde = f)),
        const Text(
            'Plazos en horas, por ejemplo 4 o 0:30. Deja vacío lo que no se mida.'),
        for (final o in objetivosSla.entries)
          StackedField(
              label: o.value, child: TextField(controller: plazos[o.key])),
      ],
      enviar: () async {
        if (calendario == null) return 'Elige un calendario.';
        final objetivos = <String, int>{};
        for (final o in plazos.entries) {
          if (o.value.text.trim().isEmpty) continue;
          final minutos = leerPlazo(o.value.text);
          if (minutos == null) {
            return 'Revisa el plazo de «${objetivosSla[o.key]}».';
          }
          objetivos[o.key] = minutos;
        }
        if (objetivos.isEmpty) return 'Indica al menos un plazo.';
        await _servicio!.guardarBorrador(
          politica: politica['id'] as String,
          version: borrador?['id'] as String?,
          calendario: calendario!,
          desde: desde,
          objetivos: objetivos,
        );
        return null;
      },
    );
  }

  Future<void> _publicar(Fila politica, Fila version) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Publicar versión'),
        content: Text(
            'La versión ${version['numero']} de «${politica['nombre']}» se aplicará desde el ${_fechaVersion(version)}. Una vez publicada no se puede cambiar ni eliminar; para corregirla habrá que crear otra.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Publicar')),
        ],
      ),
    );
    if (si == true) {
      await _aplicar(() => _servicio!.publicar(version['id'] as String),
          'publicar la versión');
    }
  }

  String _fechaVersion(Fila v) =>
      fechaCorta(DateTime.parse(v['vigente_desde'] as String).toLocal());

  Widget _filaPolitica(Fila p) {
    final versiones = _hijas(p, 'sla_versiones')
      ..sort((a, b) => (b['numero'] as int).compareTo(a['numero'] as int));
    return ExpansionTile(
      key: PageStorageKey(p['id']),
      leading: const Icon(Icons.timer_outlined),
      title: Text(p['nombre'] as String),
      subtitle: Text([
        versiones.any((v) => v['publicada_en'] != null)
            ? 'Publicada'
            : 'Sin publicar: todavía no se aplica',
        if (p['activa'] != true) 'Inactiva',
      ].join(' · ')),
      childrenPadding: const EdgeInsets.fromLTRB(40, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p['descripcion'] != null) Text(p['descripcion'] as String),
        for (final v in versiones) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                'Versión ${v['numero']} · ${v['publicada_en'] == null ? 'Borrador' : 'Publicada'}'),
            subtitle: Text([
              'Desde el ${_fechaVersion(v)} · ${_nombre(_calendarios, v['calendario_id'])}',
              for (final o in objetivosSla.entries)
                for (final x in _hijas(v, 'sla_objetivos'))
                  if (x['objetivo'] == o.key)
                    '${o.value}: ${textoPlazo(x['minutos'] as int)}',
            ].join('\n')),
          ),
          if (_puedeEditar && v['publicada_en'] == null)
            Wrap(spacing: 8, children: [
              TextButton(
                  onPressed: () => _publicar(p, v),
                  child: const Text('Publicar')),
              TextButton(
                  onPressed: () => _editarVersion(p, borrador: v),
                  child: const Text('Editar borrador')),
            ]),
        ],
        if (_puedeEditar)
          Wrap(spacing: 8, children: [
            TextButton(
                onPressed: () => _editarVersion(p,
                    origen: versiones.isEmpty ? null : versiones.first),
                child: const Text('Nueva versión')),
            TextButton(
                onPressed: () => _editarPolitica(p),
                child: const Text('Editar')),
            TextButton(
                onPressed: () =>
                    _eliminar('sla_politicas', p, p['nombre'] as String),
                child: const Text('Eliminar')),
          ]),
      ],
    );
  }

  // Reglas ----------------------------------------------------------------------

  Future<void> _nuevaRegla() async {
    String? politica, zona, tipo, prioridad;
    var desde = DateTime.now();
    await _formulario(
      icono: Icons.rule_outlined,
      titulo: 'Nueva regla',
      boton: 'Crear',
      campos: (contexto, refrescar) => [
        _desplegable(
            'Política',
            politica,
            {
              for (final p in _politicas!)
                if (p['activa'] == true) p['id'] as String: p['nombre'] as String
            },
            (v) => politica = v),
        _desplegable('Zona', zona, _opcionesArbol(_zonas, 'Cualquier zona'),
            (v) => zona = v),
        _desplegable('Infraestructura', tipo,
            _opcionesArbol(_tipos, 'Cualquier infraestructura'), (v) => tipo = v),
        _desplegable('Prioridad', prioridad, _opcionesPrioridad,
            (v) => prioridad = v),
        _botonFecha(contexto, 'Vigente desde', desde,
            (f) => refrescar(() => desde = f)),
      ],
      enviar: () async {
        if (politica == null) return 'Elige una política.';
        await _zonaServicio.guardar('sla_asignaciones', {
          'politica_id': politica,
          'zona_id': zona,
          'tipo_id': tipo,
          'prioridad': prioridad,
          'vigente_desde': fechaIso(desde),
        });
        return null;
      },
    );
  }

  String _ambito(Fila r) => [
        r['zona_id'] == null ? 'Cualquier zona' : _nombre(_zonas, r['zona_id']),
        r['tipo_id'] == null
            ? 'cualquier infraestructura'
            : _nombre(_tipos, r['tipo_id']),
        r['prioridad'] == null
            ? 'cualquier prioridad'
            : 'prioridad ${_opcionesPrioridad[r['prioridad']]?.toLowerCase()}',
      ].join(' · ');

  Widget _filaRegla(Fila r) {
    final fin = r['vigente_hasta'] as String?;
    final desde = fechaCorta(DateTime.parse(r['vigente_desde'] as String));
    return ListTile(
      leading: const Icon(Icons.rule_outlined),
      title: Text(_nombre(_politicas!, r['politica_id'])),
      subtitle: Text(
          '${_ambito(r)}\n${fin == null ? 'Desde el $desde' : 'Del $desde al ${fechaCorta(DateTime.parse(fin))}'}'),
      trailing: !_puedeEditar
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Acciones',
              onSelected: (accion) async {
                if (accion == 'eliminar') {
                  await _eliminar('sla_asignaciones', r, _ambito(r));
                  return;
                }
                final hasta = await pedirFecha(context, DateTime.now());
                if (hasta == null) return;
                await _aplicar(
                    () => _zonaServicio.guardar(
                        'sla_asignaciones', {'vigente_hasta': fechaIso(hasta)},
                        id: r['id'] as String),
                    'finalizar la regla');
              },
              itemBuilder: (_) => [
                if (fin == null)
                  const PopupMenuItem(
                      value: 'finalizar', child: Text('Finalizar')),
                const PopupMenuItem(value: 'eliminar', child: Text('Eliminar')),
              ],
            ),
    );
  }

  /// Qué política y qué vencimientos tendría un aviso abierto ahora mismo.
  Future<String> _simular(String? zona, String? tipo, String? prioridad) async {
    final ahora = DateTime.now();
    final r = await _servicio!
        .resolver(zona: zona, tipo: tipo, prioridad: prioridad);
    switch (r['estado']) {
      case 'sin_regla':
        return 'Ninguna regla cubre este caso: el aviso quedaría sin plazo.';
      case 'sin_version':
        return 'Se aplicaría «${_nombre(_politicas!, r['politica_id'])}», pero no tiene ninguna versión publicada y vigente.';
      case 'conflicto':
        final candidatas = (r['candidatas'] as List).toSet();
        return [
          'Hay varias reglas y ninguna es la más concreta en todo:',
          for (final x in _reglas)
            if (candidatas.contains(x['id']))
              '• ${_nombre(_politicas!, x['politica_id'])}: ${_ambito(x)}',
          'Crea una regla para esta combinación exacta.',
        ].join('\n');
    }
    final politica =
        _politicas!.firstWhere((p) => p['id'] == r['politica_id']);
    final version = _hijas(politica, 'sla_versiones')
        .firstWhere((v) => v['id'] == r['version_id']);
    final lineas = [
      'Se aplica «${politica['nombre']}», versión ${version['numero']}. Un aviso abierto ahora vencería:',
    ];
    for (final o in objetivosSla.entries) {
      for (final x in _hijas(version, 'sla_objetivos')) {
        if (x['objetivo'] != o.key) continue;
        final vence = await _servicio!.vencimiento(
            version['calendario_id'] as String, ahora, x['minutos'] as int);
        lineas.add(
            '• ${o.value}: ${vence == null ? 'sin fecha' : DateFormat('dd/MM/yyyy HH:mm').format(vence)}');
      }
    }
    return lineas.join('\n');
  }

  Future<void> _comprobar() async {
    String? zona, tipo, prioridad, resultado;
    await showFormPopup<void>(
      context,
      icon: Icons.fact_check_outlined,
      title: 'Comprobar qué plazo se aplica',
      width: 520,
      builder: (contexto, desplazamiento) => StatefulBuilder(
        builder: (contexto, refrescar) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                controller: desplazamiento,
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _desplegable('Zona', zona,
                        _opcionesArbol(_zonas, 'Sin zona'), (v) => zona = v),
                    const SizedBox(height: 16),
                    _desplegable(
                        'Infraestructura',
                        tipo,
                        _opcionesArbol(_tipos, 'Sin infraestructura'),
                        (v) => tipo = v),
                    const SizedBox(height: 16),
                    _desplegable(
                        'Prioridad',
                        prioridad,
                        {..._opcionesPrioridad, null: 'Sin prioridad'},
                        (v) => prioridad = v),
                    if (resultado != null) ...[
                      const SizedBox(height: 16),
                      Semantics(liveRegion: true, child: Text(resultado!)),
                    ],
                  ],
                ),
              ),
            ),
            FormPopupFooter(
              cancelLabel: 'Cerrar',
              submitLabel: 'Comprobar',
              onSubmit: () async {
                String texto;
                try {
                  texto = await _simular(zona, tipo, prioridad);
                } catch (e) {
                  texto = mensajeDeRechazo(e, 'comprobar el plazo');
                }
                if (contexto.mounted) refrescar(() => resultado = texto);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _lista(List<Fila> filas, Widget Function(Fila) fila, String vacio,
          List<Widget> acciones) =>
      ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (acciones.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(spacing: 8, runSpacing: 8, children: acciones),
            ),
          if (filas.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(vacio, textAlign: TextAlign.center),
            ),
          for (final f in filas) fila(f),
        ],
      );

  Widget _boton(String texto, VoidCallback accion) => FilledButton.icon(
      icon: const Icon(Icons.add), label: Text(texto), onPressed: accion);

  @override
  Widget build(BuildContext context) {
    final Widget cuerpo;
    if (_servicio == null) {
      cuerpo = const Center(
          child: Text('No se ha encontrado ningún espacio de trabajo'));
    } else if (_error != null) {
      cuerpo = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(UserFacingError.uiMessage(_error, action: 'cargar los plazos')),
            const SizedBox(height: 12),
            FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
          ],
        ),
      );
    } else if (_politicas == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else {
      cuerpo = TabBarView(
        children: [
          _lista(
              _politicas!,
              _filaPolitica,
              'Todavía no hay políticas. Crea antes un calendario y después la política con sus plazos.',
              [if (_puedeEditar) _boton('Política', _editarPolitica)]),
          _lista(
              _reglas,
              _filaRegla,
              'Todavía no hay reglas: ningún aviso tendría plazo.',
              [
                if (_puedeEditar) _boton('Regla', _nuevaRegla),
                OutlinedButton.icon(
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Comprobar'),
                    onPressed: _comprobar),
              ]),
          _lista(_calendarios, _filaCalendario, 'Todavía no hay calendarios.',
              [if (_puedeEditar) _boton('Calendario', _editarCalendario)]),
        ],
      );
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Plazos de servicio (SLA)'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Políticas'),
            Tab(text: 'Reglas'),
            Tab(text: 'Calendarios'),
          ]),
        ),
        body: cuerpo,
      ),
    );
  }
}
