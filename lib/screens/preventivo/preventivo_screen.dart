import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/preventivo_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';

/// Mantenimiento preventivo: visitas programadas y planes que las generan.
class PreventivoScreen extends StatefulWidget {
  const PreventivoScreen({super.key});

  @override
  State<PreventivoScreen> createState() => _PreventivoScreenState();
}

class _PreventivoScreenState extends State<PreventivoScreen> {
  PreventivoService? _servicio;
  late IncidenciaService _incidencias;
  Object? _error;
  bool _gestiona = false, _terminadas = false;
  List<Fila>? _planes;
  List<Fila> _visitas = [];
  late Catalogos _catalogos;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = PreventivoService(empresa);
      _incidencias = IncidenciaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final (g, p, v, c) = await (
        _incidencias.gestiona(),
        _servicio!.planes(),
        _servicio!.visitas(terminadas: _terminadas),
        _incidencias.catalogos(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _planes = p;
        _visitas = v;
        _catalogos = c;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String _donde(Fila f) {
    final activo =
        _catalogos.activos.where((a) => a['id'] == f['activo_id']).firstOrNull;
    if (activo != null) return '${activo['codigo']} · ${activo['nombre']}';
    return [
      nombreDe(_catalogos.zonas, f['zona_id']),
      if (f['tipo_id'] != null) nombreDe(_catalogos.tipos, f['tipo_id']),
    ].join(' · ');
  }

  Widget _filaVisita(Fila v) {
    final orden = v['work_orders'] as Fila;
    final fecha = DateTime.parse(v['fecha'] as String);
    final estado =
        estadoVisita(orden['status'] as String?, fecha, DateTime.now());
    return ListTile(
      leading: Icon(
          switch (estado) {
            'Hecha' => Icons.check_circle_outline,
            'Vencida' => Icons.error_outline,
            'Anulada' => Icons.cancel_outlined,
            _ => Icons.event_outlined,
          },
          color: switch (estado) {
            'Hecha' => AppColors.successDark,
            'Vencida' => AppColors.error,
            _ => AppColors.textTertiary,
          }),
      title: Text(v['planes_preventivos']?['nombre'] as String? ??
          'Plan no disponible'),
      subtitle: Text([
        '$estado · ${fechaCorta(fecha)}',
        orden['number'],
        if (orden['zona_id'] != null)
          nombreDe(_catalogos.zonas, orden['zona_id']),
        textoAsignacion(orden, _catalogos),
      ].join(' · ')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go('/work-orders/${orden['id']}'),
    );
  }

  Widget _filaPlan(Fila p) {
    final n = hijas(p, 'visitas_preventivas').length;
    return ListTile(
      leading: const Icon(Icons.event_repeat_outlined),
      title: Text(p['nombre'] as String),
      subtitle: Text([
        textoPeriodicidad(p['cada'] as int, p['unidad'] as String),
        _donde(p),
        'Puntos: ${(p['puntos'] as List).length}',
        'Visitas generadas: $n',
        if (p['activo'] != true) 'Detenido',
      ].join(' · ')),
      trailing: _gestiona
          ? IconButton(
              tooltip: 'Editar',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _editar(p))
          : null,
    );
  }

  Future<void> _editar([Fila? p]) async {
    final nombre = TextEditingController(text: p?['nombre'] as String?);
    final instrucciones =
        TextEditingController(text: p?['instrucciones'] as String?);
    final puntos = TextEditingController(
        text: p == null ? '' : escribirPuntos(p['puntos'] as List));
    final cadaActual = p?['cada'] as int? ?? 1;
    final cada = TextEditingController(text: '$cadaActual');
    final antelacion =
        TextEditingController(text: '${p?['antelacion_dias'] ?? 7}');
    final hora = TextEditingController(
        text: (p?['hora'] as String? ?? '08:00').substring(0, 5));
    final horas = TextEditingController(
        text: '${p?['horas'] ?? 2}'.replaceFirst('.', ','));
    var unidad = p?['unidad'] as String? ?? 'mes';
    var proyecto = (p?['project_id'] ??
        (_catalogos.proyectos.length == 1
            ? _catalogos.proyectos.keys.single
            : null)) as String?;
    var activo = p?['activo_id'] as String?;
    var zona = p?['zona_id'] as String?;
    var tipo = p?['tipo_id'] as String?;
    var cuadrilla = p?['cuadrilla_id'] as String?;
    var primera = p == null
        ? DateTime.now()
        : DateTime.parse(p['primera'] as String);
    var enMarcha = p?['activo'] as bool? ?? true;
    // Con visitas ya generadas, cambiar la periodicidad descuadraría los periodos.
    final fijo = p != null && hijas(p, 'visitas_preventivas').isNotEmpty;
    await mostrarFormulario(
      context,
      icono: Icons.event_repeat_outlined,
      titulo: p == null ? 'Nuevo plan preventivo' : 'Editar plan',
      boton: p == null ? 'Crear' : 'Guardar',
      campos: (contexto, refrescar) => [
        if (_catalogos.proyectos.isEmpty)
          const Text('Crea antes un proyecto: toda orden pertenece a uno.'),
        StackedField(
            label: 'Nombre',
            child: TextField(controller: nombre, autofocus: true)),
        desplegable(
            'Proyecto',
            proyecto,
            {null: 'Elige un proyecto', ..._catalogos.proyectos},
            (v) => proyecto = v),
        desplegable(
            'Infraestructura concreta',
            activo,
            {
              null: 'Ninguna: el plan es de una zona',
              for (final a in _catalogos.activos)
                if (a['estado'] != 'retirado' || a['id'] == activo)
                  a['id'] as String: '${a['codigo']} · ${a['nombre']}',
            },
            (v) => refrescar(() => activo = v)),
        if (activo == null) ...[
          desplegable('Zona', zona,
              opcionesArbol(_catalogos.zonas, 'Elige una zona'), (v) => zona = v),
          desplegable('Tipo de infraestructura', tipo,
              opcionesArbol(_catalogos.tipos, 'Cualquiera'), (v) => tipo = v),
        ],
        if (fijo)
          Text(
              '${textoPeriodicidad(cadaActual, unidad)} desde el ${fechaCorta(primera)}. Ya tiene visitas: para cambiar la periodicidad, detén este plan y crea otro.')
        else ...[
          StackedField(
              label: 'Se repite cada',
              child: TextField(
                  controller: cada, keyboardType: TextInputType.number)),
          desplegable(
              'Unidad',
              unidad,
              {for (final u in unidadesPeriodo.entries) u.key: u.value.$2},
              (v) => unidad = v ?? unidad),
          botonFecha(contexto, 'Primera visita', primera,
              (f) => refrescar(() => primera = f)),
        ],
        StackedField(
            label: 'Días de antelación para generar la orden',
            child: TextField(
                controller: antelacion, keyboardType: TextInputType.number)),
        StackedField(
            label: 'Hora de inicio', child: TextField(controller: hora)),
        StackedField(
            label: 'Duración prevista en horas',
            child: TextField(
                controller: horas,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true))),
        desplegable(
            'Cuadrilla',
            cuadrilla,
            {
              null: 'Sin asignar: la orden queda en borrador',
              for (final c in _catalogos.cuadrillas)
                if (c['activa'] == true || c['id'] == cuadrilla)
                  c['id'] as String: c['nombre'] as String,
            },
            (v) => cuadrilla = v),
        StackedField(
            label: 'Instrucciones',
            child: TextField(controller: instrucciones, maxLines: 3)),
        StackedField(
            label:
                'Lista de comprobación: un punto por línea; con * delante, obligatorio',
            child: TextField(controller: puntos, maxLines: 6)),
        if (p != null)
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('En marcha'),
              subtitle: const Text('Si se detiene, no genera más visitas.'),
              value: enMarcha,
              onChanged: (v) => refrescar(() => enMarcha = v)),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe un nombre.';
        if (proyecto == null) return 'Elige un proyecto.';
        if (activo == null && zona == null) {
          return 'Elige una infraestructura o una zona.';
        }
        final cadaN = int.tryParse(cada.text.trim());
        final dias = int.tryParse(antelacion.text.trim());
        final duracion =
            double.tryParse(horas.text.trim().replaceFirst(',', '.'));
        if (cadaN == null || cadaN < 1) return 'Indica cada cuánto se repite.';
        if (dias == null || dias < 0 || dias > 180) {
          return 'La antelación va de 0 a 180 días.';
        }
        if (duracion == null || duracion <= 0) return 'Indica la duración.';
        if (!RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(hora.text.trim())) {
          return 'Escribe la hora así: 08:00';
        }
        await ZonaService(_servicio!.empresa).guardar(
            'planes_preventivos',
            {
              'nombre': nombre.text.trim(),
              'instrucciones': oNulo(instrucciones),
              'project_id': proyecto,
              'activo_id': activo,
              'zona_id': zona,
              'tipo_id': tipo,
              'cuadrilla_id': cuadrilla,
              if (!fijo) ...{
                'cada': cadaN,
                'unidad': unidad,
                'primera': fechaIso(primera),
              },
              'antelacion_dias': dias,
              'hora': hora.text.trim(),
              'horas': duracion,
              'puntos': leerPuntos(puntos.text),
              'activo': enMarcha,
            },
            id: p?['id'] as String?);
        return null;
      },
      luego: _cargar,
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const TituloPantalla('Mantenimiento preventivo'),
            actions: [
              IconButton(
                  tooltip: 'Actualizar',
                  icon: const Icon(Icons.refresh),
                  onPressed: _servicio == null ? null : _cargar),
            ],
            bottom: const TabBar(
                tabs: [Tab(text: 'Visitas'), Tab(text: 'Planes')]),
          ),
          body: cuerpoCargado(
            hayEmpresa: _servicio != null,
            error: _error,
            cargado: _planes != null,
            accion: 'cargar el preventivo',
            reintentar: _cargar,
            cuerpo: () => TabBarView(children: [
              listaConAcciones(
                  _visitas,
                  _filaVisita,
                  _terminadas
                      ? 'No hay visitas terminadas.'
                      : 'No hay visitas pendientes.',
                  [
                    FilterChip(
                      label: const Text('Ver terminadas'),
                      selected: _terminadas,
                      onSelected: (v) {
                        setState(() => _terminadas = v);
                        _cargar();
                      },
                    ),
                  ]),
              listaConAcciones(
                  _planes!,
                  _filaPlan,
                  'Todavía no hay planes. Cada plan genera sus órdenes de trabajo cuando toca.',
                  [
                    if (_gestiona)
                      FilledButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Plan'),
                          onPressed: _editar),
                  ]),
            ]),
          ),
        ),
      );
}
