import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/conocimiento_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';
import 'biblioteca.dart';
import 'historial.dart';
import 'instrucciones.dart';

Future<void> abrirOriginal(
        BuildContext context, ConocimientoService servicio, String id) =>
    aplicarCambio(context, () async {
      if (!await launchUrl(await servicio.original(id),
          mode: LaunchMode.externalApplication)) {
        throw StateError('Sin aplicación para abrirlo');
      }
    }, 'abrir el documento', luego: () async {});

/// Conocimiento técnico: consulta con citas, biblioteca, preguntas sin respuesta e instrucciones del agente.
class ConocimientoScreen extends StatefulWidget {
  const ConocimientoScreen({super.key});

  @override
  State<ConocimientoScreen> createState() => _ConocimientoScreenState();
}

class _ConocimientoScreenState extends State<ConocimientoScreen> {
  ConocimientoService? _servicio;
  late Catalogos _catalogos;
  Object? _error;
  List<Fila>? _versiones;
  List<Fila> _sinRespuesta = const [];
  late final bool _escribe, _revisa, _instrucciones;

  @override
  void initState() {
    super.initState();
    final acceso = context.read<AuthProvider>();
    final permisos = acceso.effectivePermissions;
    _escribe = permisos.hasModuleAccess('knowledge', 'write');
    _revisa = permisos.hasModuleAccess('knowledge_review', 'write');
    _instrucciones = permisos.hasModuleAccess('agent_prompt', 'read');
    final empresa = acceso.appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = ConocimientoService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final s = _servicio!;
      final (c, v, q) = await (
        IncidenciaService(s.empresa).catalogos(),
        s.versiones(),
        _escribe ? s.sinRespuesta() : Future.value(<Fila>[]),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _catalogos = c;
        _versiones = v;
        _sinRespuesta = q;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Widget _pendientes() => listaConAcciones(
      _sinRespuesta,
      (q) => ListTile(
            leading: Icon(
                q['util'] == false ? Icons.thumb_down_outlined : Icons.help_outline),
            title: Text(q['pregunta'] as String),
            subtitle: Text([
              fechaHora(fechaDe(q['created_at'])!),
              q['util'] == false ? 'No sirvió' : 'Sin fuentes',
              if (q['zona_id'] != null)
                nombreDe(_catalogos.zonas, q['zona_id']),
              if (q['tipo_id'] != null)
                nombreDe(_catalogos.tipos, q['tipo_id']),
              if (q['comentario'] != null) q['comentario'],
            ].join(' · ')),
            trailing: TextButton(
                onPressed: () => aplicarCambio(
                    context,
                    () => _servicio!.aPregunta(q['id'] as String),
                    'crear el borrador',
                    luego: _cargar),
                child: const Text('Responder')),
          ),
      'No hay preguntas pendientes de respuesta.',
      const []);

  @override
  Widget build(BuildContext context) {
    final pestanas = {
      'Consultar': () => _Consulta(servicio: _servicio!, catalogos: _catalogos),
      'Biblioteca': () => Biblioteca(
          servicio: _servicio!,
          catalogos: _catalogos,
          versiones: _versiones!,
          escribe: _escribe,
          revisa: _revisa,
          luego: _cargar),
      if (_escribe) 'Sin respuesta (${_sinRespuesta.length})': _pendientes,
      _escribe ? 'Historial' : 'Mis consultas': () => Historial(
          servicio: _servicio!,
          catalogos: _catalogos,
          versiones: _versiones!,
          todas: _escribe,
          instrucciones: _instrucciones),
      if (_instrucciones)
        'Instrucciones': () => Instrucciones(
            servicio: _servicio!,
            catalogos: _catalogos,
            versiones: _versiones!),
    };
    return DefaultTabController(
      length: pestanas.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ingeniería'),
          actions: [
            IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _servicio == null ? null : _cargar),
          ],
          bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final p in pestanas.keys) Tab(text: p)]),
        ),
        body: cuerpoCargado(
          hayEmpresa: _servicio != null,
          error: _error,
          cargado: _versiones != null,
          accion: 'cargar el conocimiento',
          reintentar: _cargar,
          cuerpo: () => TabBarView(
              children: [for (final p in pestanas.values) p()]),
        ),
      ),
    );
  }
}

class _Consulta extends StatefulWidget {
  const _Consulta({required this.servicio, required this.catalogos});

  final ConocimientoService servicio;
  final Catalogos catalogos;

  @override
  State<_Consulta> createState() => _ConsultaState();
}

class _ConsultaState extends State<_Consulta>
    with AutomaticKeepAliveClientMixin {
  final _pregunta = TextEditingController();
  String? _zona, _tipo;
  bool _ocupado = false, _valorada = false;
  Fila? _respuesta;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _pregunta.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    final texto = _pregunta.text.trim();
    if (texto.isEmpty || _ocupado) return;
    setState(() => _ocupado = true);
    await aplicarCambio(context, () async {
      final r = await widget.servicio.consultar(texto, _zona, _tipo);
      _respuesta = r;
      _valorada = false;
    }, 'consultar', luego: () async {});
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _valorar(bool util) async {
    String? comentario;
    if (!util) {
      comentario = await pedirTexto(context, '¿Qué falta?', 'Comentario',
          boton: 'Enviar');
      if (comentario == null || !mounted) return;
    }
    await aplicarCambio(
        context,
        () => widget.servicio
            .valorar(_respuesta!['id'] as String, util, comentario),
        'enviar la valoración', luego: () async {
      if (mounted) setState(() => _valorada = true);
    });
  }

  Widget _fuente(int n, Fila f) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.base),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('[$n] ${cita(f)}',
                style: Theme.of(context).textTheme.titleSmall),
            Text([
              f['clase'] == 'pregunta' ? 'Pregunta frecuente' : 'Documento',
              if (f['global'] == true) 'Válido para toda la red',
              if (f['zona_id'] != null)
                nombreDe(widget.catalogos.zonas, f['zona_id']),
              if (f['tipo_id'] != null)
                nombreDe(widget.catalogos.tipos, f['tipo_id']),
              if (f['vigente_hasta'] != null)
                'Vigente hasta el ${fechaCorta(DateTime.parse(f['vigente_hasta'] as String))}',
            ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            SelectableText(f['texto'] as String),
            if (f['clase'] == 'documento')
              TextButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Abrir el original'),
                  onPressed: () => abrirOriginal(context, widget.servicio,
                      f['conocimiento_id'] as String)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final fuentes = _respuesta == null ? const <Fila>[] : hijas(_respuesta!, 'fuentes');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StackedField(
                    label: 'Pregunta técnica',
                    child: TextField(
                        controller: _pregunta,
                        maxLength: 2000,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _consultar())),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  SizedBox(
                      width: 260,
                      child: desplegable(
                          'Zona',
                          _zona,
                          opcionesArbol(widget.catalogos.zonas, 'Cualquiera'),
                          (v) => setState(() => _zona = v))),
                  SizedBox(
                      width: 260,
                      child: desplegable(
                          'Infraestructura',
                          _tipo,
                          opcionesArbol(widget.catalogos.tipos, 'Cualquiera'),
                          (v) => setState(() => _tipo = v))),
                ]),
                const SizedBox(height: 12),
                FilledButton.icon(
                    icon: const Icon(Icons.search),
                    label: Text(_ocupado ? 'Buscando…' : 'Buscar en las fuentes'),
                    onPressed: _ocupado ? null : _consultar),
                const SizedBox(height: 8),
                Text(
                    'Muestra los fragmentos publicados y vigentes que tratan la pregunta. Las respuestas redactadas por IA están desactivadas.',
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 16),
                if (_respuesta != null && fuentes.isEmpty)
                  const Text(
                      'No hay ninguna fuente publicada que trate esto. La pregunta queda apuntada para ingeniería.'),
                if ({for (final f in fuentes) f['zona_id']}.length > 1 &&
                    _zona == null)
                  const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                          'Hay fuentes de zonas distintas. Elige la zona para ver solo las que valen en ella.')),
                for (final (i, f) in fuentes.indexed) _fuente(i + 1, f),
                if (fuentes.isNotEmpty)
                  _valorada
                      ? const Text('Gracias por la valoración.')
                      : Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                              const Text('¿Te ha servido?'),
                              TextButton(
                                  onPressed: () => _valorar(true),
                                  child: const Text('Sí')),
                              TextButton(
                                  onPressed: () => _valorar(false),
                                  child: const Text('No')),
                            ]),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
