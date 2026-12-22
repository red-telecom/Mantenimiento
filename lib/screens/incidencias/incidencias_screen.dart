import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';
import 'adjuntos_ticket.dart';
import 'piezas.dart';

/// Incidencias, avisos recibidos del operador e infraestructura de red.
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
  String _busqueda = '';
  late Catalogos _catalogos;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = IncidenciaService(empresa);
      _tablas = ZonaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    try {
      final (g, i, t, c) = await (
        s.gestiona(),
        s.incidencias(terminadas: _terminadas),
        s.tickets(),
        s.catalogos(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _incidencias = i;
        _tickets = t;
        _catalogos = c;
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

  Future<void> _registrarTicket() async {
    final origen = TextEditingController();
    final externo = TextEditingController();
    final asunto = TextEditingController();
    final contenido = TextEditingController();
    final avisos = ScaffoldMessenger.of(context);
    await mostrarFormulario(
      context,
      icono: Icons.mark_email_unread_outlined,
      titulo: 'Registrar un ticket',
      boton: 'Registrar',
      campos: (_, __) => [
        const Text(
            'Pega el aviso tal como llegó. Si ya estaba registrado no se duplica, y si ha cambiado se guarda como otra versión.'),
        StackedField(
            label: 'Origen (operador o canal)',
            child: TextField(controller: origen, autofocus: true)),
        StackedField(
            label: 'Identificador del operador',
            child: TextField(controller: externo)),
        StackedField(label: 'Asunto', child: TextField(controller: asunto)),
        StackedField(
            label: 'Contenido',
            child: TextField(controller: contenido, maxLines: 8)),
      ],
      enviar: () async {
        if (origen.text.trim().isEmpty) return 'Indica de dónde viene.';
        if (asunto.text.trim().isEmpty) return 'Escribe el asunto.';
        final r = await _servicio!.registrarTicket(origen.text.trim(),
            oNulo(externo), asunto.text.trim(), contenido.text);
        avisos.showSnackBar(SnackBar(
            content: Text(switch (r) {
          'repetido' => 'Este ticket ya estaba registrado: no se ha duplicado.',
          'reenvio' =>
            'El ticket ya existía con otro contenido. Se ha guardado la versión nueva.',
          _ => 'Ticket registrado.',
        })));
        return null;
      },
      luego: _cargar,
    );
  }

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
              'Versión ${v['numero']}, recibida el ${fechaHora(fechaDe(v['recibida_en'])!)}: ${v['asunto']}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          SelectableText(v['contenido'] as String),
          const SizedBox(height: 12),
        ],
        AdjuntosTicket(
            servicio: _servicio!,
            ticket: t['id'] as String,
            puedeAdjuntar: _gestiona),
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

  // Infraestructura -------------------------------------------------------------

  Future<void> _editarActivo([Fila? a]) async {
    final codigo = TextEditingController(text: a?['codigo'] as String?);
    final nombre = TextEditingController(text: a?['nombre'] as String?);
    final ubicacion = TextEditingController(text: a?['ubicacion'] as String?);
    final coordenadas = TextEditingController(
        text: a?['latitud'] == null ? '' : '${a!['latitud']}, ${a['longitud']}');
    final notas = TextEditingController(text: a?['notas'] as String?);
    var clase = a?['clase'] as String? ?? 'nodo';
    var tipo = a?['tipo_id'] as String?;
    var zona = a?['zona_id'] as String?;
    var estado = a?['estado'] as String? ?? 'en_servicio';
    var superior = a?['superior_id'] as String?;
    var origen = a?['origen_id'] as String?;
    var destino = a?['destino_id'] as String?;
    Map<String?, String> elige(String vacio, Set<String> clases) => {
          null: vacio,
          for (final x in _catalogos.activos)
            if (clases.contains(x['clase']) && x['id'] != a?['id'])
              x['id'] as String: '${x['codigo']} · ${x['nombre']}',
        };
    await mostrarFormulario(
      context,
      icono: Icons.hub_outlined,
      titulo: a == null ? 'Nueva infraestructura' : 'Editar infraestructura',
      boton: a == null ? 'Crear' : 'Guardar',
      campos: (_, refrescar) => [
        if (a == null)
          desplegable('Clase', clase, clasesActivo,
              (v) => refrescar(() => clase = v ?? clase)),
        StackedField(
            label: 'Código',
            child: TextField(controller: codigo, autofocus: true)),
        StackedField(label: 'Nombre', child: TextField(controller: nombre)),
        desplegable('Tipo', tipo,
            opcionesArbol(_catalogos.tipos, 'Elige un tipo'), (v) => tipo = v),
        desplegable('Zona', zona, opcionesArbol(_catalogos.zonas, 'Sin indicar'),
            (v) => zona = v),
        desplegable(
            'Estado', estado, estadosActivo, (v) => estado = v ?? estado),
        if (clase == 'tramo') ...[
          desplegable('Nodo de origen', origen,
              elige('Sin indicar', {'nodo'}), (v) => origen = v),
          desplegable('Nodo de destino', destino,
              elige('Sin indicar', {'nodo'}), (v) => destino = v),
        ],
        if (clase == 'elemento')
          desplegable('Situado en', superior,
              elige('Sin indicar', {'nodo', 'tramo'}), (v) => superior = v),
        StackedField(
            label: 'Ubicación', child: TextField(controller: ubicacion)),
        StackedField(
            label: 'Coordenadas (latitud, longitud)',
            child: TextField(controller: coordenadas)),
        StackedField(
            label: 'Notas', child: TextField(controller: notas, maxLines: 3)),
      ],
      enviar: () async {
        if (codigo.text.trim().isEmpty || nombre.text.trim().isEmpty) {
          return 'Escribe el código y el nombre.';
        }
        if (tipo == null) return 'Elige un tipo.';
        final puntos = [
          for (final x in coordenadas.text.split(',')) double.tryParse(x.trim())
        ];
        final conPunto = coordenadas.text.trim().isNotEmpty;
        if (conPunto && (puntos.length != 2 || puntos.contains(null))) {
          return 'Escribe las coordenadas así: 40.416775, -3.703790';
        }
        await _tablas.guardar(
            'activos_red',
            {
              'codigo': codigo.text.trim(),
              'nombre': nombre.text.trim(),
              'clase': clase,
              'tipo_id': tipo,
              'zona_id': zona,
              'estado': estado,
              'superior_id': clase == 'elemento' ? superior : null,
              'origen_id': clase == 'tramo' ? origen : null,
              'destino_id': clase == 'tramo' ? destino : null,
              'ubicacion': oNulo(ubicacion),
              'latitud': conPunto ? puntos[0] : null,
              'longitud': conPunto ? puntos[1] : null,
              'notas': oNulo(notas),
            },
            id: a?['id'] as String?);
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _filaActivo(Fila a) => ListTile(
        leading: Icon(switch (a['clase']) {
          'nodo' => Icons.hub_outlined,
          'tramo' => Icons.timeline,
          _ => Icons.settings_input_component_outlined,
        }),
        title: Text('${a['codigo']} · ${a['nombre']}'),
        subtitle: Text([
          clasesActivo[a['clase']],
          nombreDe(_catalogos.tipos, a['tipo_id']),
          if (a['zona_id'] != null) nombreDe(_catalogos.zonas, a['zona_id']),
          estadosActivo[a['estado']],
        ].join(' · ')),
        trailing: !_gestiona
            ? null
            : PopupMenuButton<bool>(
                tooltip: 'Opciones',
                onSelected: (editar) async {
                  if (editar) return _editarActivo(a);
                  if (await confirmarBorrado(context, a['nombre'] as String) &&
                      mounted) {
                    await aplicarCambio(
                        context,
                        () => _tablas.borrar('activos_red', a['id'] as String),
                        'eliminar la infraestructura',
                        luego: _cargar);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: true, child: Text('Editar')),
                  PopupMenuItem(value: false, child: Text('Eliminar')),
                ],
              ),
      );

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
    final Widget cuerpo;
    if (_servicio == null) {
      cuerpo = const Center(
          child: Text('No se ha encontrado ningún espacio de trabajo'));
    } else if (_error != null) {
      cuerpo = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(UserFacingError.uiMessage(_error,
              action: 'cargar las incidencias')),
          const SizedBox(height: 12),
          FilledButton(onPressed: _cargar, child: const Text('Reintentar')),
        ]),
      );
    } else if (!cargado) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else {
      cuerpo = TabBarView(children: [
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
            [if (_gestiona) _boton('Ticket', _registrarTicket)]),
        listaConAcciones(
            _filtra(_catalogos.activos,
                const ['codigo', 'nombre', 'ubicacion', 'notas']),
            _filaActivo,
            _busqueda.isEmpty
                ? 'Todavía no hay infraestructura dada de alta.'
                : 'Ninguna infraestructura coincide con la búsqueda.',
            [
              if (_gestiona) _boton('Infraestructura', _editarActivo),
              _buscador(),
            ]),
      ]);
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Incidencias'),
          actions: [
            IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _servicio == null ? null : _cargar),
          ],
          bottom: TabBar(tabs: [
            const Tab(text: 'Incidencias'),
            Tab(text: porRevisar == 0 ? 'Tickets' : 'Tickets ($porRevisar)'),
            const Tab(text: 'Infraestructura'),
          ]),
        ),
        body: cuerpo,
      ),
    );
  }
}
