import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/supabase/ia_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/sla_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../conocimiento/respuesta.dart';
import '../comunicaciones/piezas.dart';
import '../settings/configuracion_comun.dart';
import '../work_orders/orden_formulario.dart';
import 'piezas.dart';

const _camposHistorial = {
  'titulo': 'título',
  'descripcion': 'descripción',
  'zona_id': 'zona',
  'tipo_id': 'infraestructura',
  'project_id': 'proyecto',
  'responsable_id': 'responsable',
  'prioridad': 'prioridad',
  'afectacion': 'afectación',
  'realidad_observada': 'realidad observada',
  'sla_estado': 'plazo aplicado',
};

/// Ficha de una incidencia: estado, plazos, infraestructura afectada, órdenes e historial.
class IncidenciaScreen extends StatefulWidget {
  const IncidenciaScreen({super.key, required this.id});

  final String id;

  @override
  State<IncidenciaScreen> createState() => _IncidenciaScreenState();
}

class _IncidenciaScreenState extends State<IncidenciaScreen> {
  IncidenciaService? _servicio;
  Object? _error;
  bool _cargada = false, _gestiona = false, _informa = false, _redactando = false;
  Fila? _i;
  late Catalogos _catalogos;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = IncidenciaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    try {
      final (g, i, c, f) = await (
        s.gestiona(),
        s.incidencia(widget.id),
        s.catalogos(),
        IaService(s.empresa).disponibles(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _cargada = true;
        _gestiona = g;
        _informa = f.contains('informes');
        _i = i;
        _catalogos = c;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _redactar() async {
    setState(() => _redactando = true);
    Fila? borrador;
    await aplicarCambio(
        context,
        () async => borrador = await IaService(_servicio!.empresa).llamar(
            'informe',
            {'peticion': const Uuid().v4(), 'incidencia': widget.id}),
        'redactar el informe',
        luego: () async {});
    if (!mounted) return;
    setState(() => _redactando = false);
    if (borrador != null) {
      await mostrarBorradorIa(
          context, 'Informe de la incidencia ${_i!['numero']}', borrador!);
    }
  }

  Future<bool> _aplicar(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: _cargar);

  Future<void> _cambiarEstado(String estado, String texto) async {
    String? motivo;
    if (pideMotivo(_i!['estado'] as String, estado)) {
      motivo = await pedirTexto(context, texto, 'Motivo', boton: texto);
      if (motivo == null || !mounted) return;
    }
    await _aplicar(() => _servicio!.cambiarEstado(widget.id, estado, motivo),
        'cambiar el estado');
  }

  Future<void> _anotar(String objetivo) async {
    var momento = DateTime.now();
    await mostrarFormulario(
      context,
      icono: Icons.timer_outlined,
      titulo: objetivosSla[objetivo]!,
      boton: 'Anotar',
      campos: (contexto, refrescar) => [
        botonFechaHora(contexto, '¿Cuándo se hizo?', momento,
            (f) => refrescar(() => momento = f)),
        const Text('Una vez anotado, no se puede cambiar.'),
      ],
      enviar: () async {
        await _servicio!.cumplir(widget.id, objetivo, momento);
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _anadirActivo(Set<Object?> yaPuestos) async {
    String? activo;
    await mostrarFormulario(
      context,
      icono: Icons.hub_outlined,
      titulo: 'Infraestructura afectada',
      boton: 'Añadir',
      campos: (_, __) => [
        desplegable(
            'Infraestructura',
            activo,
            {
              null: 'Elige una',
              for (final a in _catalogos.activos)
                if (!yaPuestos.contains(a['id']))
                  a['id'] as String: '${a['codigo']} · ${a['nombre']}',
            },
            (v) => activo = v),
      ],
      enviar: () async {
        if (activo == null) return 'Elige una infraestructura.';
        await _servicio!.vincularActivo(widget.id, activo!, true);
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _seccion(String titulo, List<Widget> hijos, {Widget? accion}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.base),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: const BorderSide(color: AppColors.cardBorder),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.base),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(titulo,
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                  ),
                  if (accion != null) accion,
                ]),
                const SizedBox(height: AppSpacing.sm),
                ...hijos,
              ],
            ),
          ),
        ),
      );

  Widget _dato(String etiqueta, String? valor) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Text.rich(TextSpan(children: [
          TextSpan(
              text: '$etiqueta: ',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          TextSpan(text: valor ?? 'Sin indicar'),
        ])),
      );

  Widget _plazo(String objetivo, Fila? p, bool terminada) {
    final vence = fechaDe(p?['vence_en']), cumplido = fechaDe(p?['cumplido_en']);
    final fuera = vence != null && (cumplido ?? DateTime.now()).isAfter(vence);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        cumplido != null
            ? Icons.check_circle_outline
            : fuera
                ? Icons.error_outline
                : Icons.timer_outlined,
        color: fuera ? AppColors.error : null,
      ),
      title: Text(objetivosSla[objetivo]!),
      subtitle: Text([
        if (p?['minutos'] != null) 'Plazo de ${textoPlazo(p!['minutos'] as int)}',
        if (vence != null) 'hasta el ${fechaHora(vence)}',
        if (cumplido != null)
          'hecho el ${fechaHora(cumplido)}${vence == null ? '' : fuera ? ', fuera de plazo' : ', en plazo'}'
        else if (vence != null)
          textoVencimiento(vence, DateTime.now())
        else if (p?['minutos'] != null)
          'en pausa'
        else
          'Sin plazo',
      ].join(' · ')),
      trailing: cumplido == null && _gestiona && !terminada
          ? TextButton(
              onPressed: () => _anotar(objetivo), child: const Text('Anotar'))
          : null,
    );
  }

  String _suceso(Fila e) {
    final d = e['detalle'] as Map;
    return switch (e['suceso']) {
      'creada' => 'Incidencia creada',
      'estado' =>
        'Pasa de «${estadosIncidencia[d['antes']]}» a «${estadosIncidencia[d['despues']]}»${d['motivo'] == null ? '' : ': ${d['motivo']}'}',
      'objetivo' =>
        '${objetivosSla[d['objetivo']]}, hecho el ${fechaHora(fechaDe(d['momento'])!)}',
      'aviso' =>
        'Aviso enviado por el plazo «${objetivosSla[d['objetivo']]}», que vence el ${fechaHora(fechaDe(d['vence_en'])!)}. Personas avisadas: ${d['personas']}',
      _ => () {
          final campos = {
            for (final c in d.keys)
              if (_camposHistorial[c] != null) _camposHistorial[c]!
          };
          return 'Cambios en ${campos.isEmpty ? 'la ficha' : campos.join(', ')}';
        }(),
    };
  }

  Widget _ficha(Fila i) {
    final estado = i['estado'] as String;
    final terminada = estado == 'cerrada' || estado == 'anulada';
    final plazos = {
      for (final p in hijas(i, 'incidencia_plazos')) p['objetivo']: p
    };
    final activos = {
      for (final a in hijas(i, 'incidencia_activos')) a['activo_id']
    };
    final ordenes = hijas(i, 'work_orders');
    final eventos = hijas(i, 'incidencia_eventos')
      ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
    final pausa = hijas(i, 'incidencia_pausas')
        .where((p) => p['hasta'] == null)
        .firstOrNull;
    final ticket = i['tickets'] as Fila?;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.base),
      children: [
        _seccion('${i['titulo']}', [
          Text([
            estadosIncidencia[estado],
            'Prioridad ${WorkOrderPriority.fromWire(i['prioridad'] as String?).label.toLowerCase()}',
            'Inicio: ${fechaHora(fechaDe(i['inicio_en'])!)}',
          ].join(' · ')),
          if (pausa != null)
            Text(
                'En pausa desde el ${fechaHora(fechaDe(pausa['desde'])!)}: ${pausa['motivo']}'),
          const SizedBox(height: AppSpacing.sm),
          if (_gestiona)
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (n, c)
                  in (cambiosIncidencia[estado] ?? const <String, String>{})
                      .entries
                      .indexed)
                n == 0
                    ? FilledButton(
                        onPressed: () => _cambiarEstado(c.key, c.value),
                        child: Text(c.value))
                    : OutlinedButton(
                        onPressed: () => _cambiarEstado(c.key, c.value),
                        child: Text(c.value)),
            ]),
        ]),
        _seccion('Plazos', [
          if (i['sla_estado'] != 'ok') ...[
            Text(avisosSla[i['sla_estado']] ?? 'Sin plazo aplicado.'),
            if (_gestiona && !terminada)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: () => _aplicar(
                        () => _servicio!.aplicarSla(widget.id),
                        'aplicar el plazo'),
                    child: const Text('Volver a buscar el plazo')),
              ),
          ],
          for (final o in objetivosSla.keys) _plazo(o, plazos[o], terminada),
        ]),
        _seccion(
            'Órdenes de trabajo',
            [
              if (ordenes.isEmpty)
                const Text('Todavía no hay órdenes de trabajo.'),
              for (final o in ordenes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.assignment_outlined),
                  title: Text('${o['number']} · ${o['title']}'),
                  subtitle: Text([
                    WorkOrderStatus.fromWire(o['status'] as String?).label,
                    _catalogos.personas[o['assigned_to']] ?? 'Sin asignar',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/work-orders/${o['id']}'),
                ),
            ],
            accion: _gestiona && !terminada
                ? TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Orden'),
                    onPressed: () => editarOrden(context,
                        empresa: _servicio!.empresa,
                        catalogos: _catalogos,
                        incidencia: i,
                        luego: _cargar))
                : null),
        _seccion(
            'Infraestructura afectada',
            [
              if (activos.isEmpty) const Text('Sin indicar.'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in _catalogos.activos)
                  if (activos.contains(a['id']))
                    InputChip(
                      label: Text('${a['codigo']} · ${a['nombre']}'),
                      deleteButtonTooltipMessage: 'Quitar',
                      onDeleted: _gestiona && !terminada
                          ? () => _aplicar(
                              () => _servicio!.vincularActivo(
                                  widget.id, a['id'] as String, false),
                              'quitar la infraestructura')
                          : null,
                    ),
              ]),
            ],
            accion: _gestiona && !terminada
                ? TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Añadir'),
                    onPressed: () => _anadirActivo(activos))
                : null),
        _seccion(
            'Datos',
            [
              _dato('Zona', nombreDe(_catalogos.zonas, i['zona_id'])),
              _dato('Infraestructura', nombreDe(_catalogos.tipos, i['tipo_id'])),
              _dato('Proyecto', _catalogos.proyectos[i['project_id']]),
              _dato('Responsable', _catalogos.personas[i['responsable_id']]),
              if (ticket != null)
                _dato('Ticket',
                    '${ticket['origen']} · ${ticket['id_externo'] ?? 'sin identificador'}'),
              _dato('Afectación', i['afectacion'] as String?),
              _dato('Descripción', i['descripcion'] as String?),
              _dato('Realidad observada', i['realidad_observada'] as String?),
            ],
            accion: _gestiona
                ? TextButton(
                    onPressed: () => editarIncidencia(context,
                        servicio: _servicio!,
                        catalogos: _catalogos,
                        incidencia: i,
                        luego: (_) => _cargar()),
                    child: const Text('Editar'))
                : null),
        HistorialComunicaciones(
            key: ValueKey(widget.id), tipo: 'incidencia', entidad: widget.id),
        _seccion('Historial', [
          for (final e in eventos)
            _dato(fechaHora(fechaDe(e['momento'])!),
                '${_suceso(e)}${e['autor_id'] == null ? '' : ' (${_catalogos.personas[e['autor_id']] ?? 'persona no disponible'})'}'),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sin empresa, sin permiso, error con reintento o cargando: igual que en el resto de pantallas.
    final cuerpo = cuerpoCargado(
        hayEmpresa: _servicio != null,
        error: _error,
        cargado: _cargada,
        accion: 'cargar la incidencia',
        reintentar: _cargar,
        cuerpo: () => _i == null
            ? const Center(
                child: Text('Esta incidencia no existe o no tienes acceso a ella.'))
            : _ficha(_i!));
    return Scaffold(
      appBar: AppBar(
        title:
            TituloPantalla(_i == null ? 'Incidencia' : 'Incidencia ${_i!['numero']}'),
        actions: [
          // En estrecho solo el icono: con el texto, «Incidencia» se partía.
          if (_informa && _i != null && MediaQuery.sizeOf(context).width < 360)
            IconButton(
                tooltip: _redactando ? 'Redactando…' : 'Redactar informe',
                icon: const Icon(Icons.auto_awesome_outlined),
                onPressed: _redactando ? null : _redactar)
          else if (_informa && _i != null)
            TextButton.icon(
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(_redactando ? 'Redactando…' : 'Redactar informe'),
                onPressed: _redactando ? null : _redactar),
          IconButton(
              tooltip: 'Actualizar',
              icon: const Icon(Icons.refresh),
              onPressed: _servicio == null ? null : _cargar),
        ],
      ),
      body: cuerpo,
    );
  }
}
