import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/conocimiento_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';

/// Qué se sabe de las pruebas de unas instrucciones antes de publicarlas.
String avisoPrueba(Fila? borrador, Fila? prueba, Map<String?, String> personas) {
  if (prueba == null) {
    return borrador == null
        ? 'Los casos no se han ejecutado con lo que está en uso.'
        : 'Este borrador no se ha probado.';
  }
  return [
    'Última prueba: ${prueba['aciertos']} de ${prueba['total']} correctos',
    fechaHora(fechaDe(prueba['created_at'])!),
    personas[prueba['autor_id']],
    if (borrador != null && borrador['texto'] != prueba['texto'])
      'El texto ha cambiado después: vuelve a probarlo',
  ].nonNulls.join(' · ');
}

/// Instrucciones del agente: generales y por infraestructura, con revisión, historial y pruebas.
class Instrucciones extends StatefulWidget {
  const Instrucciones({
    super.key,
    required this.servicio,
    required this.catalogos,
    required this.versiones,
  });

  final ConocimientoService servicio;
  final Catalogos catalogos;
  final List<Fila> versiones;

  @override
  State<Instrucciones> createState() => _InstruccionesState();
}

class _InstruccionesState extends State<Instrucciones>
    with AutomaticKeepAliveClientMixin {
  late final bool _edita, _publica;
  Object? _error;
  List<Fila>? _todas;
  List<Fila> _casos = const [], _pruebas = const [];
  String _reglas = '';
  String? _perfil;
  bool _probando = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final p = context.read<AuthProvider>().effectivePermissions;
    _edita = p.hasModuleAccess('agent_prompt', 'write');
    _publica = p.hasModuleAccess('agent_prompt_review', 'write');
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final s = widget.servicio;
      final (i, c, h, p) = await (
        s.instrucciones(),
        s.casos(),
        s.pruebas(),
        s.preparar('reglas', null, null, null),
      ).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _todas = i;
        _casos = c;
        _pruebas = h;
        _reglas = p['reglas'] as String;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _hacer(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: _cargar);

  Future<void> _editar(Fila? borrador, Fila? base) async {
    final texto = TextEditingController(
        text: (borrador ?? base)?['texto'] as String?);
    final nota = TextEditingController(text: borrador?['nota'] as String?);
    await mostrarFormulario(
      context,
      icono: Icons.tune,
      titulo: _perfil == null
          ? 'Instrucciones generales'
          : 'Instrucciones de ${nombreDe(widget.catalogos.tipos, _perfil)}',
      boton: 'Guardar borrador',
      campos: (_, __) => [
        StackedField(
            label: 'Instrucciones',
            child: TextField(
                controller: texto, minLines: 10, maxLines: 24, maxLength: 20000)),
        StackedField(
            label: 'Qué cambia', child: TextField(controller: nota)),
      ],
      enviar: () async {
        if (texto.text.trim().isEmpty) return 'Escribe las instrucciones.';
        await widget.servicio.guardarInstrucciones(
            _perfil, texto.text.trim(), oNulo(nota), borrador?['updated_at']);
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _comparar(Fila antes, Fila ahora) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Versión ${antes['numero']} → ${ahora['numero']}'),
          content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
              child: SelectionArea(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (signo, linea) in diferencias(
                          antes['texto'] as String, ahora['texto'] as String))
                        Container(
                          color: switch (signo) {
                            1 => AppColors.success.withValues(alpha: .15),
                            -1 => AppColors.error.withValues(alpha: .12),
                            _ => null,
                          },
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          child: Text(
                              '${switch (signo) { 1 => '+', -1 => '−', _ => ' ' }} $linea'),
                        ),
                    ]),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
          ],
        ),
      );

  Future<void> _nuevoCaso() async {
    final pregunta = TextEditingController();
    String? zona, tipo, serie;
    final opciones = <String?, String>{
      null: 'Nada: no debe haber fuentes',
      for (final s in porSeries(widget.versiones))
        s.first['serie'] as String: s.first['titulo'] as String,
    };
    await mostrarFormulario(
      context,
      icono: Icons.science_outlined,
      titulo: 'Caso de prueba',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        StackedField(
            label: 'Pregunta',
            child: TextField(controller: pregunta, maxLines: 3)),
        desplegable('Zona', zona,
            opcionesArbol(widget.catalogos.zonas, 'Cualquiera'),
            (v) => refrescar(() => zona = v)),
        desplegable('Infraestructura', tipo,
            opcionesArbol(widget.catalogos.tipos, 'Cualquiera'),
            (v) => refrescar(() => tipo = v)),
        desplegable('Debe encontrar', serie, opciones,
            (v) => refrescar(() => serie = v)),
      ],
      enviar: () async {
        if (pregunta.text.trim().isEmpty) return 'Escribe la pregunta.';
        await widget.servicio.crearCaso({
          'pregunta': pregunta.text.trim(),
          'zona_id': zona,
          'tipo_id': tipo,
          'serie': serie,
        });
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _probar(String? prueba) async {
    setState(() => _probando = true);
    await _hacer(() => widget.servicio.probar(prueba), 'ejecutar los casos');
    if (mounted) setState(() => _probando = false);
  }

  Widget _caso(Fila c, Fila? prueba) {
    final r = prueba == null
        ? null
        : hijas(prueba, 'resultados')
            .where((x) => x['caso'] == c['id'])
            .firstOrNull;
    final fuentes = r == null ? const <Fila>[] : hijas(r, 'fuentes');
    final bien = r?['bien'] == true;
    return ExpansionTile(
      leading: Icon(
          r == null
              ? Icons.science_outlined
              : bien
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
          color: r == null
              ? null
              : bien
                  ? AppColors.successDark
                  : AppColors.error),
      title: Text(c['pregunta'] as String),
      subtitle: Text(r == null
          ? 'Sin ejecutar'
          : [
              bien ? 'Encuentra lo esperado' : 'No encuentra lo esperado',
              'Fuentes: ${fuentes.length}',
            ].join(' · ')),
      trailing: _edita
          ? IconButton(
              tooltip: 'Eliminar el caso',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _hacer(
                  () => widget.servicio.borrarCaso(c['id'] as String),
                  'eliminar el caso'))
          : null,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r != null) ...[
          const Text('Instrucciones que se aplicarían:'),
          for (final i in hijas(r, 'instrucciones'))
            Text(
                '· ${i['tipo_id'] == null ? 'Generales' : nombreDe(widget.catalogos.tipos, i['tipo_id'])}, versión ${i['numero']}'),
          const SizedBox(height: 8),
          const Text('Fuentes que se adjuntarían:'),
          for (final f in fuentes) Text('· ${cita(f)}'),
        ],
      ],
    );
  }

  Widget _contenido() {
    final versiones = _todas!.where((i) => i['tipo_id'] == _perfil).toList();
    final activa =
        versiones.where((v) => v['estado'] == 'publicada').firstOrNull;
    final enCurso = versiones
        .where((v) => const {'borrador', 'revision'}.contains(v['estado']))
        .firstOrNull;
    // Con un borrador se muestran sus pruebas; sin él, las de lo que está en uso.
    final pruebas = _pruebas
        .where((p) => enCurso == null
            ? p['instruccion_id'] == null ||
                (activa != null && p['instruccion_id'] == activa['id'])
            : p['instruccion_id'] == enCurso['id'])
        .toList();
    final prueba = pruebas.firstOrNull;
    final anteriores = pruebas.skip(1);
    final titulos = Theme.of(context).textTheme.titleMedium;
    Widget titulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Semantics(header: true, child: Text(t, style: titulos)));
    final s = widget.servicio;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        const Text(
            'El agente está desactivado: aquí se preparan sus instrucciones y se comprueba qué fuentes usaría.'),
        const SizedBox(height: 16),
        SizedBox(
            width: 320,
            child: desplegable(
                'Perfil',
                _perfil,
                opcionesArbol(widget.catalogos.tipos, 'General'),
                (v) => setState(() => _perfil = v))),
        titulo(enCurso == null
            ? 'En uso'
            : 'Versión ${enCurso['numero']} · ${estadosConocimiento[enCurso['estado']]}'),
        if (enCurso != null || activa != null)
          SelectableText((enCurso ?? activa)!['texto'] as String)
        else
          const Text('Todavía no hay instrucciones para este perfil.'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (_edita && enCurso?['estado'] != 'revision')
            FilledButton.tonal(
                onPressed: () => _editar(enCurso, activa),
                child: Text(enCurso == null ? 'Preparar cambios' : 'Editar')),
          if (enCurso != null && activa != null)
            OutlinedButton(
                onPressed: () => _comparar(activa, enCurso),
                child: const Text('Comparar con la que está en uso')),
          if (_edita && enCurso?['estado'] == 'borrador')
            OutlinedButton(
                onPressed: () => _hacer(
                    () => s.pasarInstrucciones(
                        enCurso!['id'] as String, 'revision'),
                    'enviar a revisión'),
                child: const Text('Enviar a revisión')),
          if (enCurso?['estado'] == 'revision') ...[
            if (_publica)
              FilledButton(
                  onPressed: () => _hacer(
                      () => s.pasarInstrucciones(
                          enCurso!['id'] as String, 'publicada'),
                      'publicar'),
                  child: const Text('Publicar')),
            if (_edita || _publica)
              OutlinedButton(
                  onPressed: () => _hacer(
                      () => s.pasarInstrucciones(
                          enCurso!['id'] as String, 'borrador'),
                      'devolver a borrador'),
                  child: const Text('Devolver a borrador')),
          ],
        ]),
        titulo('Reglas protegidas'),
        const Text(
            'Se aplican siempre y no se cambian desde aquí. Los permisos los decide el servidor, no este texto.'),
        const SizedBox(height: 8),
        SelectableText(_reglas),
        titulo('Pruebas'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (_edita)
            OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Añadir caso'),
                onPressed: _nuevoCaso),
          if (_casos.isNotEmpty)
            FilledButton.tonal(
                onPressed: _probando || !(_edita || _publica)
                    ? null
                    : () => _probar(enCurso?['id'] as String?),
                child: Text(_probando ? 'Ejecutando…' : 'Ejecutar los casos')),
        ]),
        const SizedBox(height: 8),
        Text(avisoPrueba(enCurso, prueba, widget.catalogos.personas)),
        for (final c in _casos) _caso(c, prueba),
        if (anteriores.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Pruebas anteriores'),
            children: [
              for (final p in anteriores)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${p['aciertos']} de ${p['total']} correctos'),
                  subtitle: Text([
                    fechaHora(fechaDe(p['created_at'])!),
                    widget.catalogos.personas[p['autor_id']],
                  ].nonNulls.join(' · ')),
                ),
            ],
          ),
        titulo('Historial'),
        if (versiones.isEmpty) const Text('Sin versiones.'),
        for (final v in versiones)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                'Versión ${v['numero']} · ${estadosConocimiento[v['estado']]}'),
            subtitle: Text([
              fechaHora(fechaDe(v['publicado_en'] ?? v['updated_at'])!),
              widget.catalogos.personas[v['publicado_por'] ?? v['autor_id']],
              v['nota'],
            ].nonNulls.join(' · ')),
            trailing: v['estado'] == 'sustituida' && activa != null
                ? Wrap(children: [
                    TextButton(
                        onPressed: () => _comparar(v, activa),
                        child: const Text('Comparar')),
                    if (_publica)
                      TextButton(
                          onPressed: () => _hacer(
                              () => s.pasarInstrucciones(
                                  v['id'] as String, 'publicada'),
                              'volver a esta versión'),
                          child: const Text('Volver a esta')),
                  ])
                : null,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return cuerpoCargado(
        hayEmpresa: true,
        error: _error,
        cargado: _todas != null,
        accion: 'cargar las instrucciones',
        reintentar: _cargar,
        cuerpo: _contenido);
  }
}
