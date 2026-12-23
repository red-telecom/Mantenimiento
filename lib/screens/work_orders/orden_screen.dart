import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/service_locator.dart';
import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/material_service.dart';
import '../../services/supabase/preventivo_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../utils/etiquetas.dart';
import '../../utils/user_facing_error.dart';
import '../preventivo/lista_visita.dart';
import '../comunicaciones/piezas.dart';
import '../settings/configuracion_comun.dart';
import 'ficha_formulario.dart';
import 'orden_formulario.dart';

/// Cambios que admite cada estado, con el texto del botón. La base de datos aplica las mismas reglas.
const _cambios = {
  WorkOrderStatus.draft: {
    WorkOrderStatus.issued: 'Emitir',
    WorkOrderStatus.cancelled: 'Cancelar orden',
  },
  WorkOrderStatus.issued: {
    WorkOrderStatus.inProgress: 'Empezar',
    WorkOrderStatus.onHold: 'Pausar',
    WorkOrderStatus.cancelled: 'Cancelar orden',
  },
  WorkOrderStatus.inProgress: {
    WorkOrderStatus.completed: 'Terminar',
    WorkOrderStatus.onHold: 'Pausar',
    WorkOrderStatus.cancelled: 'Cancelar orden',
  },
  WorkOrderStatus.onHold: {
    WorkOrderStatus.inProgress: 'Reanudar',
    WorkOrderStatus.cancelled: 'Cancelar orden',
  },
};

const _estadosAsignacion = {
  'pendiente': 'sin responder',
  'aceptada': 'aceptada',
  'rechazada': 'rechazada',
  'retirada': 'retirada',
};

/// Ficha de una orden de trabajo.
class OrdenScreen extends StatefulWidget {
  const OrdenScreen({super.key, required this.id});

  final String id;

  @override
  State<OrdenScreen> createState() => _OrdenScreenState();
}

class _OrdenScreenState extends State<OrdenScreen> {
  IncidenciaService? _servicio;
  Object? _error;
  bool _cargada = false, _gestiona = false, _puedeCambiar = false;
  Fila? _o, _visita;
  List<String> _fotos = const [];
  late Catalogos _catalogos;

  @override
  void initState() {
    super.initState();
    final acceso = context.read<AuthProvider>();
    final empresa = acceso.appUser?.currentWorkspaceId;
    _puedeCambiar =
        acceso.effectivePermissions.hasModuleAccess('work_orders', 'write');
    if (empresa != null) {
      _servicio = IncidenciaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    try {
      final (g, o, c, v, f) = await (
        s.gestiona(),
        Supabase.instance.client
            .from('work_orders')
            .select(
                '*, incidencias(id, numero, titulo), work_order_history(*), orden_asignaciones(*), orden_notas(*), orden_fichas(*, orden_ficha_historial(*)), '
                'inventory_stock_movements(movement_type, quantity, inventory_items(name, unit_of_measure))')
            .eq('id', widget.id)
            .maybeSingle(),
        s.catalogos(),
        PreventivoService(s.empresa).visitaDeOrden(widget.id),
        _leerFotos(s.empresa),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _cargada = true;
        _gestiona = g;
        _o = o;
        _catalogos = c;
        _visita = v;
        _fotos = f;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Direcciones temporales de las fotos hechas en campo.
  Future<List<String>> _leerFotos(String empresa) async {
    final cubo = Supabase.instance.client.storage.from('ordenes');
    final carpeta = '$empresa/${widget.id}';
    final ficheros = await cubo.list(
        path: carpeta,
        searchOptions: const SearchOptions(
            limit: 1000,
            sortBy: SortBy(column: 'created_at', order: 'desc')));
    if (ficheros.isEmpty) return const [];
    final firmadas = await cubo.createSignedUrls(
        [for (final f in ficheros) '$carpeta/${f.name}'], 3600);
    return [for (final f in firmadas) f.signedUrl];
  }

  Future<void> _cambiarEstado(WorkOrderStatus estado, String texto) async {
    if (estado == WorkOrderStatus.cancelled ||
        estado == WorkOrderStatus.completed) {
      final seguro = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(texto),
          content: const Text('Después no se podrá volver atrás.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Volver')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(texto)),
          ],
        ),
      );
      if (seguro != true || !mounted) return;
    }
    await aplicarCambio(
        context,
        () => ServiceLocator.workOrderService.setStatus(widget.id, estado),
        'cambiar el estado',
        luego: _cargar);
  }

  Future<void> _responder(bool acepta) async {
    final motivo = acepta
        ? null
        : await pedirTexto(context, 'Rechazar la asignación', 'Motivo',
            boton: 'Rechazar');
    if (!acepta && motivo == null || !mounted) return;
    await aplicarCambio(context,
        () => _servicio!.responderOrden(widget.id, acepta, motivo), 'responder',
        luego: _cargar);
  }

  Widget _dato(String etiqueta, String? valor) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: '$etiqueta: ',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          TextSpan(text: valor ?? 'Sin indicar'),
        ])),
      );

  static const _acciones = {
    'borrador': 'Guardada',
    'entregada': 'Entregada',
    'devuelta': 'Devuelta',
  };

  Widget _fichaTecnica(Fila f, bool abierta) {
    final entregada = f['estado'] == 'entregada';
    final servicio = FichaService();
    final campos = (f['campos'] as List).cast<Map>();
    final respuestas = f['respuestas'] as Map;
    final historial = hijas(f, 'orden_ficha_historial')
      ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: AppSpacing.md),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      shape: const Border(),
      initiallyExpanded: entregada,
      title: Text(f['nombre'] as String),
      subtitle: Text([
        entregada
            ? 'Entregada'
            : f['motivo_devolucion'] != null
                ? 'Devuelta: ${f['motivo_devolucion']}'
                : respuestas.isEmpty
                    ? 'Sin empezar'
                    : 'Sin entregar',
        if (f['obligatoria'] != true) 'opcional',
        if (campos.any((c) => fueraDeLimites(c, respuestas[c['clave']])))
          'con medidas fuera de límites',
      ].join(' · ')),
      children: [
        for (final c in campos)
          _dato(c['texto'] as String, textoRespuesta(c, respuestas[c['clave']])),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (abierta && !entregada && _puedeCambiar)
            OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Rellenar'),
                onPressed: () => rellenarFicha(context, f,
                    guardar: (datos) => servicio.guardar(widget.id, datos),
                    foto: (b) =>
                        servicio.subirFoto(_servicio!.empresa, widget.id, b),
                    luego: _cargar)),
          if (abierta && entregada && _gestiona)
            OutlinedButton.icon(
                icon: const Icon(Icons.undo),
                label: const Text('Devolver'),
                onPressed: () async {
                  final motivo = await pedirTexto(
                      context, 'Devolver la ficha', 'Motivo',
                      boton: 'Devolver');
                  if (motivo == null || !mounted) return;
                  await aplicarCambio(
                      context,
                      () => servicio.devolver(f['id'] as String, motivo),
                      'devolver la ficha',
                      luego: _cargar);
                }),
        ]),
        const SizedBox(height: AppSpacing.sm),
        for (final h in historial)
          _dato(
              fechaHora(fechaDe(h['momento'])!),
              [
                _acciones[h['accion']]!,
                if (_catalogos.personas[h['autor_id']] != null)
                  _catalogos.personas[h['autor_id']]!,
                if (h['motivo'] != null) h['motivo'] as String,
              ].join(' · ')),
      ],
    );
  }

  Widget _ficha(Fila o) {
    final estado = WorkOrderStatus.fromWire(o['status'] as String?);
    final incidencia = o['incidencias'] as Fila?;
    final historial = hijas(o, 'work_order_history')
      ..sort((a, b) =>
          (b['created_at'] as String).compareTo(a['created_at'] as String));
    final asignaciones = hijas(o, 'orden_asignaciones')
      ..sort((a, b) =>
          (b['asignada_en'] as String).compareTo(a['asignada_en'] as String));
    final notas = hijas(o, 'orden_notas')
      ..sort((a, b) =>
          fechaDe(b['momento'])!.compareTo(fechaDe(a['momento'])!));
    final fichas = hijas(o, 'orden_fichas')
      ..sort((a, b) =>
          (a['nombre'] as String).compareTo(b['nombre'] as String));
    final material = hijas(o, 'inventory_stock_movements');
    final ultima = asignaciones.firstOrNull;
    final porResponder = _puedeCambiar &&
        estado == WorkOrderStatus.issued &&
        ultima?['estado'] == 'pendiente';
    String? cuando(String campo) {
      final f = fechaDe(o[campo]);
      return f == null ? null : fechaHora(f);
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.base),
      children: [
        Text(o['title'] as String,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        Text(
            '${estado.label} · Prioridad ${WorkOrderPriority.fromWire(o['priority'] as String?).label.toLowerCase()}'),
        const SizedBox(height: AppSpacing.md),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (porResponder) ...[
            FilledButton.tonal(
                onPressed: () => _responder(true), child: const Text('Aceptar')),
            OutlinedButton(
                onPressed: () => _responder(false),
                child: const Text('Rechazar')),
          ],
          if (_puedeCambiar)
            for (final (n, c)
                in (_cambios[estado] ?? const <WorkOrderStatus, String>{})
                    .entries
                    .where((c) =>
                        _gestiona || c.key != WorkOrderStatus.cancelled)
                    .indexed)
              n == 0
                  ? FilledButton(
                      onPressed: () => _cambiarEstado(c.key, c.value),
                      child: Text(c.value))
                  : OutlinedButton(
                      onPressed: () => _cambiarEstado(c.key, c.value),
                      child: Text(c.value)),
          if (_gestiona && _cambios.containsKey(estado))
            OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Editar'),
                onPressed: () => editarOrden(context,
                    empresa: _servicio!.empresa,
                    catalogos: _catalogos,
                    orden: o,
                    luego: _cargar)),
          if (incidencia != null)
            TextButton.icon(
                icon: const Icon(Icons.report_problem_outlined),
                label: Text(
                    'Incidencia ${incidencia['numero']}: ${incidencia['titulo']}'),
                onPressed: () => context.go('/incidents/${incidencia['id']}')),
        ]),
        const Divider(height: AppSpacing.xxl),
        _dato('Trabajo que hay que hacer', o['scope_of_work'] as String?),
        _dato('Lugar', o['location'] as String?),
        _dato('Proyecto', _catalogos.proyectos[o['project_id']]),
        _dato(
            'Asignada a',
            [
              textoAsignacion(o, _catalogos),
              // Un borrador todavía no se ha comunicado a nadie.
              if (ultima != null &&
                  estado != WorkOrderStatus.draft &&
                  ultima['estado'] != 'retirada')
                _estadosAsignacion[ultima['estado']]!
            ].join(' · ')),
        if (ultima?['estado'] == 'rechazada')
          _dato('Motivo del rechazo', ultima!['motivo'] as String?),
        _dato('Inicio previsto', cuando('scheduled_start')),
        _dato('Fin previsto', cuando('scheduled_end')),
        if (o['started_at'] != null) _dato('Empezada', cuando('started_at')),
        if (o['completed_at'] != null)
          _dato('Terminada', cuando('completed_at')),
        if (_visita != null) ...[
          const Divider(height: AppSpacing.xxl),
          ListaVisita(
              servicio: PreventivoService(_servicio!.empresa),
              visita: _visita!,
              puedeResponder: _puedeCambiar &&
                  const {
                    WorkOrderStatus.issued,
                    WorkOrderStatus.inProgress,
                    WorkOrderStatus.onHold,
                  }.contains(estado),
              puedeAplazar: _gestiona && _cambios.containsKey(estado),
              luego: _cargar),
        ],
        if (fichas.isNotEmpty) ...[
          const Divider(height: AppSpacing.xxl),
          Semantics(
              header: true,
              child: Text('Fichas técnicas',
                  style: Theme.of(context).textTheme.titleMedium)),
          for (final f in fichas)
            _fichaTecnica(
                f,
                const {
                  WorkOrderStatus.issued,
                  WorkOrderStatus.inProgress,
                  WorkOrderStatus.onHold,
                }.contains(estado)),
        ],
        if (notas.isNotEmpty || _fotos.isNotEmpty) ...[
          const Divider(height: AppSpacing.xxl),
          Semantics(
              header: true,
              child: Text('Notas y fotos de campo',
                  style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(height: AppSpacing.sm),
          for (final n in notas)
            _dato(
                [
                  fechaHora(fechaDe(n['momento'])!),
                  if (_catalogos.personas[n['autor_id']] != null)
                    _catalogos.personas[n['autor_id']]!,
                ].join(' · '),
                n['texto'] as String),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, url) in _fotos.indexed)
              Tooltip(
                message: 'Ampliar foto ${i + 1}',
                child: InkWell(
                  onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog(
                          child: InteractiveViewer(
                              child: Image.network(url,
                                  semanticLabel: 'Foto ${i + 1}')))),
                  child: Image.network(url,
                      width: 120,
                      height: 120,
                      cacheWidth: 240,
                      fit: BoxFit.cover,
                      semanticLabel: 'Foto ${i + 1}',
                      errorBuilder: (_, __, ___) => const SizedBox(
                          width: 120,
                          height: 120,
                          child: Icon(Icons.broken_image_outlined))),
                ),
              ),
          ]),
        ],
        if (material.isNotEmpty) ...[
          const Divider(height: AppSpacing.xxl),
          Semantics(
              header: true,
              child: Text('Material',
                  style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(height: AppSpacing.sm),
          for (final m in material)
            _dato(m['movement_type'] == 'entrega' ? 'Entregado' : 'Devuelto',
                '${cantidadTexto(m['quantity'] as num)} ${etiqueta(m['inventory_items']['unit_of_measure'] as String)} · ${m['inventory_items']['name']}'),
        ],
        if (asignaciones.isNotEmpty) ...[
          const Divider(height: AppSpacing.xxl),
          Semantics(
              header: true,
              child: Text('Asignaciones',
                  style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(height: AppSpacing.sm),
          for (final a in asignaciones)
            _dato(
                fechaHora(fechaDe(a['asignada_en'])!),
                [
                  textoAsignacion(a, _catalogos),
                  _estadosAsignacion[a['estado']]!,
                  if (a['motivo'] != null) a['motivo'] as String,
                ].join(' · ')),
        ],
        const Divider(height: AppSpacing.xxl),
        HistorialComunicaciones(
            key: ValueKey(widget.id), tipo: 'orden', entidad: widget.id),
        Semantics(
            header: true,
            child: Text('Historial',
                style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: AppSpacing.sm),
        for (final h in historial)
          _dato(
              fechaHora(fechaDe(h['created_at'])!),
              h['to_status'] != null
                  ? 'Pasa a «${WorkOrderStatus.fromWire(h['to_status'] as String?).label}»'
                  : h['message'] as String? ?? 'Cambio en la orden'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget cuerpo;
    if (_error != null) {
      cuerpo = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(UserFacingError.uiMessage(_error, action: 'cargar la orden')),
          const SizedBox(height: 12),
          FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
        ]),
      );
    } else if (_servicio != null && !_cargada) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (_o == null) {
      cuerpo = const Center(
          child: Text('Esta orden no existe o no tienes acceso a ella.'));
    } else {
      cuerpo = _ficha(_o!);
    }
    return Scaffold(
      appBar: AppBar(
          title: Text(
              _o == null ? 'Orden de trabajo' : 'Orden ${_o!['number']}')),
      body: cuerpo,
    );
  }
}
