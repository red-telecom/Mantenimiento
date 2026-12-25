import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../models/work_order.dart';
import '../../services/avisos/correo_eml.dart';
import '../../services/supabase/aviso_service.dart';
import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/registro_aviso.dart';
import '../settings/configuracion_comun.dart';
import 'piezas.dart';

/// Quién escribe y qué trabajo tiene entre manos. Lo que quien mira no puede ver, el servidor no lo manda.
class ContextoConversacion extends StatelessWidget {
  const ContextoConversacion({
    super.key,
    required this.servicio,
    required this.ficha,
    required this.contratas,
    required this.luego,
  });

  final ComunicacionService servicio;
  final Fila ficha;
  final Map<String?, String> contratas;
  final Future<void> Function() luego;

  String get _id => ficha['id'] as String;
  bool get _escribe => ficha['escribe'] == true;

  String _estadoTrabajo(Fila v) => switch (v['tipo']) {
        'incidencia' => estadosIncidencia[v['estado']] ?? '',
        'ticket' => estadosTicket[v['estado']] ?? '',
        _ => WorkOrderStatus.fromWire(v['estado'] as String?).label,
      };

  Widget _seccion(BuildContext context, String titulo, List<Widget> hijos,
          {Widget? accion}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Semantics(
                    header: true,
                    child: Text(titulo,
                        style: Theme.of(context).textTheme.titleSmall)),
              ),
              if (accion != null) accion,
            ]),
            ...hijos,
          ],
        ),
      );

  Widget _dato(String etiqueta, Object? valor) => valor == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: SelectableText.rich(TextSpan(children: [
            TextSpan(
                text: '$etiqueta: ',
                style: const TextStyle(color: AppColors.textSecondary)),
            TextSpan(text: '$valor'),
          ])),
        );

  Widget _trabajo(BuildContext context, Fila t, {VoidCallback? quitar}) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text('${t['numero']} · ${t['titulo']}'),
        subtitle: Text(_estadoTrabajo(t)),
        trailing: quitar == null
            ? const Icon(Icons.chevron_right)
            : IconButton(
                tooltip: 'Quitar el vínculo',
                icon: const Icon(Icons.link_off),
                onPressed: quitar),
        // Los tickets se ven en la pantalla de Incidencias: no tienen página propia.
        onTap: () => context.go(switch (t['tipo']) {
          'ticket' => '/incidents',
          'incidencia' => '/incidents/${t['entidad']}',
          _ => '/work-orders/${t['entidad'] ?? t['id']}',
        }),
      );

  Future<void> _editar(BuildContext context) {
    final nombre = TextEditingController(text: ficha['alias'] as String?);
    var contrata = ficha['vendor_id'] as String?;
    return mostrarFormulario(
      context,
      icono: Icons.person_outline,
      titulo: 'Datos del contacto',
      boton: 'Guardar',
      campos: (_, refrescar) => [
        StackedField(
          label: 'Nombre en la bandeja',
          child: TextField(
              controller: nombre,
              maxLength: 200,
              decoration: const InputDecoration(
                  helperText:
                      'Solo para reconocerlo. No da acceso a nada ni lo identifica.')),
        ),
        desplegable('Contrata', contrata, {null: 'Sin indicar', ...contratas},
            (v) => refrescar(() => contrata = v)),
      ],
      enviar: () async {
        await servicio.guardarContacto(_id, oNulo(nombre), contrata);
        return null;
      },
      luego: luego,
    );
  }

  Future<void> _vincular(BuildContext context) async {
    var filas = const <Fila>[], busca = '';
    if (!await aplicarCambio(context,
            () async => filas = await servicio.vinculables(), 'cargar los trabajos',
            luego: () async {}) ||
        !context.mounted) {
      return;
    }
    final elegida = await showDialog<Fila>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, refrescar) {
        final vistas = [
          for (final f in filas)
            if ((f['texto'] as String)
                .toLowerCase()
                .contains(busca.trim().toLowerCase()))
              f
        ];
        return AlertDialog(
          title: const Text('Vincular a un ticket, incidencia u orden'),
          content: SizedBox(
            width: 480,
            height: 420,
            child: Column(children: [
              TextField(
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Buscar por número o título',
                    prefixIcon: Icon(Icons.search)),
                onChanged: (v) => refrescar(() => busca = v),
              ),
              Expanded(
                child: vistas.isEmpty
                    ? const Center(
                        child: Text('No hay trabajos abiertos que coincidan.'))
                    : ListView.builder(
                        itemCount: vistas.length,
                        itemBuilder: (_, n) => ListTile(
                          leading: Icon(switch (vistas[n]['tipo']) {
                            'ticket' => Icons.mark_email_unread_outlined,
                            'incidencia' => Icons.report_problem_outlined,
                            _ => Icons.assignment_outlined,
                          }),
                          title: Text(vistas[n]['texto'] as String),
                          onTap: () => Navigator.pop(c, vistas[n]),
                        ),
                      ),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancelar')),
          ],
        );
      }),
    );
    if (elegida != null && context.mounted) {
      await aplicarCambio(
          context,
          () => servicio.vincular(
              _id, elegida['tipo'] as String, elegida['id'] as String),
          'vincular la conversación',
          luego: luego);
    }
  }

  /// El alta es la de Incidencias (MR-024), con el último mensaje recibido como propuesta.
  Future<void> _crearTicket(BuildContext context) async {
    var mensajes = const <Fila>[];
    if (!await aplicarCambio(context,
            () async => mensajes = await servicio.hilo(_id), 'leer la conversación',
            luego: () async {}) ||
        !context.mounted) {
      return;
    }
    final m = mensajes.where((x) => x['direccion'] == 'entrante').lastOrNull;
    if (m == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No hay ningún mensaje recibido del que partir.')));
      return;
    }
    final tickets = [
      for (final v in hijas(ficha, 'vinculos'))
        if (v['tipo'] == 'ticket') v['numero']
    ];
    await registrarAviso(
      context,
      AvisoService(servicio.empresa),
      propuesta: avisoDeMensaje(m),
      notaPropuesta: [
        'Propuesta tomada del último mensaje recibido (${fechaHora(fechaDe(m['creado_en'])!)}).',
        if (tickets.isNotEmpty)
          'Esta conversación ya está vinculada a ${tickets.join(', ')}: registra otro solo si es un aviso distinto.',
      ].join(' '),
      alRegistrar: (ticket) => servicio.vincular(_id, 'ticket', ticket),
      luego: luego,
    );
  }

  Future<void> _revocar(BuildContext context, Fila identidad) async {
    final seguro = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Retirar la vinculación'),
        content: Text(
            'Esta cuenta de ${nombresCanal[identidad['canal']]} dejará de recibir respuestas y de poder consultar. La persona tendrá que vincularla de nuevo.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Retirar')),
        ],
      ),
    );
    if (seguro == true && context.mounted) {
      await aplicarCambio(
          context,
          () => servicio.revocar(identidad['id'] as String),
          'retirar la vinculación',
          luego: luego);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cuadrillas = hijas(ficha, 'cuadrillas');
    final zonas = {
      for (final c in cuadrillas) ...(c['zonas'] as List).cast<String>()
    };
    final contrata = {
      if (ficha['contrata'] != null) ficha['contrata'] as String,
      for (final c in cuadrillas)
        if (c['contrata'] != null) c['contrata'] as String,
    };
    String? junta(Iterable<String> x) => x.isEmpty ? null : x.join(', ');
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.base),
      children: [
        _seccion(
          context,
          ficha['nombre'] as String,
          [
            if (ficha['verificado'] != true)
              const Text(
                  'Sin identificar: no ha vinculado su cuenta. No le des información de la red.',
                  style: TextStyle(color: AppColors.errorDark)),
            _dato('Perfil', ficha['rol']),
            _dato('Correo', ficha['correo']),
            _dato('Teléfono', ficha['telefono']),
            _dato('Cuadrilla',
                junta([for (final c in cuadrillas) c['nombre'] as String])),
            _dato('Contrata', junta(contrata)),
            _dato('Zona', junta(zonas)),
            if (ficha['user_id'] != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    onPressed: () =>
                        context.go('/profile/${ficha['user_id']}'),
                    child: const Text('Abrir su ficha')),
              ),
          ],
          accion: _escribe && ficha['user_id'] == null
              ? IconButton(
                  tooltip: 'Editar los datos del contacto',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editar(context))
              : null,
        ),
        _seccion(context, 'Canales', [
          if (hijas(ficha, 'identidades').any((i) => i['canal'] == 'correo'))
            const Text(
                'El remitente de un correo se puede falsificar: no prueba quién escribe.',
                style: AppTextStyles.caption),
          for (final i in hijas(ficha, 'identidades'))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(iconoCanal(i['canal'])),
              title: Text([
                nombresCanal[i['canal']]!,
                if (i['telefono'] != null) i['telefono'] as String,
                if (i['telefono'] == null && i['alias'] != null)
                  i['alias'] as String,
              ].join(' · ')),
              subtitle: Text(i['activa'] != true
                  ? 'Vinculación retirada'
                  : i['verificada'] == true
                      ? 'Identidad verificada'
                      : 'Sin verificar'),
              trailing: _escribe && i['verificada'] == true
                  ? IconButton(
                      tooltip: 'Retirar la vinculación',
                      icon: const Icon(Icons.link_off),
                      onPressed: () => _revocar(context, i))
                  : null,
            ),
        ]),
        _seccion(context, 'Atención', [
          EstadoAtencion(ficha),
          if (ficha['responsable'] != null)
            _dato('Responsable', ficha['responsable']),
        ]),
        _seccion(
          context,
          'Tickets, incidencias y órdenes',
          [
            if (hijas(ficha, 'vinculos').isEmpty) const Text('Sin vincular.'),
            for (final v in hijas(ficha, 'vinculos'))
              _trabajo(context, v,
                  quitar: _escribe
                      ? () => aplicarCambio(
                          context,
                          () => servicio.vincular(_id, v['tipo'] as String,
                              v['entidad'] as String,
                              quitar: true),
                          'quitar el vínculo',
                          luego: luego)
                      : null),
            if (_escribe)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    icon: const Icon(Icons.post_add),
                    label: const Text('Crear ticket desde esta conversación'),
                    onPressed: () => _crearTicket(context)),
              ),
          ],
          accion: _escribe
              ? IconButton(
                  tooltip: 'Vincular a un ticket, incidencia u orden',
                  icon: const Icon(Icons.add_link),
                  onPressed: () => _vincular(context))
              : null,
        ),
        if (hijas(ficha, 'trabajos').isNotEmpty)
          _seccion(context, 'Trabajos que tiene a su cargo', [
            for (final t in hijas(ficha, 'trabajos')) _trabajo(context, t),
          ]),
        _seccion(context, 'Seguimiento', [
          for (final e in hijas(ficha, 'eventos'))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                  [
                    fechaHora(fechaDe(e['momento'])!),
                    '${sucesosConversacion[e['suceso']] ?? e['suceso']}${e['detalle'] == null ? '' : ': ${e['detalle']}'}',
                    if (e['persona'] != null) e['persona'] as String,
                  ].join(' · '),
                  style: AppTextStyles.caption),
            ),
        ]),
      ],
    );
  }
}
