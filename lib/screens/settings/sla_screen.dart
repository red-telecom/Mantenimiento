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
  List<Fila> _calendarios = [], _reglas = [], _zonas = [], _tipos = [], _avisos = [], _alertas = [];
  Map<String?, String> _roles = {}, _personas = {};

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
      final (r, roles, personas) = await (Future.wait([
        s.politicas(),
        s.calendarios(),
        s.reglas(),
        _zonaServicio.zonas(),
        _zonaServicio.tipos(),
        s.cobertura(),
        s.avisos(),
      ]), s.roles(), _zonaServicio.personas()).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _politicas = r[0];
        _calendarios = r[1];
        _reglas = r[2];
        _zonas = r[3];
        _tipos = r[4];
        _avisos = r[5];
        _alertas = r[6];
        _roles = roles;
        _personas = personas;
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

  Widget _interruptorActivo(bool valor, ValueChanged<bool> alCambiar) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('En uso'),
        subtitle: const Text(
            'Al desactivar, deja de ofrecerse y se conserva el histórico.'),
        value: valor,
        onChanged: alCambiar,
      );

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
    await mostrarFormulario(
      context,
      luego: _cargar,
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
    await mostrarFormulario(
      context,
      luego: _cargar,
      icono: Icons.event_busy_outlined,
      titulo: 'Festivo en ${c['nombre']}',
      boton: 'Añadir',
      campos: (contexto, refrescar) => [
        botonFecha(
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
    await mostrarFormulario(
      context,
      luego: _cargar,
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
    await mostrarFormulario(
      context,
      luego: _cargar,
      icono: Icons.timer_outlined,
      titulo: borrador == null
          ? 'Nueva versión de ${politica['nombre']}'
          : 'Borrador de ${politica['nombre']}',
      boton: 'Guardar borrador',
      campos: (contexto, refrescar) => [
        desplegable(
            'Calendario',
            calendario,
            {
              for (final c in _calendarios)
                if (c['activo'] == true || c['id'] == calendario)
                  c['id'] as String: c['nombre'] as String
            },
            (v) => refrescar(() => calendario = v)),
        botonFecha(contexto, 'Se aplica desde', desde,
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
    await mostrarFormulario(
      context,
      luego: _cargar,
      icono: Icons.rule_outlined,
      titulo: 'Nueva regla',
      boton: 'Crear',
      campos: (contexto, refrescar) => [
        desplegable(
            'Política',
            politica,
            {
              for (final p in _politicas!)
                if (p['activa'] == true) p['id'] as String: p['nombre'] as String
            },
            (v) => politica = v),
        desplegable('Zona', zona, opcionesArbol(_zonas, 'Cualquier zona'),
            (v) => zona = v),
        desplegable('Infraestructura', tipo,
            opcionesArbol(_tipos, 'Cualquier infraestructura'), (v) => tipo = v),
        desplegable('Prioridad', prioridad, _opcionesPrioridad,
            (v) => prioridad = v),
        botonFecha(contexto, 'Vigente desde', desde,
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

  // Avisos ----------------------------------------------------------------------

  String _destino(Fila a) => a['rol_id'] != null
      ? 'Rol ${_roles[a['rol_id']] ?? 'no disponible'}'
      : a['persona_id'] != null
          ? _personas[a['persona_id']] ?? 'Persona no disponible'
          : 'Quien responde de la incidencia';

  Widget _filaAlerta(Fila a) {
    final nombre =
        '${objetivosSla[a['objetivo']] ?? 'Cualquier plazo'}: ${textoAviso(a['minutos'] as int).toLowerCase()}';
    return ListTile(
      leading: const Icon(Icons.notifications_active_outlined),
      title: Text(nombre),
      subtitle: Text(
          [_destino(a), if (a['activo'] != true) 'Desactivado'].join(' · ')),
      trailing: !_puedeEditar
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Acciones',
              onSelected: (accion) => accion == 'eliminar'
                  ? _eliminar('sla_avisos', a, nombre)
                  : _aplicar(
                      () => _zonaServicio.guardar(
                          'sla_avisos', {'activo': a['activo'] != true},
                          id: a['id'] as String),
                      'cambiar el aviso'),
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'cambiar',
                    child: Text(
                        a['activo'] == true ? 'Desactivar' : 'Activar')),
                const PopupMenuItem(value: 'eliminar', child: Text('Eliminar')),
              ],
            ),
    );
  }

  Future<void> _nuevaAlerta() {
    String? objetivo, destino;
    var momento = 'antes';
    final cuanto = TextEditingController(text: '1');
    return mostrarFormulario(
      context,
      icono: Icons.notifications_active_outlined,
      titulo: 'Nuevo aviso',
      boton: 'Crear',
      campos: (_, refrescar) => [
        desplegable('Plazo', objetivo,
            {null: 'Cualquiera', ...objetivosSla}, (v) => objetivo = v),
        desplegable(
            'Cuándo avisar',
            momento,
            const {
              'antes': 'Antes de vencer',
              'vencer': 'Al vencer',
              'despues': 'Después de vencer',
            },
            (v) => refrescar(() => momento = v ?? momento)),
        if (momento != 'vencer')
          StackedField(
              label: 'Cuánto, en horas (por ejemplo 2 o 0:30)',
              child: TextField(controller: cuanto)),
        desplegable(
            'A quién',
            destino,
            {
              null: 'Quien responde de la incidencia',
              for (final r in _roles.entries) 'rol:${r.key}': 'Rol ${r.value}',
              for (final p in _personas.entries) 'persona:${p.key}': p.value,
            },
            (v) => destino = v),
      ],
      enviar: () async {
        final minutos = momento == 'vencer' ? 0 : leerPlazo(cuanto.text);
        if (minutos == null) return 'Escribe las horas así: 2 o 0:30';
        if (minutos > 43200) return 'Como máximo, 720 horas.';
        final partes = destino?.split(':');
        await _zonaServicio.guardar('sla_avisos', {
          'objetivo': objetivo,
          'minutos': momento == 'despues' ? -minutos : minutos,
          if (partes != null) '${partes[0]}_id': partes[1],
        });
        return null;
      },
      luego: _cargar,
    );
  }

  String _textoAviso(Fila a) {
    final prioridades = (a['prioridades'] as List).cast<String>();
    return [
      switch (a['estado']) {
        'conflicto' => 'Reglas en conflicto',
        'sin_version' => 'La política no tiene versión publicada y vigente',
        _ => 'Ninguna regla lo cubre',
      },
      prioridades.length == _opcionesPrioridad.keys.nonNulls.length
          ? 'cualquier prioridad'
          : 'prioridad ${prioridades.map((p) => _opcionesPrioridad[p]?.toLowerCase()).join(', ')}',
    ].join(' · ');
  }

  Future<void> _verAvisos() => showDialog<void>(
        context: context,
        builder: (contexto) => AlertDialog(
          title: const Text('Zonas sin un plazo claro'),
          content: SizedBox(
            width: 480,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text(
                    'Una incidencia abierta aquí quedaría sin plazo hasta que se corrijan las reglas.'),
                for (final a in _avisos)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        '${_nombre(_zonas, a['zona_id'])} · ${_nombre(_tipos, a['tipo_id'])}'),
                    subtitle: Text(_textoAviso(a)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(contexto),
                child: const Text('Cerrar')),
          ],
        ),
      );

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
                    desplegable('Zona', zona,
                        opcionesArbol(_zonas, 'Sin zona'), (v) => zona = v),
                    const SizedBox(height: 16),
                    desplegable(
                        'Infraestructura',
                        tipo,
                        opcionesArbol(_tipos, 'Sin infraestructura'),
                        (v) => tipo = v),
                    const SizedBox(height: 16),
                    desplegable(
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
          listaConAcciones(
              _politicas!,
              _filaPolitica,
              'Todavía no hay políticas. Crea antes un calendario y después la política con sus plazos.',
              [if (_puedeEditar) _boton('Política', _editarPolitica)]),
          listaConAcciones(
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
          listaConAcciones(_calendarios, _filaCalendario, 'Todavía no hay calendarios.',
              [if (_puedeEditar) _boton('Calendario', _editarCalendario)]),
          listaConAcciones(
              _alertas,
              _filaAlerta,
              'Todavía no hay avisos: nadie recibirá una notificación cuando un plazo esté a punto de vencer.',
              [if (_puedeEditar) _boton('Aviso', _nuevaAlerta)]),
        ],
      );
    }
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Plazos de servicio (SLA)'),
          bottom: const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
            Tab(text: 'Políticas'),
            Tab(text: 'Reglas'),
            Tab(text: 'Calendarios'),
            Tab(text: 'Avisos'),
          ]),
        ),
        body: Column(children: [
          if (_error == null && _avisos.isNotEmpty)
            ListTile(
              leading: Icon(Icons.warning_amber_outlined,
                  color: Theme.of(context).colorScheme.error),
              title: const Text('Hay zonas sin un plazo claro'),
              subtitle: Text('Casos por resolver: ${_avisos.length}'),
              trailing: TextButton(
                  onPressed: _verAvisos, child: const Text('Ver')),
            ),
          Expanded(child: cuerpo),
        ]),
      ),
    );
  }
}
