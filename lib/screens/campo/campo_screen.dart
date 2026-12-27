import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/work_order.dart';
import '../../providers/auth_provider.dart';
import '../../services/campo/cola_campo.dart';
import '../../services/supabase/ficha_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/preventivo_service.dart';
import '../../services/supabase/revision_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../settings/configuracion_comun.dart';
import '../work_orders/ficha_formulario.dart';

const _tiposOperacion = {
  'estado': 'Cambio de estado',
  'responder': 'Respuesta a la asignación',
  'punto': 'Punto de la lista',
  'nota': 'Nota',
  'ficha': 'Ficha técnica',
  'foto': 'Foto',
};

/// Espacio para no quedar debajo de la barra inferior.
const _pie = EdgeInsets.fromLTRB(16, 8, 16, 112);

/// Mi trabajo: las órdenes de quien está en la calle. Con [orden], la ficha de una. Funciona sin cobertura.
class CampoScreen extends StatefulWidget {
  const CampoScreen({super.key, this.orden});

  final String? orden;

  @override
  State<CampoScreen> createState() => _CampoScreenState();
}

class _CampoScreenState extends State<CampoScreen> {
  final _cola = ColaCampo.instance;
  String? _empresaPedida;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final acceso = context.watch<AuthProvider>();
    final empresa = acceso.appUser?.currentWorkspaceId;
    if (empresa != null && empresa.isNotEmpty && empresa != _empresaPedida) {
      _empresaPedida = empresa;
      _prepara(acceso.appUser!.id, empresa);
    }
  }

  Future<void> _prepara(String usuario, String empresa) async {
    await _cola.cambiarUsuario(usuario);
    await _cola.sincronizar(empresa: empresa);
  }

  Future<void> _actualizar() async {
    final acceso = context.read<AuthProvider>();
    // La aplicación arrancó sin red: al volver, falta cargar la sesión completa.
    if (acceso.appUser == null) await acceso.refreshUser();
    await _cola.sincronizar();
  }

  Widget _situacion() {
    final n = _cola.pendientes;
    final rechazadas =
        _cola.operaciones.where((o) => o['error'] != null).length;
    final (IconData icono, String texto, Color color) = rechazadas > 0
        ? (
            Icons.error_outline,
            'Cambios que revisar: $rechazadas',
            AppColors.error
          )
        : _cola.enviando
            ? (Icons.sync, 'Actualizando…', AppColors.textSecondary)
            : _cola.error != null
                ? (
                    Icons.error_outline,
                    'No se han podido actualizar las órdenes',
                    AppColors.error
                  )
                : !_cola.conectado
                    ? (
                        Icons.cloud_off_outlined,
                        n == 0
                            ? 'Sin cobertura. Puedes seguir trabajando'
                            : 'Sin cobertura. Guardados en el teléfono: $n',
                        AppColors.textSecondary
                      )
                    : n > 0
                        ? (
                            Icons.cloud_upload_outlined,
                            'Por enviar: $n',
                            AppColors.textSecondary
                          )
                        : (
                            Icons.cloud_done_outlined,
                            'Todo enviado',
                            AppColors.successDark
                          );
    return Semantics(
      liveRegion: true,
      child: ListTile(
        leading: Icon(icono, color: color),
        title: Text(texto),
        subtitle: _cola.guardado == null
            ? null
            : Text('Órdenes del ${fechaHora(_cola.guardado!)}'),
        trailing: n > 0
            ? TextButton(onPressed: _verCola, child: const Text('Ver'))
            : IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _cola.enviando ? null : _actualizar),
      ),
    );
  }

  Future<void> _verCola() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => ListenableBuilder(
          listenable: _cola,
          builder: (c, _) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                Text('Por enviar', style: Theme.of(c).textTheme.titleMedium),
                if (_cola.pendientes == 0)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No queda nada por enviar.'))
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: const Text('Enviar ahora'),
                        onPressed: _cola.enviando ? null : _actualizar),
                  ),
                for (final (o, otro) in [
                  for (final o in _cola.operaciones) (o, _cola.conflicto(o))
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                        o['error'] == null
                            ? Icons.schedule
                            : Icons.error_outline,
                        color: o['error'] == null ? null : AppColors.error),
                    title: Text([
                      _tiposOperacion[o['tipo']],
                      if (o['numero'] != null) o['numero'],
                      fechaHora(fechaDe(o['momento'])!),
                    ].join(' · ')),
                    subtitle: Text([
                      ...detalleDeOperacion(
                          o,
                          _cola.ordenes
                              .where((x) => x['id'] == o['orden'])
                              .firstOrNull),
                      if (o['error'] != null) o['error'],
                      if (o['superada'] == true)
                        'Ya has enviado una versión posterior: solo queda descartarlo.',
                      if (otro?.devuelta != null)
                        'La oficina la devolvió: ${otro!.devuelta}',
                      if (otro != null)
                        'Ahora en el servidor: ${otro.detalle.join(' · ')}',
                    ].join('\n')),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Opciones',
                      onSelected: (accion) async {
                        final clave = o['clave'] as String;
                        if (accion == 'reintentar') {
                          return _cola.reintentar(clave);
                        }
                        if (accion == 'imponer') {
                          if (await _confirma(
                              'Usar lo que anotaste',
                              [
                                if (otro!.devuelta != null)
                                  'La oficina devolvió la ficha: ${otro.devuelta}\nLo tuyo se guarda como borrador para que lo revises antes de entregar.',
                                'Sustituye lo que hay ahora en el servidor:',
                                ...otro.detalle,
                              ].join('\n'),
                              'Sustituir')) {
                            await _cola.imponer(clave, otro);
                          }
                        } else if (await _confirma('Descartar el cambio',
                            'Se borra del teléfono sin enviarse.', 'Descartar')) {
                          await _cola.descartar(clave);
                        }
                      },
                      itemBuilder: (_) => [
                        // Reintentar un conflicto volvería a chocar.
                        if (otro != null)
                          const PopupMenuItem(
                              value: 'imponer', child: Text('Usar la mía'))
                        else if (o['superada'] != true)
                          const PopupMenuItem(
                              value: 'reintentar', child: Text('Reintentar')),
                        const PopupMenuItem(
                            value: 'descartar', child: Text('Descartar')),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Future<bool> _confirma(String titulo, String texto, String boton) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(titulo),
          content: Text(texto),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Volver')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(boton)),
          ],
        ),
      ) ??
      false;

  Future<void> _anota(String orden, String tipo, Fila datos, {Uint8List? foto}) =>
      aplicarCambio(context, () => _cola.anotar(orden, tipo, datos, foto: foto),
          'guardar el cambio',
          luego: () async {});

  // Lista -----------------------------------------------------------------------

  Widget _lista() {
    final ordenes = _cola.ordenes;
    final hoy = DateUtils.dateOnly(DateTime.now());
    String grupo(Fila o) {
      if (_devuelta(o)) return 'Devueltas por la oficina';
      if (o['status'] == 'in_progress') return 'En curso';
      final f = fechaDe(o['scheduled_start']);
      if (f == null) return 'Sin fecha';
      final dia = DateUtils.dateOnly(f);
      if (dia.isBefore(hoy)) return 'Atrasadas';
      return dia == hoy ? 'Hoy' : 'Próximas';
    }

    final grupos = <String, List<Fila>>{
      for (final g in ['Devueltas por la oficina', 'En curso', 'Atrasadas', 'Hoy', 'Próximas', 'Sin fecha'])
        g: [
          for (final o in ordenes)
            if ((o['status'] != 'completed' || _devuelta(o)) && grupo(o) == g) o
        ],
    };
    return RefreshIndicator(
      onRefresh: _actualizar,
      child: ListView(padding: _pie, children: [
        Card(margin: EdgeInsets.zero, child: _situacion()),
        if (_cola.fotoRecuperada != null)
          Semantics(
            liveRegion: true,
            child: ListTile(
              leading: const Icon(Icons.photo_camera_back_outlined),
              title: Text(
                  'Se ha recuperado una foto y está en la orden ${_cola.fotoRecuperada}. Si era de una ficha, vuelve a añadirla en la ficha.'),
              trailing: IconButton(
                  tooltip: 'Entendido',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _cola.fotoRecuperada = null)),
            ),
          ),
        if (_cola.caducada)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'Hace más de tres días que no se actualiza. Busca cobertura para volver a ver tus órdenes; lo que tengas por enviar sigue guardado.',
                  textAlign: TextAlign.center))
        else if (grupos.values.every((g) => g.isEmpty))
          Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                  _cola.guardado == null
                      ? 'Todavía no se han descargado tus órdenes.'
                      : 'No tienes órdenes pendientes.',
                  textAlign: TextAlign.center)),
        for (final g in grupos.entries)
          if (g.value.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Semantics(
                  header: true,
                  child: Text(g.key,
                      style: Theme.of(context).textTheme.titleMedium)),
            ),
            for (final o in g.value) _tarjeta(o),
          ],
      ]),
    );
  }

  bool _devuelta(Fila o) => revisionDe(o)?['estado'] == 'devuelta';

  Widget _tarjeta(Fila o) {
    final inicio = fechaDe(o['scheduled_start']);
    final prioridad = o['priority'] as String?;
    final lugar = _lugar(o);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        minTileHeight: 72,
        title: Text(o['title'] as String),
        subtitle: Text([
          [
            o['number'],
            if (inicio != null) fechaHora(inicio),
            if (prioridad == 'urgent' || prioridad == 'high')
              'Prioridad ${WorkOrderPriority.fromWire(prioridad).label.toLowerCase()}',
          ].join(' · '),
          if (lugar != null) lugar,
        ].join('\n')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/field/${o['id']}'),
      ),
    );
  }

  String? _lugar(Fila o) =>
      (o['location'] ?? (o['projects'] as Map?)?['address']) as String?;

  // Ficha -----------------------------------------------------------------------

  Widget _ficha(Fila o) {
    final id = o['id'] as String;
    final estado = o['status'] as String;
    final asignaciones = hijas(o, 'orden_asignaciones');
    final porResponder =
        estado == 'issued' && asignaciones.any((a) => a['estado'] == 'pendiente');
    final incidencia = o['incidencias'] as Map?;
    final visita = visitaDe(o);
    final puntos = visita == null
        ? <Fila>[]
        : ([...hijas(visita, 'visita_puntos')]
          ..sort((a, b) => (a['orden'] as int).compareTo(b['orden'] as int)));
    final notas = [...hijas(o, 'orden_notas')]..sort((a, b) =>
        fechaDe(b['momento'])!.compareTo(fechaDe(a['momento'])!));
    final fotos = _cola.operaciones
        .where((p) => p['orden'] == id && p['tipo'] == 'foto')
        .length;
    final faltan = puntos
        .where((p) => p['obligatorio'] == true && p['resultado'] == null)
        .length;
    final fichas = [...hijas(o, 'orden_fichas')]..sort((a, b) =>
        (a['nombre'] as String).compareTo(b['nombre'] as String));
    final sinEntregar = fichasPorEntregar(o);
    final lugar = _lugar(o);
    final titulos = Theme.of(context).textTheme.titleMedium;

    Widget boton(String texto, IconData icono, VoidCallback? accion,
            {bool principal = false}) =>
        SizedBox(
          height: 56,
          width: double.infinity,
          child: principal
              ? FilledButton.icon(
                  icon: Icon(icono), label: Text(texto), onPressed: accion)
              : OutlinedButton.icon(
                  icon: Icon(icono), label: Text(texto), onPressed: accion),
        );
    void pasar(String hasta) =>
        _anota(id, 'estado', {'desde': estado, 'hasta': hasta});

    return ListView(padding: _pie, children: [
      Text(o['title'] as String, style: Theme.of(context).textTheme.titleLarge),
      Text([
        WorkOrderStatus.fromWire(estado).label,
        if (fechaDe(o['scheduled_start']) case final DateTime f) fechaHora(f),
      ].join(' · ')),
      const SizedBox(height: 16),
      if (porResponder) ...[
        boton('Aceptar', Icons.check,
            () => _anota(id, 'responder', {'acepta': true}),
            principal: true),
        const SizedBox(height: 8),
        boton('Rechazar', Icons.close, () async {
          final motivo = await pedirTexto(
              context, 'Rechazar la asignación', 'Motivo',
              boton: 'Rechazar');
          if (motivo == null || !mounted) return;
          await _anota(id, 'responder', {'acepta': false, 'motivo': motivo});
        }),
      ] else ...[
        if (estado == 'issued' || estado == 'on_hold')
          boton(estado == 'issued' ? 'Empezar' : 'Reanudar', Icons.play_arrow,
              () => pasar('in_progress'),
              principal: true),
        if (estado == 'in_progress') ...[
          boton('Terminar', Icons.check, faltan + sinEntregar > 0
              ? null
              : () async {
                  if (await _confirma('Terminar la orden',
                      'Después no se podrá volver atrás.', 'Terminar')) {
                    pasar('completed');
                  }
                }, principal: true),
          if (faltan > 0)
            Text('Faltan puntos obligatorios de la lista: $faltan'),
          if (sinEntregar > 0) Text('Fichas por entregar: $sinEntregar'),
          const SizedBox(height: 8),
          boton('Pausar', Icons.pause, () => pasar('on_hold')),
        ],
        if (_devuelta(o))
          Text('La oficina pide corregir: ${revisionDe(o)!['motivo']}',
              style: const TextStyle(color: AppColors.error))
        else if (estado == 'completed')
          const Text('Terminada. Saldrá de la lista cuando se envíe.'),
      ],
      const Divider(height: 32),
      if (lugar != null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.place_outlined),
          title: Text(lugar),
          trailing: kIsWeb ? null : const Icon(Icons.directions_outlined),
          onTap: kIsWeb
              ? null
              : () => aplicarCambio(context, () async {
                    if (!await launchUrl(
                        Uri.parse('geo:0,0?q=${Uri.encodeComponent(lugar)}'))) {
                      throw StateError('Sin aplicación de mapas');
                    }
                  }, 'abrir el mapa', luego: () async {}),
        ),
      if (o['scope_of_work'] != null) Text(o['scope_of_work'] as String),
      if (incidencia != null) ...[
        const SizedBox(height: 8),
        Text('Incidencia ${incidencia['numero']}: ${incidencia['titulo']}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        if (incidencia['descripcion'] != null)
          Text(incidencia['descripcion'] as String),
      ],
      if (visita != null) ...[
        const Divider(height: 32),
        Semantics(
            header: true, child: Text('Lista de comprobación', style: titulos)),
        if ((visita['planes_preventivos'] as Map?)?['instrucciones'] != null)
          Text(visita['planes_preventivos']['instrucciones'] as String),
        for (final p in puntos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 56,
            leading: Icon(switch (p['resultado']) {
              'bien' => Icons.check_circle_outline,
              'anomalia' => Icons.error_outline,
              'no_procede' => Icons.remove_circle_outline,
              _ => Icons.radio_button_unchecked,
            }),
            title: Text(p['texto'] as String),
            subtitle: Text([
              resultadosPunto[p['resultado']] ??
                  (p['obligatorio'] == true ? 'Obligatorio' : 'Opcional'),
              if (p['observacion'] != null) p['observacion'],
              if (p['pendiente'] == true) 'Por enviar',
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: estado == 'completed' ? null : () => _punto(id, p),
          ),
      ],
      if (fichas.isNotEmpty) ...[
        const Divider(height: 32),
        Semantics(header: true, child: Text('Fichas técnicas', style: titulos)),
        for (final f in fichas)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 56,
            leading: Icon(f['estado'] == 'entregada'
                ? Icons.check_circle_outline
                : f['motivo_devolucion'] != null
                    ? Icons.error_outline
                    : Icons.radio_button_unchecked),
            title: Text(f['nombre'] as String),
            subtitle: Text([
              if (f['uso'] == 'parte') 'Parte de ejecución',
              f['estado'] == 'entregada'
                  ? 'Entregada'
                  : f['motivo_devolucion'] != null
                      ? 'Devuelta: ${f['motivo_devolucion']}'
                      : (f['respuestas'] as Map).isEmpty
                          ? 'Sin empezar'
                          : 'Sin entregar',
              if (f['obligatoria'] != true) 'Opcional',
              if (f['pendiente'] == true) 'Por enviar',
            ].join(' · ')),
            trailing: f['estado'] == 'entregada'
                ? null
                : const Icon(Icons.chevron_right),
            onTap: f['estado'] == 'entregada' ||
                    estado == 'completed' && !_devuelta(o)
                ? null
                : () => rellenarFicha(context, f,
                    guardar: (datos) => _cola.anotar(id, 'ficha', datos),
                    foto: (b) => _cola.anotar(id, 'foto', const {}, foto: b),
                    camara: (tomar) => _cola.conCamara(id, tomar),
                    luego: () async {}),
          ),
      ],
      const Divider(height: 32),
      Semantics(header: true, child: Text('Notas y fotos', style: titulos)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
            icon: const Icon(Icons.edit_note_outlined),
            label: const Text('Nota o medida'),
            onPressed: () async {
              final texto = await pedirTexto(
                  context, 'Nota o medida', 'Texto', boton: 'Guardar');
              if (texto == null || !mounted) return;
              await _anota(id, 'nota', {'texto': texto});
            }),
        OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Foto'),
            onPressed: () => _foto(id, ImageSource.camera)),
        OutlinedButton.icon(
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Galería'),
            onPressed: () => _foto(id, ImageSource.gallery)),
      ]),
      if (fotos > 0) Text('Fotos por enviar: $fotos'),
      for (final n in notas)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(n['texto'] as String),
          subtitle: Text([
            fechaHora(fechaDe(n['momento'])!),
            if (n['pendiente'] == true) 'Por enviar',
          ].join(' · ')),
        ),
      const SizedBox(height: 16),
      TextButton(
          onPressed: () => context.go('/work-orders/$id'),
          child: const Text('Ver la ficha completa')),
    ]);
  }

  Future<void> _foto(String orden, ImageSource origen) async {
    await aplicarCambio(context, () async {
      final f = await _cola.conCamara(
          orden,
          () => ImagePicker()
              .pickImage(source: origen, maxWidth: 2048, imageQuality: 75));
      if (f == null) return;
      await _cola.anotar(orden, 'foto', const {}, foto: await f.readAsBytes());
      if (kIsWeb && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Foto enviada.')));
      }
    }, kIsWeb ? 'enviar la foto. En la web hace falta cobertura' : 'guardar la foto',
        luego: () async {});
  }

  Future<void> _punto(String orden, Fila p) async {
    final observacion = TextEditingController(text: p['observacion'] as String?);
    var resultado = p['resultado'] as String?;
    await mostrarFormulario(
      context,
      icono: Icons.checklist,
      titulo: p['texto'] as String,
      boton: 'Guardar',
      campos: (_, refrescar) => [
        for (final r in resultadosPunto.entries)
          SizedBox(
            height: 56,
            width: double.infinity,
            child: ChoiceChip(
                label: SizedBox(width: double.infinity, child: Text(r.value)),
                selected: resultado == r.key,
                onSelected: (_) => refrescar(() => resultado = r.key)),
          ),
        StackedField(
            label: resultado == 'anomalia'
                ? 'Describe la anomalía'
                : 'Medida u observación',
            child: TextField(controller: observacion, maxLines: 3)),
      ],
      enviar: () async {
        if (resultado == null) return 'Elige un resultado.';
        if (resultado == 'anomalia' && oNulo(observacion) == null) {
          return 'Describe la anomalía.';
        }
        await _cola.anotar(orden, 'punto', {
          'punto': p['id'],
          'resultado': resultado,
          'observacion': oNulo(observacion),
          'visto': p['respondido_en'],
        });
        return null;
      },
      luego: () async {},
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _cola,
        builder: (_, __) {
          final id = widget.orden;
          final orden = id == null
              ? null
              : _cola.ordenes.where((o) => o['id'] == id).firstOrNull;
          return Scaffold(
            appBar: AppBar(
                title: Text(id == null
                    ? 'Mi trabajo'
                    : orden == null
                        ? 'Orden de trabajo'
                        : 'Orden ${orden['number']}')),
            body: id == null
                ? _lista()
                : orden != null
                    ? _ficha(orden)
                    : Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(
                              _cola.enviando
                                  ? 'Cargando…'
                                  : _cola.caducada
                                      ? 'Hace más de tres días que no se actualiza. Busca cobertura para volver a verla.'
                                      : 'Esta orden ya no está entre las tuyas.',
                              textAlign: TextAlign.center),
                          TextButton(
                              onPressed: () => context.go('/field'),
                              child: const Text('Volver a mi trabajo')),
                        ]),
                      ),
          );
        },
      );
}
