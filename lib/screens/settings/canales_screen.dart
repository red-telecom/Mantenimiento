import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/incidencia_service.dart' show fechaDe, hijas;
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../../widgets/forms/stacked_field.dart';
import '../comunicaciones/piezas.dart';
import 'configuracion_comun.dart';

/// Conexión, límites y agente de cada canal. La atención diaria está en Comunicaciones.
class CanalesScreen extends StatefulWidget {
  const CanalesScreen({super.key});

  @override
  State<CanalesScreen> createState() => _CanalesScreenState();
}

class _CanalesScreenState extends State<CanalesScreen> {
  ComunicacionService? _servicio;
  Object? _error;
  Fila? _datos;
  String? _ocupado;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = ComunicacionService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final d = await _servicio!.canales();
      if (mounted) {
        setState(() {
          _datos = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _guardar(String tipo, Fila cambios) => aplicarCambio(
      context, () => _servicio!.guardarCanal(tipo, cambios), 'cambiar el canal',
      luego: _cargar);

  Future<bool> _operar(String tipo, String operacion) async {
    setState(() => _ocupado = tipo);
    final bien = await aplicarCambio(
        context,
        () => _servicio!.operarCanal(tipo, operacion),
        const {
          'conectar': 'conectar el canal',
          'comprobar': 'comprobar el canal',
          'reiniciar': 'reiniciar el canal',
          'desconectar': 'desconectar el canal',
        }[operacion]!,
        luego: _cargar);
    if (mounted) setState(() => _ocupado = null);
    return bien;
  }

  Future<void> _conectarTelegram() {
    final clave = TextEditingController();
    return mostrarFormulario(
      context,
      icono: Icons.send_outlined,
      titulo: 'Conectar el bot de Telegram',
      boton: 'Conectar',
      campos: (_, __) => [
        const Text(
            'En Telegram, escribe a @BotFather, crea un bot con /newbot y copia aquí la clave que te da. Se guarda cifrada en el servidor y no se vuelve a mostrar.'),
        StackedField(
            label: 'Clave del bot',
            child: TextField(
                controller: clave,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false)),
      ],
      enviar: () async {
        if (oNulo(clave) == null) return 'Escribe la clave del bot.';
        await _servicio!
            .operarCanal('telegram', 'conectar', clave: clave.text.trim());
        return null;
      },
      luego: _cargar,
    );
  }

  Future<void> _conectarWhatsapp() async {
    if (!await _operar('whatsapp', 'conectar') || !mounted) return;
    await showDialog<void>(
        context: context,
        builder: (_) => _CodigoWhatsapp(servicio: _servicio!));
    await _cargar();
  }

  /// Encender un canal es decidir que los mensajes salgan del servidor: se confirma.
  Future<bool> _confirma(String titulo, String texto, String boton) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(titulo),
          content: SizedBox(width: 460, child: Text(texto)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(boton)),
          ],
        ),
      ) ??
      false;

  Future<void> _activar(String tipo, bool si) async {
    if (si &&
        !await _confirma(
            'Activar ${nombresCanal[tipo]}',
            tipo == 'correo'
                ? 'Los correos nuevos del buzón y sus adjuntos se guardarán aquí, y las respuestas saldrán desde esa dirección. Actívalo solo si la empresa ha autorizado ese tratamiento.'
                : 'Los mensajes, las fotos y las notas de voz pasarán por los servidores de ${nombresCanal[tipo]}. Actívalo solo si la empresa ha autorizado ese tratamiento.',
            'Activar')) {
      return;
    }
    if (mounted) await _guardar(tipo, {'activo': si});
  }

  Future<void> _desconectar(String tipo) async {
    if (await _confirma(
            'Desconectar ${nombresCanal[tipo]}',
            'El canal dejará de recibir y de enviar, y lo que esté en cola se cancelará. Las conversaciones se conservan. Para volver a usarlo habrá que vincularlo de nuevo.',
            'Desconectar') &&
        mounted) {
      await _operar(tipo, 'desconectar');
    }
  }

  Future<void> _limites(Fila c) {
    final campos = {
      for (final e in const {
        'por_minuto': 'Mensajes por minuto',
        'por_hora': 'Mensajes por hora',
        'por_dia': 'Mensajes por día',
      }.entries)
        e.key: (e.value, TextEditingController(text: '${c[e.key]}')),
    };
    final respuesta =
        TextEditingController(text: c['respuesta_desconocidos'] as String);
    return mostrarFormulario(
      context,
      icono: Icons.speed_outlined,
      titulo: c['tipo'] == 'correo'
          ? 'Límites de envío'
          : 'Límites y respuesta automática',
      boton: 'Guardar',
      campos: (_, __) => [
        for (final f in campos.values)
          StackedField(
              label: f.$1,
              child: TextField(
                  controller: f.$2, keyboardType: TextInputType.number)),
        // Por correo no se contesta solo nunca.
        if (c['tipo'] != 'correo')
          StackedField(
            label: 'Respuesta a quien no está identificado',
            child: TextField(
                controller: respuesta,
                minLines: 2,
                maxLines: 5,
                maxLength: 500,
                decoration: const InputDecoration(
                    helperText:
                        'Como mucho una vez al día. Déjala vacía para no contestar.'))),
      ],
      enviar: () async {
        const maximos = {'por_minuto': 60, 'por_hora': 1000, 'por_dia': 5000};
        final valores = {
          for (final f in campos.entries)
            f.key: int.tryParse(f.value.$2.text.trim())
        };
        for (final m in maximos.entries) {
          final v = valores[m.key];
          if (v == null || v < 1 || v > m.value) {
            return '${campos[m.key]!.$1}: indica un número entre 1 y ${m.value}.';
          }
        }
        await _servicio!.guardarCanal(c['tipo'] as String, {
          ...valores,
          'respuesta_desconocidos': respuesta.text.trim(),
        });
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _canal(Fila c, bool administra, Set<String> ia) {
    final tipo = c['tipo'] as String, estado = c['estado'] as String;
    final conectado = estado != 'sin_configurar';
    final activo = c['activo'] == true, agente = c['agente'] == true;
    final funciones = ((c['funciones'] ?? const []) as List).cast<String>();
    final (IconData icono, Color color) = switch (estado) {
      'conectado' => (Icons.check_circle_outline, AppColors.successDark),
      'error' => (Icons.error_outline, AppColors.error),
      'sin_configurar' || 'parado' => (
          Icons.link_off,
          AppColors.textSecondary
        ),
      _ => (Icons.hourglass_empty, AppColors.warningDark),
    };
    final libre = administra && _ocupado == null;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.base),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(iconoCanal(tipo)),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                    header: true,
                    child: Text(nombresCanal[tipo]!,
                        style: Theme.of(context).textTheme.titleMedium)),
              ),
              Icon(icono, size: 18, color: color),
              const SizedBox(width: 4),
              Text(estadosCanal[estado]!, style: TextStyle(color: color)),
            ]),
            const SizedBox(height: 4),
            if (!conectado)
              Text(switch (tipo) {
                'whatsapp' =>
                  'Se vincula escaneando un código con el teléfono de la empresa, igual que WhatsApp Web. Usa un número dedicado: no es la conexión oficial de WhatsApp Business y podría suspenderlo.',
                'correo' =>
                  'Lee un buzón de la empresa y contesta desde él. Antes hay que guardar la cuenta en el servidor. No marca ni borra nada en el buzón y solo trae lo que llegue desde que se conecta.',
                _ => 'Se conecta con la clave de un bot creado para esta empresa.',
              })
            else ...[
              Text([
                if (c['cuenta'] != null) '${c['cuenta']}',
                'Desde el ${fechaHora(fechaDe(c['estado_en'])!)}',
                if (tipo != 'correo')
                  'Personas vinculadas: ${c['vinculadas']}',
                'Mensajes en 24 horas: ${c['hoy']}',
                if ((c['en_cola'] as int) > 0) '${c['en_cola']} en cola',
              ].join(' · ')),
              if (c['error'] != null)
                Text('${c['error']}',
                    style: const TextStyle(color: AppColors.errorDark)),
              if ((c['fallidos'] as int) > 0)
                Text('Mensajes sin entregar esta semana: ${c['fallidos']}',
                    style: const TextStyle(color: AppColors.errorDark)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Canal activo'),
                subtitle: const Text(
                    'Apagado no recibe ni envía. El historial se conserva.'),
                value: activo,
                onChanged: libre ? (v) => _activar(tipo, v) : null,
              ),
              if (tipo == 'correo')
                const Text(
                    'El agente no contesta por correo: el remitente se puede falsificar. Los correos quedan para una persona.')
              else
                SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Contesta el agente'),
                subtitle: const Text(
                    'Solo a personas identificadas y con sus mismos permisos. Se aparta en cuanto responde una persona.'),
                value: agente,
                onChanged:
                    libre ? (v) => _guardar(tipo, {'agente': v}) : null,
              ),
              if (agente)
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final f in funcionesCanal.entries)
                    FilterChip(
                      label: Text(ia.contains(f.key)
                          ? f.value
                          : '${f.value} (sin modelo asignado)'),
                      selected: funciones.contains(f.key),
                      onSelected: libre
                          ? (v) => _guardar(tipo, {
                                'funciones': [
                                  for (final x in funcionesCanal.keys)
                                    if (x == f.key ? v : funciones.contains(x))
                                      x
                                ]
                              })
                          : null,
                    ),
                ]),
            ],
            const SizedBox(height: 12),
            if (administra)
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (!conectado)
                  FilledButton(
                      onPressed: !libre
                          ? null
                          : switch (tipo) {
                              'telegram' => _conectarTelegram,
                              'whatsapp' => _conectarWhatsapp,
                              _ => () => _operar(tipo, 'conectar'),
                            },
                      child: Text(
                          _ocupado == tipo ? 'Conectando…' : 'Conectar'))
                else ...[
                  if (tipo == 'whatsapp' && estado != 'conectado')
                    FilledButton(
                        onPressed: libre ? _conectarWhatsapp : null,
                        child: const Text('Vincular con un código')),
                  OutlinedButton(
                      onPressed:
                          libre ? () => _operar(tipo, 'comprobar') : null,
                      child: Text(
                          _ocupado == tipo ? 'Un momento…' : 'Comprobar')),
                  if (tipo == 'whatsapp')
                    OutlinedButton(
                        onPressed:
                            libre ? () => _operar(tipo, 'reiniciar') : null,
                        child: const Text('Reiniciar'))
                  else if (tipo == 'telegram')
                    OutlinedButton(
                        onPressed: libre ? _conectarTelegram : null,
                        child: const Text('Cambiar la clave')),
                  OutlinedButton(
                      onPressed: libre ? () => _limites(c) : null,
                      child: Text(tipo == 'correo'
                          ? 'Límites'
                          : 'Límites y respuesta')),
                  TextButton(
                      onPressed: libre ? () => _desconectar(tipo) : null,
                      child: const Text('Desconectar')),
                ],
              ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const TituloPantalla('Canales de comunicación'),
          actions: [
            IconButton(
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
                onPressed: _servicio == null ? null : _cargar),
          ],
        ),
        body: cuerpoCargado(
          hayEmpresa: _servicio != null,
          error: _error,
          cargado: _datos != null,
          accion: 'cargar los canales',
          reintentar: _cargar,
          cuerpo: () => ListView(
            padding: const EdgeInsets.all(AppSpacing.base),
            children: [
              for (final c in hijas(_datos!, 'canales'))
                _canal(c, _datos!['administra'] == true,
                    {...(_datos!['ia'] as List).cast<String>()}),
            ],
          ),
        ),
      );
}

/// Enseña el código de WhatsApp y espera a que se escanee. El código cambia solo cada pocos segundos.
class _CodigoWhatsapp extends StatefulWidget {
  const _CodigoWhatsapp({required this.servicio});

  final ComunicacionService servicio;

  @override
  State<_CodigoWhatsapp> createState() => _CodigoWhatsappState();
}

class _CodigoWhatsappState extends State<_CodigoWhatsapp> {
  Fila? _estado;
  Object? _error;
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _mirar();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _mirar() async {
    try {
      final e = await widget.servicio.operarCanal('whatsapp', 'comprobar');
      if (!mounted) return;
      setState(() {
        _estado = e;
        _error = null;
      });
      if (e['estado'] == 'conectado') return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
    _reloj = Timer(const Duration(seconds: 4), _mirar);
  }

  @override
  Widget build(BuildContext context) {
    final qr = _estado?['qr'] as String?;
    final listo = _estado?['estado'] == 'conectado';
    return AlertDialog(
      title: const Text('Vincular WhatsApp'),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(listo
              ? 'Vinculado: ${_estado!['cuenta'] ?? 'cuenta conectada'}. El canal sigue apagado hasta que lo actives.'
              : 'En el teléfono de la empresa: WhatsApp › Dispositivos vinculados › Vincular un dispositivo, y escanea el código.'),
          const SizedBox(height: 16),
          if (listo)
            const Icon(Icons.check_circle_outline,
                size: 64, color: AppColors.successDark)
          else if (qr != null)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: Image.memory(base64Decode(qr.split(',').last),
                  width: 260,
                  height: 260,
                  gaplessPlayback: true,
                  semanticLabel: 'Código para vincular WhatsApp'),
            )
          else
            const Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator()),
          if (_error != null)
            Text(mensajeDeRechazo(_error!, 'leer el código'),
                style: const TextStyle(color: AppColors.errorDark)),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar')),
      ],
    );
  }
}
