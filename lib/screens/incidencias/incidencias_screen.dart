import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/aviso_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../settings/configuracion_comun.dart';
import '../comunicaciones/piezas.dart';
import 'adjuntos_ticket.dart';
import 'piezas.dart';
import 'registro_aviso.dart';

/// Incidencias y avisos recibidos del operador.
class IncidenciasScreen extends StatefulWidget {
  const IncidenciasScreen({super.key});

  @override
  State<IncidenciasScreen> createState() => _IncidenciasScreenState();
}

class _IncidenciasScreenState extends State<IncidenciasScreen> {
  IncidenciaService? _servicio;
  late ZonaService _tablas;
  Object? _error;
  bool _gestiona = false, _terminadas = false;
  List<Fila>? _incidencias;
  List<Fila> _tickets = [];
  List<Fila> _apartados = [];
  String _busqueda = '';
  late Catalogos _catalogos;
  late final Map<String, Object?> _memoria;

  @override
  void initState() {
    super.initState();
    final persona = context.read<AuthProvider>().appUser;
    final empresa = persona?.currentWorkspaceId;
    _memoria = memoriaDeLista('incidencias', persona?.id, empresa);
    _busqueda = _memoria['busqueda'] as String? ?? '';
    _terminadas = _memoria['terminadas'] == true;
    if (empresa != null) {
      _servicio = IncidenciaService(empresa);
      _tablas = ZonaService(empresa);
      _cargar();
    }
  }

  @override
  void dispose() {
    _memoria.addAll({'busqueda': _busqueda, 'terminadas': _terminadas});
    super.dispose();
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    try {
      final (g, i, t, c, q) = await (
        s.gestiona(),
        s.incidencias(terminadas: _terminadas),
        s.tickets(),
        s.catalogos(),
        // Quien no registra avisos recibe la lista vacía.
        AvisoService(s.empresa).cuarentena(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _incidencias = i;
        _tickets = t;
        _catalogos = c;
        _apartados = q;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _abrir(String id) => context.go('/incidents/$id');

  Future<void> _nueva([Fila? ticket]) => editarIncidencia(context,
      servicio: _servicio!,
      catalogos: _catalogos,
      ticket: ticket,
      luego: (id) async => _abrir(id));

  // Incidencias ---------------------------------------------------------------

  Widget _filaIncidencia(Fila i) => ListTile(
        leading: const Icon(Icons.report_problem_outlined),
        title: Text('${i['numero']} · ${i['titulo']}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text([
              estadosIncidencia[i['estado']],
              'Prioridad ${WorkOrderPriority.fromWire(i['prioridad'] as String?).label.toLowerCase()}',
              if (i['zona_id'] != null)
                nombreDe(_catalogos.zonas, i['zona_id']),
            ].join(' · ')),
            resumenPlazo(i),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _abrir(i['id'] as String),
      );

  // Tickets -------------------------------------------------------------------

  Future<void> _registrarTicket() =>
      registrarAviso(context, AvisoService(_servicio!.empresa), luego: _cargar);

  Future<void> _descartar(Fila t) async {
    final motivo = await pedirTexto(context, 'Descartar el ticket', 'Motivo',
        boton: 'Descartar');
    if (motivo == null || !mounted) return;
    await aplicarCambio(
        context,
        () => _tablas.guardar(
            'tickets', {'estado': 'descartado', 'motivo': motivo},
            id: t['id'] as String),
        'descartar el ticket',
        luego: _cargar);
  }

  Widget _filaTicket(Fila t) {
    final versiones = hijas(t, 'ticket_versiones')
      ..sort((a, b) => (b['numero'] as int).compareTo(a['numero'] as int));
    final activas = [
      for (final i in hijas(t, 'incidencias'))
        if (i['estado'] != 'anulada') i
    ];
    return ExpansionTile(
      key: PageStorageKey(t['id']),
      leading: const Icon(Icons.mark_email_unread_outlined),
      title: Text(t['asunto'] as String),
      subtitle: Text([
        t['origen'],
        t['id_externo'] ?? 'Sin identificador',
        estadosTicket[t['estado']],
        if (t['motivo'] != null) t['motivo'],
      ].join(' · ')),
      childrenPadding: const EdgeInsets.fromLTRB(40, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final v in versiones) ...[
          Text(
              'Versión ${v['numero']}, recibida el ${fechaHora(fechaDe(v['recibida_en'])!)}${(v['cabeceras'] as Map?)?['remitente'] == null ? '' : ' de ${v['cabeceras']['remitente']}'}: ${v['asunto']}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          SelectableText(v['contenido'] as String),
          const SizedBox(height: 12),
        ],
        AdjuntosTicket(
            servicio: _servicio!,
            ticket: t['id'] as String,
            puedeAdjuntar: _gestiona),
        HistorialComunicaciones(tipo: 'ticket', entidad: t['id'] as String),
        Wrap(spacing: 8, children: [
          for (final i in activas)
            TextButton(
                onPressed: () => _abrir(i['id'] as String),
                child: Text('Ver incidencia ${i['numero']}')),
          if (_gestiona && activas.isEmpty)
            TextButton(
                onPressed: () => _nueva(t),
                child: const Text('Crear incidencia')),
          if (_gestiona && t['estado'] == 'por_revisar') ...[
            if (activas.isNotEmpty)
              TextButton(
                  onPressed: () => aplicarCambio(
                      context,
                      () => _tablas.guardar(
                          'tickets', {'estado': 'revisado', 'motivo': null},
                          id: t['id'] as String),
                      'marcar el ticket como revisado',
                      luego: _cargar),
                  child: const Text('Marcar como revisado')),
            if (activas.isEmpty)
              TextButton(
                  onPressed: () => _descartar(t),
                  child: const Text('Descartar')),
          ],
        ]),
      ],
    );
  }

  /// Filtra por los [campos] que se ven en la fila.
  List<Fila> _filtra(List<Fila> filas, List<String> campos) => [
        for (final f in filas)
          if (coincide(_busqueda, [for (final c in campos) f[c]])) f
      ];

  Widget _buscador() => SizedBox(
        width: 280,
        child: TextFormField(
          initialValue: _busqueda,
          decoration: const InputDecoration(
              labelText: 'Buscar', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() => _busqueda = v),
        ),
      );

  Widget _boton(String texto, VoidCallback accion) => FilledButton.icon(
      icon: const Icon(Icons.add), label: Text(texto), onPressed: accion);

  @override
  Widget build(BuildContext context) {
    final cargado = _incidencias != null;
    final porRevisar =
        _tickets.where((t) => t['estado'] == 'por_revisar').length;
    final cuerpo = cuerpoCargado(
        hayEmpresa: _servicio != null,
        error: _error,
        cargado: cargado,
        accion: 'cargar las incidencias',
        reintentar: _cargar,
        cuerpo: () => TabBarView(children: [
          listaConAcciones(
              _filtra(_incidencias!, const ['numero', 'titulo', 'afectacion']),
              _filaIncidencia,
              _busqueda.isNotEmpty
                  ? 'Ninguna incidencia coincide con la búsqueda.'
                  : _terminadas
                  ? 'No hay incidencias terminadas.'
                  : 'No hay incidencias abiertas.',
              [
                if (_gestiona) _boton('Incidencia', _nueva),
                _buscador(),
                FilterChip(
                  label: const Text('Ver terminadas'),
                  selected: _terminadas,
                  onSelected: (v) {
                    setState(() => _terminadas = v);
                    _cargar();
                  },
                ),
              ]),
          listaConAcciones(_tickets, _filaTicket, 'No hay tickets registrados.',
              [
            if (_gestiona) _boton('Ticket', _registrarTicket),
            if (_apartados.isNotEmpty)
              OutlinedButton.icon(
                  icon: const Icon(Icons.warning_amber_outlined),
                  label: Text('Cuarentena (${_apartados.length})'),
                  onPressed: () => verCuarentena(
                      context, AvisoService(_servicio!.empresa), _apartados,
                      luego: _cargar)),
          ]),
        ]));
    return DefaultTabController(
      length: 2,
      initialIndex: _memoria['pestana'] as int? ?? 0,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Incidencias'),
          actions: [
            IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _servicio == null ? null : _cargar),
          ],
          bottom: TabBar(onTap: (i) => _memoria['pestana'] = i, tabs: [
            const Tab(text: 'Incidencias'),
            Tab(text: porRevisar == 0 ? 'Tickets' : 'Tickets ($porRevisar)'),
          ]),
        ),
        body: cuerpo,
      ),
    );
  }
}
