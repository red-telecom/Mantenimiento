import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/incidencia_service.dart' show fechaDe, hijas;
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../settings/configuracion_comun.dart';
import 'piezas.dart';
import 'plantillas.dart';

/// Lo escrito y no enviado. Se conserva al cambiar de conversación y no se mezcla la respuesta con la nota.
class _Borrador {
  String texto = '';
  PlatformFile? fichero;
  Fila? subido; // si el mensaje falla, no hay que volver a subirlo
  String id = const Uuid().v4(); // reintentar con el mismo no duplica
  Object? intentado;
}

final _borradores = <String, _Borrador>{};

/// Historial de una conversación y su respuesta. Lleva la conversación en la clave: lo que llegue tarde de otra no se pinta aquí.
class HiloConversacion extends StatefulWidget {
  const HiloConversacion({
    super.key,
    required this.servicio,
    required this.usuario,
    required this.id,
    required this.version,
    required this.alCambiar,
    required this.alSalir,
    this.volver,
    this.verContexto,
  });

  final ComunicacionService servicio;
  final String usuario, id;

  /// Cambia cuando algo de fuera obliga a volver a leer.
  final int version;

  /// Avisa a la lista y al panel de contexto con la ficha recién leída.
  final ValueChanged<Fila> alCambiar;
  final VoidCallback alSalir;
  final VoidCallback? volver, verContexto;

  @override
  State<HiloConversacion> createState() => _HiloConversacionState();
}

class _HiloConversacionState extends State<HiloConversacion> {
  Fila? _ficha;
  List<Fila> _mensajes = const [];
  Object? _error;
  bool _sinRed = false, _hayMas = false, _nota = false, _enviando = false;
  String? _canal;
  Timer? _reloj;
  final _texto = TextEditingController();
  final _foco = FocusNode();
  final _enlaces = <String, Future<String>>{};

  _Borrador get _borrador => _borradores.putIfAbsent(
      '${widget.usuario}|${widget.id}|${_nota ? 'nota' : 'respuesta'}',
      _Borrador.new);

  @override
  void initState() {
    super.initState();
    _texto.text = _borrador.texto;
    _texto.addListener(() => _borrador.texto = _texto.text);
    _cargar();
    // shortcut: se pregunta cada pocos segundos; si hay muchos operadores a la vez, pasar a avisos en directo.
    _reloj = Timer.periodic(const Duration(seconds: 7), (_) {
      final estado = WidgetsBinding.instance.lifecycleState;
      if (estado == null || estado == AppLifecycleState.resumed) _cargar();
    });
  }

  @override
  void didUpdateWidget(HiloConversacion antes) {
    super.didUpdateWidget(antes);
    if (antes.version != widget.version) _cargar();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final (ficha, mensajes) = await (
        widget.servicio.conversacion(widget.id),
        widget.servicio.hilo(widget.id),
      ).wait;
      if (!mounted) return;
      setState(() {
        if (_ficha == null) _hayMas = mensajes.length >= 60;
        _ficha = ficha;
        _mensajes = juntarMensajes(_mensajes, mensajes);
        _error = null;
        _sinRed = false;
        final canales = _canales;
        if (!canales.contains(_canal)) {
          _canal = canales.contains(_ultimoCanal)
              ? _ultimoCanal
              : canales.firstOrNull;
        }
      });
      if ((ficha['sin_leer'] as int) > 0) {
        await widget.servicio.leer(widget.id);
        ficha['sin_leer'] = 0;
      }
      if (mounted) widget.alCambiar(ficha);
    } on ParallelWaitError catch (e) {
      _falla((e.errors as (AsyncError?, AsyncError?)).$1?.error ??
          (e.errors as (AsyncError?, AsyncError?)).$2?.error ??
          e);
    } catch (e) {
      _falla(e);
    }
  }

  void _falla(Object e) {
    if (!mounted) return;
    // Un corte no borra lo que ya se estaba leyendo.
    setState(() => _ficha == null ? _error = e : _sinRed = true);
  }

  Future<void> _anteriores() => aplicarCambio(context, () async {
        final m = await widget.servicio
            .hilo(widget.id, antes: _mensajes.first['creado_en'] as String);
        if (mounted) {
          setState(() {
            _mensajes = juntarMensajes(m, _mensajes);
            _hayMas = m.length >= 60;
          });
        }
      }, 'cargar los mensajes anteriores', luego: () async {});

  /// Canales por los que se puede contestar ahora mismo.
  List<String> get _canales => [
        for (final i in hijas(_ficha ?? const {}, 'identidades'))
          if (i['disponible'] == true) i['canal'] as String,
      ];

  /// Se propone responder por donde escribió la última vez.
  String? get _ultimoCanal => _mensajes.reversed
      .where((m) => m['direccion'] == 'entrante')
      .firstOrNull?['canal'] as String?;

  Future<bool> _hacer(Future<void> Function() cambio, String accion) =>
      aplicarCambio(context, cambio, accion, luego: _cargar);

  Future<void> _atender(String accion, {String? persona}) => _hacer(
      () => widget.servicio.atender(widget.id, accion, persona: persona),
      'cambiar quién atiende');

  Future<void> _asignar() async {
    final personas = hijas(_ficha!, 'personas');
    final elegida = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Asignar a'),
        children: [
          if (personas.isEmpty)
            const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text('Nadie tiene permiso para atender conversaciones.')),
          for (final p in personas)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(c, p['id'] as String),
                child: Text(p['nombre'] as String)),
        ],
      ),
    );
    if (elegida != null && mounted) await _atender('asignar', persona: elegida);
  }

  void _modo(bool nota) => setState(() {
        _nota = nota;
        _texto.text = _borrador.texto;
      });

  Future<void> _adjuntar() async {
    final elegido = await FilePicker.platform.pickFiles(withData: true);
    final fichero = elegido?.files.firstOrNull;
    if (fichero?.bytes == null || !mounted) return;
    if (fichero!.size > maximoAdjuntoChat) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('El fichero no puede pasar de 20 MB.')));
      return;
    }
    setState(() => _borrador
      ..fichero = fichero
      ..subido = null);
  }

  Future<void> _enviar() async {
    final b = _borrador, nota = _nota, texto = _texto.text.trim();
    if (_enviando || (texto.isEmpty && b.fichero == null)) return;
    // Se decide ahora: mientras sube el fichero, el canal puede cambiar.
    final canal = nota ? null : _canal;
    if (!nota && canal == null) return;
    setState(() => _enviando = true);
    // Si tras un fallo se cambia el texto, el fichero o el canal, ya es otro mensaje.
    final intento = (texto, b.fichero, canal);
    if (b.intentado != null && b.intentado != intento) {
      b.id = const Uuid().v4();
    }
    b.intentado = intento;
    // Si algo falla, el texto y el fichero siguen donde estaban.
    final enviado = await aplicarCambio(context, () async {
      if (b.fichero != null) {
        b.subido ??= await widget.servicio
            .subir(widget.id, b.fichero!.name, b.fichero!.bytes!);
      }
      await widget.servicio.escribir(widget.id, b.id, texto,
          canal: canal, adjunto: b.subido);
    }, nota ? 'guardar la nota' : 'enviar el mensaje', luego: () async {});
    if (enviado) {
      _borradores.removeWhere((_, v) => identical(v, b));
    }
    if (!mounted) return;
    setState(() {
      _enviando = false;
      if (enviado) _texto.text = _borrador.texto;
    });
    if (enviado) {
      await _cargar();
      if (mounted) _foco.requestFocus();
    }
  }

  Future<void> _plantilla() async {
    final t = await elegirPlantilla(context, widget.servicio);
    if (t == null || !mounted) return;
    _texto.text = _texto.text.isEmpty ? t : '${_texto.text}\n$t';
    _foco.requestFocus();
  }

  Future<void> _abrir(Fila adjunto) => aplicarCambio(context, () async {
        final ver = seVeEnNavegador(adjunto['mime'] as String);
        await launchUrl(Uri.parse(
            await widget.servicio.enlace(adjunto, descarga: !ver)));
      }, 'abrir el fichero', luego: () async {});

  Widget _adjunto(Fila a) {
    final mime = a['mime'] as String, estado = a['estado'];
    final nombre = a['nombre'] as String;
    if (estado != 'listo' || a['ruta'] == null) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            estado == 'pendiente'
                ? Icons.hourglass_empty
                : Icons.broken_image_outlined,
            size: 16),
        const SizedBox(width: 6),
        Flexible(
          child: Text(switch (estado) {
            'pendiente' => 'Recibiendo «$nombre»…',
            'no_admitido' => '«$nombre»: tipo o tamaño no admitido',
            _ => 'No se ha podido descargar «$nombre»',
          }),
        ),
      ]);
    }
    final boton = ActionChip(
      avatar: Icon(
          mime.startsWith('audio/')
              ? Icons.play_arrow_outlined
              : Icons.insert_drive_file_outlined,
          size: 18),
      label: Text(nombre, overflow: TextOverflow.ellipsis),
      tooltip: mime.startsWith('audio/') ? 'Escuchar' : 'Abrir',
      onPressed: () => _abrir(a),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mime.startsWith('image/') && seVeEnNavegador(mime))
          FutureBuilder<String>(
            future: _enlaces.putIfAbsent(
                a['ruta'] as String, () => widget.servicio.enlace(a)),
            builder: (_, r) => r.hasError
                ? boton
                : InkWell(
                    onTap: () => _abrir(a),
                    child: SizedBox(
                      width: 220,
                      height: 165,
                      child: r.data == null
                          ? const Center(child: CircularProgressIndicator())
                          : Image.network(r.data!,
                              fit: BoxFit.cover,
                              semanticLabel: 'Fotografía $nombre',
                              errorBuilder: (_, __, ___) =>
                                  Center(child: boton)),
                    ),
                  ),
          )
        else
          boton,
        if (a['transcripcion'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Transcripción: ${a['transcripcion']}',
                style: AppTextStyles.bodySmall),
          ),
      ],
    );
  }

  Widget _mensaje(Fila m, double ancho) {
    final entrante = m['direccion'] == 'entrante', nota = m['direccion'] == 'nota';
    final estado = m['estado'] as String?;
    final mal = const {'fallido', 'desconocido', 'cancelado'}.contains(estado);
    final autor = switch (m['autor']) {
      'agente' => 'Agente',
      'sistema' => 'Aviso automático',
      'persona' => m['persona'] as String? ?? 'Persona no disponible',
      _ => _ficha!['nombre'] as String,
    };
    final fondo = nota
        ? AppColors.warningLight
        : entrante
            ? Theme.of(context).colorScheme.surface
            : AppColors.primarySurface;
    return Align(
      alignment: nota
          ? Alignment.center
          : entrante
              ? Alignment.centerLeft
              : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(AppSpacing.md),
        constraints: BoxConstraints(maxWidth: ancho * 0.8),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
              color: mal ? AppColors.error : AppColors.controlBorder),
        ),
        // Los fondos son claros en los dos temas: la tinta también se fija.
        child: DefaultTextStyle.merge(
          style: TextStyle(color: entrante ? null : AppColors.textPrimary),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (nota)
                Text('Nota interna · $autor',
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.textPrimary)),
              if (m['correo'] case final Map c) ...[
                if ((c['asunto'] as String? ?? '').isNotEmpty)
                  Text('Asunto: ${c['asunto']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                // Se contesta solo al remitente: hay que ver quién más lo recibió.
                if (c['cc'] != null)
                  Text('Con copia a: ${c['cc']}', style: AppTextStyles.caption),
              ],
              if ((m['texto'] as String).isNotEmpty)
                SelectableText(m['texto'] as String),
              for (final a in hijas(m, 'adjuntos'))
                Padding(
                    padding: const EdgeInsets.only(top: 6), child: _adjunto(a)),
              if (entrante && _ficha!['escribe'] == true)
                for (final a in hijas(m, 'adjuntos'))
                  if (a['estado'] == 'fallido')
                    TextButton.icon(
                      icon: const Icon(Icons.refresh, size: 16),
                      label: Text('Volver a pedir «${a['nombre']}»'),
                      onPressed: () => _hacer(
                          () => widget.servicio
                              .reintentarAdjunto(a['id'] as String),
                          'volver a pedir el fichero'),
                    ),
              const SizedBox(height: 4),
              Text(
                [
                  if (!nota) nombresCanal[m['canal']]!,
                  if (!nota && !entrante) autor,
                  DateFormat('HH:mm').format(fechaDe(m['creado_en'])!),
                  if (estado != null) estadosEnvio[estado]!,
                ].join(' · '),
                style: AppTextStyles.caption.copyWith(
                    color: mal ? AppColors.errorDark : AppColors.textSecondary),
              ),
              if (mal && m['error'] != null)
                Text(m['error'] as String,
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.errorDark)),
              if (mal && m['autor'] != 'agente' && _ficha!['escribe'] == true)
                TextButton.icon(
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(estado == 'desconocido'
                      ? 'Puede haber llegado: enviar otra vez'
                      : 'Volver a enviar'),
                  onPressed: () => _hacer(
                      () => widget.servicio.reenviar(m['id'] as String),
                      'volver a enviar'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cabecera() {
    final f = _ficha!, a = f['atencion'] as String;
    final escribe = f['escribe'] == true, agente = f['agente_disponible'] == true;
    final mia = f['responsable_id'] == widget.usuario;
    final principal = switch (a) {
      'resuelta' => ('Reabrir', 'reabrir'),
      _ when !mia || a == 'agente' || a == 'revision' => ('Asumir', 'asumir'),
      _ when agente => ('Devolver al agente', 'devolver'),
      _ => ('Resolver', 'resolver'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(children: [
        if (widget.volver != null)
          IconButton(
              tooltip: 'Volver a la lista',
              icon: const Icon(Icons.arrow_back),
              onPressed: widget.volver),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(f['nombre'] as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              EstadoAtencion(f),
            ],
          ),
        ),
        if (escribe) ...[
          FilledButton.tonal(
              onPressed: () => _atender(principal.$2),
              child: Text(principal.$1)),
          PopupMenuButton<String>(
            tooltip: 'Más acciones',
            onSelected: (v) => switch (v) {
              'asignar' => _asignar(),
              'no_leida' => _noLeida(),
              _ => _atender(v),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'asignar', child: Text('Asignar a…')),
              if (principal.$2 != 'devolver' && agente && a != 'agente')
                const PopupMenuItem(
                    value: 'devolver', child: Text('Devolver al agente')),
              if (a != 'persona' || f['sin_agente'] != true)
                const PopupMenuItem(
                    value: 'solo_persona', child: Text('Solo persona')),
              if (principal.$2 != 'resolver' && a != 'resuelta')
                const PopupMenuItem(value: 'resolver', child: Text('Resolver')),
              const PopupMenuItem(
                  value: 'no_leida', child: Text('Marcar como no leída')),
            ],
          ),
        ],
        if (widget.verContexto != null)
          IconButton(
              tooltip: 'Ficha del contacto',
              icon: const Icon(Icons.info_outline),
              onPressed: widget.verContexto),
      ]),
    );
  }

  Future<void> _noLeida() async {
    final hecho = await aplicarCambio(
        context,
        () => widget.servicio.leer(widget.id, leida: false),
        'marcarla como no leída',
        luego: () async {});
    if (hecho && mounted) widget.alSalir();
  }

  Widget _redactor() {
    final f = _ficha!;
    if (f['escribe'] != true) {
      return const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Text('Solo lectura: tu perfil no puede responder.'));
    }
    final canales = _canales, puede = _nota || _canal != null;
    final b = _borrador;
    return Container(
      color: _nota ? AppColors.warningLight.withValues(alpha: 0.35) : null,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                  label: const Text('Responder'),
                  selected: !_nota,
                  onSelected: (_) => _modo(false)),
              ChoiceChip(
                  label: const Text('Nota interna'),
                  selected: _nota,
                  onSelected: (_) => _modo(true)),
              if (!_nota && canales.length > 1)
                DropdownButton<String>(
                  value: _canal,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final c in canales)
                      DropdownMenuItem(
                          value: c, child: Text('Por ${nombresCanal[c]}')),
                  ],
                  onChanged: (v) => setState(() => _canal = v),
                ),
            ],
          ),
          if (!puede)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                  'No se puede responder: el canal está desactivado o la cuenta ya no está vinculada. Puedes dejar una nota interna.'),
            )
          else ...[
            const SizedBox(height: 8),
            TextField(
              controller: _texto,
              focusNode: _foco,
              readOnly: _enviando,
              minLines: 1,
              maxLines: 6,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: _nota
                    ? 'Nota para el equipo; no se envía'
                    : 'Mensaje por ${nombresCanal[_canal]}',
                // Siempre a la vista: distingue un mensaje que sale de una nota que no.
                floatingLabelBehavior: FloatingLabelBehavior.auto,
                border: const OutlineInputBorder(),
                counterText: '',
              ),
            ),
            if (b.fichero != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: InputChip(
                    avatar: const Icon(Icons.attach_file, size: 18),
                    label: Text(b.fichero!.name),
                    deleteButtonTooltipMessage: 'Quitar',
                    onDeleted: _enviando
                        ? null
                        : () => setState(() => b
                          ..fichero = null
                          ..subido = null),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(children: [
              IconButton(
                  tooltip: 'Adjuntar un fichero',
                  icon: const Icon(Icons.attach_file),
                  onPressed: _enviando ? null : _adjuntar),
              if (!_nota)
                IconButton(
                    tooltip: 'Plantillas',
                    icon: const Icon(Icons.short_text),
                    onPressed: _plantilla),
              const Spacer(),
              FilledButton.icon(
                icon: Icon(
                    _nota ? Icons.sticky_note_2_outlined : Icons.send_outlined),
                label: Text(_enviando
                    ? 'Guardando…'
                    : _nota
                        ? 'Guardar nota'
                        : 'Enviar por ${nombresCanal[_canal]}'),
                onPressed: _enviando ? null : _enviar,
              ),
            ]),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _ficha == null && widget.volver != null
      // En el móvil, sin cabecera todavía: hay que poder salir aunque no cargue.
      ? Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
                tooltip: 'Volver a la lista',
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.volver),
          ),
          Expanded(child: _cuerpo()),
        ])
      : _cuerpo();

  Widget _cuerpo() => cuerpoCargado(
        hayEmpresa: true,
        error: _error,
        cargado: _ficha != null,
        accion: 'cargar la conversación',
        reintentar: _cargar,
        cuerpo: () => LayoutBuilder(
          builder: (_, espacio) => Column(children: [
            _cabecera(),
            const Divider(height: 1),
            if (_sinRed)
              Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  color: AppColors.warningLight,
                  padding: const EdgeInsets.all(8),
                  child: const Text(
                      'Sin conexión con el servidor. Se muestra lo último que se cargó.',
                      style: TextStyle(color: AppColors.textPrimary)),
                ),
              ),
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: _mensajes.length + 1,
                itemBuilder: (_, n) {
                  if (n == _mensajes.length) {
                    return Center(
                      child: _hayMas
                          ? TextButton(
                              onPressed: _anteriores,
                              child: const Text('Mensajes anteriores'))
                          : Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                  _mensajes.isEmpty
                                      ? 'Todavía no hay mensajes.'
                                      : 'Principio de la conversación',
                                  style: AppTextStyles.caption),
                            ),
                    );
                  }
                  final i = _mensajes.length - 1 - n, m = _mensajes[i];
                  final dia = fechaDe(m['creado_en'])!;
                  final nuevoDia = i == 0 ||
                      !DateUtils.isSameDay(
                          dia, fechaDe(_mensajes[i - 1]['creado_en']));
                  return Column(
                    key: ValueKey(m['id']),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (nuevoDia)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(fechaCorta(dia),
                              textAlign: TextAlign.center,
                              style: AppTextStyles.caption),
                        ),
                      _mensaje(m, espacio.maxWidth),
                    ],
                  );
                },
              ),
            ),
            const Divider(height: 1),
            // En pantallas bajas el teclado no puede dejar el botón fuera.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: espacio.maxHeight * 0.6),
              child: SingleChildScrollView(
                // La barra del móvil flota sobre la pantalla, salvo con el teclado abierto.
                padding: EdgeInsets.only(
                    bottom: View.of(context).viewInsets.bottom > 0
                        ? 0
                        : MediaQuery.paddingOf(context).bottom),
                child: _redactor(),
              ),
            ),
          ]),
        ),
      );
}
