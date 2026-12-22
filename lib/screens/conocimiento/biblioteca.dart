import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/supabase/conocimiento_service.dart';
import '../../services/supabase/ia_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';
import 'conocimiento_screen.dart';
import 'respuesta.dart';

/// Los escaneados los lee una tarea del servidor; si no puede, deja escrito el motivo.
String? _lectura(Fila v) => switch (v['extraccion']) {
      'pendiente' => 'Falta leer el texto',
      'sin_texto' when v['extraccion_error'] == null =>
        'Escaneado: se está reconociendo el texto',
      'sin_texto' => 'Escaneado sin texto legible',
      'error' => 'No se ha podido leer',
      _ => null,
    };

/// Documentos y preguntas frecuentes, con sus versiones.
class Biblioteca extends StatefulWidget {
  const Biblioteca({
    super.key,
    required this.servicio,
    required this.catalogos,
    required this.versiones,
    required this.analiza,
    required this.escribe,
    required this.revisa,
    required this.luego,
  });

  final ConocimientoService servicio;
  final Catalogos catalogos;
  final List<Fila> versiones;
  final bool analiza, escribe, revisa;
  final Future<void> Function() luego;

  @override
  State<Biblioteca> createState() => _BibliotecaState();
}

class _BibliotecaState extends State<Biblioteca>
    with AutomaticKeepAliveClientMixin {
  String _texto = '';
  String? _clase, _estado, _zona, _tipo, _vigencia;

  @override
  bool get wantKeepAlive => true;

  Future<void> _hacer(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: widget.luego);

  Future<void> _editar({Fila? version, required bool documento}) async {
    PlatformFile? fichero;
    if (documento && version == null) {
      fichero = await _elegir();
      if (fichero == null || !mounted) return;
    }
    TextEditingController campo(String clave) =>
        TextEditingController(text: version?[clave] as String?);
    final titulo = TextEditingController(
        text: version?['titulo'] as String? ??
            fichero?.name.replaceFirst(RegExp(r'\.\w+$'), ''));
    final respuesta = campo('respuesta'),
        referencias = campo('referencias'),
        tecnologia = campo('tecnologia'),
        fabricante = campo('fabricante'),
        fuente = campo('fuente');
    final variantes = TextEditingController(
        text: (version?['variantes'] as List?)?.join('\n'));
    final etiquetas = TextEditingController(
        text: (version?['etiquetas'] as List?)?.join(', '));
    var global = version?['global'] as bool? ?? false;
    var restringido = version?['restringido'] as bool? ?? false;
    var zona = version?['zona_id'] as String?;
    var tipo = version?['tipo_id'] as String?;
    var responsable = version?['responsable_id'] as String?;
    DateTime? fecha(String clave) => version?[clave] == null
        ? null
        : DateTime.parse(version![clave] as String);
    var desde = fecha('vigente_desde'), hasta = fecha('vigente_hasta');
    Widget linea(String etiqueta, TextEditingController c, {int lineas = 1}) =>
        StackedField(
            label: etiqueta,
            child: TextField(
                controller: c, minLines: lineas, maxLines: lineas == 1 ? 1 : 12));
    Widget vigencia(BuildContext c, String etiqueta, DateTime? valor,
            ValueChanged<DateTime?> cambia) =>
        Row(children: [
          Expanded(
            child: StackedField(
              label: etiqueta,
              child: OutlinedButton.icon(
                  icon: const Icon(Icons.event_outlined),
                  label: Text(valor == null ? 'Sin límite' : fechaCorta(valor)),
                  onPressed: () async {
                    final f = await pedirFecha(c, valor ?? DateTime.now());
                    if (f != null) cambia(f);
                  }),
            ),
          ),
          if (valor != null)
            IconButton(
                tooltip: 'Quitar la fecha',
                icon: const Icon(Icons.close),
                onPressed: () => cambia(null)),
        ]);

    await mostrarFormulario(
      context,
      icono: documento ? Icons.description_outlined : Icons.quiz_outlined,
      titulo: documento ? 'Documento' : 'Pregunta frecuente',
      boton: 'Guardar borrador',
      campos: (c, refrescar) => [
        if (documento)
          Row(children: [
            Expanded(
                child: Text(fichero?.name ??
                    version?['fichero'] as String? ??
                    'Sin fichero')),
            TextButton(
                onPressed: () async {
                  final f = await _elegir();
                  if (f != null) refrescar(() => fichero = f);
                },
                child: const Text('Cambiar')),
          ]),
        linea(documento ? 'Título' : 'Pregunta', titulo),
        if (!documento) ...[
          linea('Otras formas de preguntarlo, una por línea', variantes,
              lineas: 2),
          linea('Respuesta', respuesta, lineas: 5),
          linea('Referencias', referencias, lineas: 2),
        ],
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vale para toda la red'),
            value: global,
            onChanged: (v) => refrescar(() => global = v)),
        if (!global) ...[
          desplegable(
              'Zona',
              zona,
              opcionesArbol(widget.catalogos.zonas, 'Cualquiera'),
              (v) => refrescar(() => zona = v)),
          desplegable(
              'Infraestructura',
              tipo,
              opcionesArbol(widget.catalogos.tipos, 'Cualquiera'),
              (v) => refrescar(() => tipo = v)),
        ],
        linea('Tecnología', tecnologia),
        linea('Fabricante', fabricante),
        linea('Etiquetas, separadas por comas', etiquetas),
        linea('Procedencia', fuente),
        desplegable('Responsable', responsable,
            {null: 'Sin indicar', ...widget.catalogos.personas}, (v) {
          refrescar(() => responsable = v);
        }),
        vigencia(c, 'Vigente desde', desde, (v) => refrescar(() => desde = v)),
        vigencia(c, 'Vigente hasta', hasta, (v) => refrescar(() => hasta = v)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Solo para ingeniería'),
            subtitle: const Text('No aparece en las consultas de los demás.'),
            value: restringido,
            onChanged: (v) => refrescar(() => restringido = v)),
      ],
      enviar: () async {
        if (titulo.text.trim().isEmpty) {
          return documento ? 'Escribe el título.' : 'Escribe la pregunta.';
        }
        if (hasta != null && desde != null && hasta!.isBefore(desde!)) {
          return 'La vigencia termina antes de empezar.';
        }
        List<String> partes(String t, String separador) => {
              for (final p in t.split(separador))
                if (p.trim().isNotEmpty) p.trim()
            }.toList();
        final datos = <String, dynamic>{
          'titulo': titulo.text.trim(),
          if (!documento) ...{
            'variantes': partes(variantes.text, '\n'),
            'respuesta': oNulo(respuesta),
            'referencias': oNulo(referencias),
          },
          'global': global,
          'zona_id': global ? null : zona,
          'tipo_id': global ? null : tipo,
          'tecnologia': oNulo(tecnologia),
          'fabricante': oNulo(fabricante),
          'etiquetas': partes(etiquetas.text, ','),
          'fuente': oNulo(fuente),
          'restringido': restringido,
          'responsable_id': responsable,
          'vigente_desde': desde == null ? null : fechaIso(desde!),
          'vigente_hasta': hasta == null ? null : fechaIso(hasta!),
        };
        final f = fichero;
        if (f != null) {
          await widget.servicio
              .subir(version?['id'] as String?, f.name, f.bytes!, datos);
        } else {
          await widget.servicio.guardar(version?['id'] as String?, datos);
          // El título forma parte de lo que se busca: hay que volver a leer el documento.
          if (documento && datos['titulo'] != version!['titulo']) {
            await widget.servicio.leer(version['id'] as String);
          }
        }
        return null;
      },
      luego: widget.luego,
    );
  }

  Future<PlatformFile?> _elegir() async {
    final f = (await FilePicker.platform.pickFiles(
            withData: true,
            type: FileType.custom,
            allowedExtensions: tiposFichero.keys.toList()))
        ?.files
        .firstOrNull;
    if (f == null) return null;
    final rechazo =
        f.bytes == null ? 'No se ha podido abrir el fichero.' : rechazoFichero(f.name, f.size);
    if (rechazo == null) return f;
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(rechazo)));
    }
    return null;
  }

  Future<void> _conMotivo(Fila v, String estado, String titulo) async {
    final motivo = await pedirTexto(context, titulo, 'Motivo', boton: titulo);
    if (motivo == null || !mounted) return;
    await _hacer(() => widget.servicio.pasar(v['id'] as String, estado, motivo),
        titulo.toLowerCase());
  }

  Future<void> _verLeido(Fila v) => aplicarCambio(context, () async {
        final trozos = await widget.servicio.leido(v['id'] as String);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(v['titulo'] as String),
            content: SizedBox(
              width: 720,
              child: SelectionArea(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: trozos.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (trozos[i]['ubicacion'] != null)
                            Text(trozos[i]['ubicacion'] as String,
                                style: Theme.of(c).textTheme.titleSmall),
                          Text(trozos[i]['texto'] as String),
                        ]),
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Cerrar')),
            ],
          ),
        );
      }, 'abrir el texto leído', luego: () async {});

  /// Pregunta a la IA solo sobre este documento. La consulta queda en el historial.
  Future<void> _preguntar(Fila v) async {
    final pregunta = TextEditingController();
    Fila? consulta, respuesta;
    await mostrarFormulario(
      context,
      icono: Icons.auto_awesome_outlined,
      titulo: v['titulo'] as String,
      boton: 'Preguntar',
      campos: (_, __) => [
        StackedField(
            label: 'Pregunta sobre este documento',
            child: TextField(
                controller: pregunta,
                autofocus: true,
                maxLength: 2000,
                maxLines: 3)),
      ],
      enviar: () async {
        if (oNulo(pregunta) == null) return 'Escribe la pregunta.';
        final q = await widget.servicio
            .consultar(pregunta.text.trim(), null, null, v['id'] as String);
        if (hijas(q, 'fuentes').isEmpty) {
          return 'El documento no trata esa pregunta con esas palabras.';
        }
        respuesta = await IaService(widget.servicio.empresa)
            .responder(q['id'] as String, 'documental');
        consulta = q;
        return null;
      },
      luego: () async {},
    );
    if (respuesta == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(pregunta.text.trim()),
        content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
                child: RespuestaIa(
                    respuesta: respuesta!,
                    fuentes: hijas(consulta!, 'fuentes')))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  List<Widget> _acciones(Fila v, bool enPreparacion) {
    final id = v['id'] as String, estado = v['estado'] as String;
    final documento = v['clase'] == 'documento';
    final s = widget.servicio;
    Widget boton(String texto, VoidCallback accion) =>
        TextButton(onPressed: accion, child: Text(texto));
    return [
      if (documento)
        boton('Abrir el original', () => abrirOriginal(context, s, id)),
      if (documento &&
          widget.analiza &&
          estado == 'publicada' &&
          v['restringido'] != true)
        boton('Preguntar a la IA', () => _preguntar(v)),
      if (documento && v['extraccion'] == 'lista' && (widget.escribe || widget.revisa))
        boton('Ver el texto leído', () => _verLeido(v)),
      if (estado == 'borrador' && widget.escribe) ...[
        boton('Editar', () => _editar(version: v, documento: documento)),
        if (documento && v['extraccion'] != 'lista')
          boton('Leer otra vez', () => _hacer(() => s.leer(id), 'leer el documento')),
        boton('Enviar a revisión',
            () => _hacer(() => s.pasar(id, 'revision'), 'enviar a revisión')),
        boton('Eliminar', () async {
          if (await confirmarBorrado(context, v['titulo'] as String)) {
            await _hacer(() => s.borrar(id), 'eliminar');
          }
        }),
      ],
      if (estado == 'revision' && widget.revisa) ...[
        boton('Publicar',
            () => _hacer(() => s.pasar(id, 'publicada'), 'publicar')),
        boton('Devolver', () => _conMotivo(v, 'borrador', 'Devolver')),
      ],
      if (estado == 'publicada' && widget.revisa)
        boton('Retirar', () => _conMotivo(v, 'retirada', 'Retirar')),
      if (!enPreparacion && estado != 'borrador' && widget.escribe)
        boton(estado == 'publicada' ? 'Corregir' : 'Restaurar como borrador',
            () => _hacer(() => s.nuevaVersion(id), 'crear la versión')),
    ];
  }

  Widget _version(Fila v, bool enPreparacion) {
    String? persona(String clave) => widget.catalogos.personas[v[clave]];
    String? paso(String texto, String quien, String cuando) =>
        v[cuando] == null
            ? null
            : [texto, fechaHora(fechaDe(v[cuando])!), persona(quien)]
                .nonNulls
                .join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Versión ${v['numero']} · ${estadosConocimiento[v['estado']]}',
            style: Theme.of(context).textTheme.titleSmall),
        for (final t in [
          if (v['clase'] == 'documento') v['fichero'] as String?,
          v['extraccion_error'] as String?,
          v['respuesta'] as String?,
          if (v['referencias'] != null) 'Referencias: ${v['referencias']}',
          paso('Creada', 'autor_id', 'created_at'),
          paso('Enviada a revisión', 'enviado_por', 'enviado_en'),
          paso('Publicada', 'publicado_por', 'publicado_en'),
          paso('Retirada', 'retirado_por', 'retirado_en'),
          if (v['motivo'] != null) 'Motivo: ${v['motivo']}',
        ].nonNulls)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(t)),
        Wrap(children: _acciones(v, enPreparacion)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final busca = _texto.toLowerCase();
    final series = [
      for (final s in porSeries(widget.versiones))
        if ((_clase == null || s.first['clase'] == _clase) &&
            (_estado == null || s.any((v) => v['estado'] == _estado)) &&
            (_zona == null || s.first['zona_id'] == _zona) &&
            (_tipo == null || s.first['tipo_id'] == _tipo) &&
            (_vigencia == null ||
                s.any((v) =>
                    avisoVigencia(v, DateTime.now())?.startsWith(_vigencia!) ??
                    false)) &&
            [
              s.first['titulo'],
              s.first['tecnologia'],
              s.first['fabricante'],
              ...s.first['etiquetas'] as List,
            ].nonNulls.any((t) => '$t'.toLowerCase().contains(busca)))
          s
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      children: [
        Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                  width: 260,
                  child: StackedField(
                      label: 'Buscar por título o etiqueta',
                      child: TextField(
                          onChanged: (v) => setState(() => _texto = v)))),
              SizedBox(
                  width: 200,
                  child: desplegable(
                      'Clase',
                      _clase,
                      const {
                        null: 'Todas',
                        'documento': 'Documentos',
                        'pregunta': 'Preguntas'
                      },
                      (v) => setState(() => _clase = v))),
              SizedBox(
                  width: 220,
                  child: desplegable(
                      'Zona',
                      _zona,
                      opcionesArbol(widget.catalogos.zonas, 'Todas'),
                      (v) => setState(() => _zona = v))),
              SizedBox(
                  width: 220,
                  child: desplegable(
                      'Infraestructura',
                      _tipo,
                      opcionesArbol(widget.catalogos.tipos, 'Todas'),
                      (v) => setState(() => _tipo = v))),
              if (widget.escribe || widget.revisa) ...[
                SizedBox(
                    width: 220,
                    child: desplegable(
                        'Vigencia',
                        _vigencia,
                        const {
                          null: 'Todas',
                          'Caduca ': 'Caduca en 30 días',
                          'Caducado': 'Caducados',
                          'Todavía': 'Todavía no vigentes',
                        },
                        (v) => setState(() => _vigencia = v))),
                SizedBox(
                    width: 200,
                    child: desplegable(
                        'Estado',
                        _estado,
                        {null: 'Todos', ...estadosConocimiento},
                        (v) => setState(() => _estado = v))),
              ],
              if (widget.escribe) ...[
                FilledButton.icon(
                    icon: const Icon(Icons.upload_file_outlined),
                    label: const Text('Añadir documento'),
                    onPressed: () => _editar(documento: true)),
                OutlinedButton.icon(
                    icon: const Icon(Icons.quiz_outlined),
                    label: const Text('Añadir pregunta'),
                    onPressed: () => _editar(documento: false)),
              ],
            ]),
        const SizedBox(height: 16),
        if (series.isEmpty) const Text('No hay nada con estos filtros.'),
        for (final s in series)
          Card(
            key: ValueKey(s.first['serie']),
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              leading: Icon(s.first['clase'] == 'documento'
                  ? Icons.description_outlined
                  : Icons.quiz_outlined),
              title: Text(s.first['titulo'] as String),
              subtitle: Text([
                estadosConocimiento[s.first['estado']],
                if (s.first['estado'] != 'publicada' &&
                    s.any((v) => v['estado'] == 'publicada'))
                  'Hay otra versión publicada',
                if (s.first['restringido'] == true) 'Solo ingeniería',
                if (s.first['global'] == true) 'Toda la red',
                if (s.first['zona_id'] != null)
                  nombreDe(widget.catalogos.zonas, s.first['zona_id']),
                if (s.first['tipo_id'] != null)
                  nombreDe(widget.catalogos.tipos, s.first['tipo_id']),
                _lectura(s.first),
                for (final v in s) avisoVigencia(v, DateTime.now()),
              ].nonNulls.join(' · ')),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final v in s)
                  _version(
                      v,
                      s.any((x) => const {'borrador', 'revision'}
                          .contains(x['estado']))),
              ],
            ),
          ),
      ],
    );
  }
}
