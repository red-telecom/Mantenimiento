import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/partida_service.dart';
import '../../services/supabase/revision_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';
import 'ficha_formulario.dart';
import 'material_orden.dart';
import 'partidas_orden.dart';

/// Cola de revisión de oficina y, con [orden], la revisión de una (MR-034).
class RevisionScreen extends StatefulWidget {
  const RevisionScreen({super.key, this.orden});

  final String? orden;

  @override
  State<RevisionScreen> createState() => _RevisionScreenState();
}

class _RevisionScreenState extends State<RevisionScreen> {
  RevisionService? _servicio;
  Object? _error;
  bool _cargada = false, _gestiona = false;
  String _estado = 'pendiente';
  Map<String, Object?>? _memoria;
  List<Fila> _cola = const [];
  Fila? _o;
  late Catalogos _catalogos;

  /// Marca de la revisión cuyas partidas ya se han mostrado.
  Object? _partidasVistas;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = RevisionService(empresa);
      _memoria = memoriaDeLista('revision',
          context.read<AuthProvider>().appUser?.id, empresa);
      _estado = _memoria!['estado'] as String? ?? _estado;
      _cargar();
    }
  }

  Future<void> _cargar() async {
    final s = _servicio!;
    final orden = widget.orden;
    try {
      if (orden == null) {
        final estado = _estado;
        final cola = await s.cola(estado);
        // Si mientras tanto se ha elegido otro estado, esta respuesta ya no vale.
        if (!mounted || estado != _estado) return;
        setState(() => _cola = cola);
      } else {
        final (g, o, c) = await (
          IncidenciaService(s.empresa).gestiona(),
          s.orden(orden),
          IncidenciaService(s.empresa).catalogos(),
        ).wait;
        if (!mounted) return;
        setState(() {
          _gestiona = g;
          _o = o;
          _catalogos = c;
        });
      }
      setState(() {
        _error = null;
        _cargada = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Widget _titulo(String texto) => Padding(
        padding:
            const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.sm),
        child: Semantics(
            header: true,
            child: Text(texto, style: Theme.of(context).textTheme.titleMedium)),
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

  String _quienCuando(Fila h) => [
        fechaHora(fechaDe(h['momento'])!),
        if (_catalogos.personas[h['autor_id']] != null)
          _catalogos.personas[h['autor_id']]!,
      ].join(' · ');

  // Cola ----------------------------------------------------------------------

  Widget _lista() => listaConAcciones(
          _cola,
          (r) {
            final o = r['work_orders'] as Map;
            return ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: Text('${o['number']} · ${o['title']}'),
              subtitle: Text([
                estadosRevision[r['estado']]!,
                'desde el ${fechaHora(fechaDe(r['actualizada_en'])!)}',
                if (r['motivo'] != null) r['motivo'] as String,
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  context.go('/work-orders/review/${r['work_order_id']}'),
            );
          },
          'No hay órdenes en este estado.',
          [
            for (final e in estadosRevision.entries)
              ChoiceChip(
                  label: Text(e.value),
                  selected: _estado == e.key,
                  onSelected: (_) {
                    setState(() {
                      _estado = e.key;
                      _memoria?['estado'] = e.key;
                      _cargada = false;
                    });
                    _cargar();
                  }),
          ]);

  // Revisión de una orden -------------------------------------------------------

  Future<void> _aprobar() async {
    final visto = revisionDe(_o!)!['actualizada_en'] as String;
    final seguro = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Aprobar la orden'),
        content: const Text(
            'El parte queda cerrado. Para cambiarlo habrá que reabrir la revisión con un motivo.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Volver')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Aprobar')),
        ],
      ),
    );
    if (seguro != true || !mounted) return;
    final aprobada = await aplicarCambio(
        context,
        () => _servicio!.aprobar(widget.orden!, visto),
        'aprobar la orden',
        luego: _cargar);
    if (!aprobada && mounted) await _cargar(); // se enseña lo que hay ahora
  }

  Future<void> _devolver(List<Fila> fichas) async {
    final entregadas = {
      for (final f in fichas)
        if (f['estado'] == 'entregada')
          f['id'] as String: f['nombre'] as String
    };
    final elegidas = <String>{if (entregadas.length == 1) entregadas.keys.first};
    final motivo = TextEditingController();
    await mostrarFormulario(
      context,
      icono: Icons.undo,
      titulo: 'Devolver para corregir',
      boton: 'Devolver',
      campos: (_, refrescar) => [
        const Text('Qué hay que corregir'),
        elegirVarias(entregadas, elegidas, refrescar),
        StackedField(
            label: 'Motivo',
            child: TextField(controller: motivo, maxLines: 3)),
      ],
      enviar: () async {
        if (elegidas.isEmpty) return 'Elige qué hay que corregir.';
        if (oNulo(motivo) == null) return 'Indica el motivo.';
        await _servicio!
            .devolver(widget.orden!, elegidas, motivo.text.trim());
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _reabrir() async {
    final motivo = await pedirTexto(context, 'Reabrir la revisión', 'Motivo',
        boton: 'Reabrir');
    if (motivo == null || !mounted) return;
    await aplicarCambio(context,
        () => _servicio!.reabrir(widget.orden!, motivo), 'reabrir la revisión',
        luego: _cargar);
  }

  List<Widget> _ficha(Fila f, bool corregible) {
    final campos = (f['campos'] as List).cast<Map>();
    final historial = hijas(f, 'orden_ficha_historial')
      ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
    String respuestas(Map r) => campos
        .map((c) => '${c['texto']}: ${textoRespuesta(c, r[c['clave']])}')
        .join('\n');
    return [
      Text(
          [
            f['nombre'],
            if (f['uso'] == 'parte') 'Parte de ejecución',
            'versión ${f['version']} de la plantilla',
            f['estado'] == 'entregada' ? 'Entregada' : 'Sin entregar',
          ].join(' · '),
          style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: AppSpacing.xs),
      for (final c in campos)
        _dato(c['texto'] as String,
            textoRespuesta(c, (f['respuestas'] as Map)[c['clave']])),
      if (corregible)
        OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Corregir'),
            onPressed: () => rellenarFicha(context, f,
                corrige: true,
                guardar: (datos) =>
                    _servicio!.corregir(f['id'] as String, datos),
                foto: (b) => FichaService()
                    .subirFoto(_servicio!.empresa, widget.orden!, b),
                luego: _cargar)),
      if (historial.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          expandedAlignment: Alignment.centerLeft,
          title: const Text('Versiones anteriores y cambios'),
          children: [
            for (final h in historial)
              _dato(
                  [
                    _quienCuando(h),
                    h['accion'],
                    if (h['motivo'] != null) h['motivo'],
                  ].join(' · '),
                  '\n${respuestas(h['respuestas'] as Map)}'),
          ],
        ),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  Widget _detalle(Fila o) {
    final revision = revisionDe(o);
    final estado = revision?['estado'] as String?;
    final incidencia = o['incidencias'] as Map?;
    final ticket = incidencia?['tickets'] as Map?;
    final versiones = [...?(ticket?['ticket_versiones'] as List?)?.cast<Fila>()]
      ..sort((a, b) => (b['numero'] as int).compareTo(a['numero'] as int));
    final fichas = hijas(o, 'orden_fichas')
      ..sort((a, b) => (a['uso'] == b['uso'])
          ? (a['nombre'] as String).compareTo(b['nombre'] as String)
          : a['uso'] == 'parte'
              ? -1
              : 1);
    final notas = hijas(o, 'orden_notas');
    final historial = hijas(o, 'orden_revision_historial')
      ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
    final diferencias = diferenciasDeRevision(o);
    final permisos = context.watch<AuthProvider>().effectivePermissions;
    final marca = revision?['actualizada_en'];
    // Quien puede ver las partidas no aprueba sin que se le hayan mostrado.
    final faltanPartidas =
        permisos.hasModuleAccess('budget', 'read') && _partidasVistas != marca;

    return ListView(
      // Espacio para no quedar debajo del botón de ayuda.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        Text(o['title'] as String,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xs),
        Text([
          estadosRevision[estado] ??
              'Todavía no está en revisión: la orden no se ha terminado',
          if (revision?['motivo'] != null) revision!['motivo'],
        ].join(' · ')),
        const SizedBox(height: AppSpacing.md),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (_gestiona && estado == 'pendiente') ...[
            FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Aprobar'),
                onPressed: faltanPartidas ? null : _aprobar),
            if (fichas.any((f) => f['estado'] == 'entregada'))
              OutlinedButton.icon(
                  icon: const Icon(Icons.undo),
                  label: const Text('Devolver'),
                  onPressed: () => _devolver(fichas)),
          ],
          if (_gestiona && estado == 'aprobada')
            OutlinedButton.icon(
                icon: const Icon(Icons.lock_open_outlined),
                label: const Text('Reabrir'),
                onPressed: _reabrir),
          TextButton.icon(
              icon: const Icon(Icons.assignment_outlined),
              label: const Text('Ver la orden y sus fotos'),
              onPressed: () => context.go('/work-orders/${o['id']}')),
        ]),
        if (_gestiona && estado == 'pendiente' && faltanPartidas)
          const Text(
              'Para aprobar, revisa antes «Partidas ejecutadas», más abajo.'),
        _titulo('Diferencias y avisos'),
        if (diferencias.isEmpty)
          const Text('No se ha detectado ninguna diferencia.')
        else
          for (final d in diferencias)
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.warning_amber_outlined),
                title: Text(d)),
        _titulo('Lo avisado'),
        if (versiones.isEmpty)
          const Text('La orden no viene de un aviso registrado.')
        else ...[
          _dato('Operador o canal', ticket!['origen'] as String?),
          _dato('Identificador', ticket['id_externo'] as String?),
          _dato('Asunto', versiones.first['asunto'] as String),
          SelectableText(versiones.first['contenido'] as String),
        ],
        if (incidencia != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _dato('Incidencia',
              '${incidencia['numero']} · ${incidencia['titulo']}'),
          _dato('Afectación', incidencia['afectacion'] as String?),
          _dato('Realidad observada',
              incidencia['realidad_observada'] as String?),
        ],
        _titulo('Lo ejecutado'),
        _dato('Trabajo pedido', o['scope_of_work'] as String?),
        if (o['started_at'] != null)
          _dato('Empezada', fechaHora(fechaDe(o['started_at'])!)),
        if (o['completed_at'] != null)
          _dato('Terminada', fechaHora(fechaDe(o['completed_at'])!)),
        for (final f in fichas)
          ..._ficha(f, _gestiona && estado != null && estado != 'aprobada'),
        for (final n in notas)
          _dato(fechaHora(fechaDe(n['momento'])!), n['texto'] as String),
        MaterialOrden(orden: o, catalogos: _catalogos, luego: _cargar),
        if (permisos.hasModuleAccess('budget', 'read'))
          PartidasOrden(
              // Se vuelve a leer cuando la revisión cambia.
              key: ValueKey(marca),
              servicio: PartidaService(_servicio!.empresa),
              orden: o,
              gestiona: _gestiona,
              escribe: permisos.hasModuleAccess('budget', 'write'),
              alMostrar: () => setState(() => _partidasVistas = marca),
              catalogos: _catalogos,
              luego: _cargar),
        _titulo('Historial de la revisión'),
        for (final h in historial)
          _dato(
              _quienCuando(h),
              [
                accionesRevision[h['accion']],
                if (h['motivo'] != null) h['motivo'],
              ].join(' · ')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget cuerpo;
    if (widget.orden != null && _cargada && _o == null && _error == null) {
      cuerpo = const Center(
          child: Text('Esta orden no existe o no tienes acceso a ella.'));
    } else {
      cuerpo = cuerpoCargado(
          hayEmpresa: _servicio != null,
          error: _error,
          cargado: _cargada,
          accion: 'cargar la revisión',
          reintentar: _cargar,
          cuerpo: () => widget.orden == null ? _lista() : _detalle(_o!));
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
            tooltip: 'Volver',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(widget.orden == null
                ? '/work-orders'
                : '/work-orders/review')),
        title: TituloPantalla(widget.orden == null
            ? 'Revisión de oficina'
            : _o == null
                ? 'Revisión'
                : 'Revisión de ${_o!['number']}'),
        actions: [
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
