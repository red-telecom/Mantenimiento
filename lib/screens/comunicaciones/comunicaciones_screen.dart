import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/comunicacion_service.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../theme/theme.dart';
import '../settings/configuracion_comun.dart';
import 'contexto.dart';
import 'hilo.dart';
import 'piezas.dart';

/// Una sola bandeja para todos los canales: conversaciones, historial y ficha. En el móvil, de una en una.
class ComunicacionesScreen extends StatefulWidget {
  const ComunicacionesScreen({super.key, this.conversacion});

  final String? conversacion;

  @override
  State<ComunicacionesScreen> createState() => _ComunicacionesScreenState();
}

class _ComunicacionesScreenState extends State<ComunicacionesScreen> {
  ComunicacionService? _servicio;
  String _usuario = '';
  Object? _error;
  Fila? _bandeja;
  final _ficha = ValueNotifier<Fila?>(
      null); // la leen a la vez la columna y la ventana del móvil
  Catalogos? _catalogos;
  final _filtro = <String, String?>{'vista': 'todas'};
  final _busca = TextEditingController();
  int _limite = 50, _peticion = 0, _version = 0;
  bool _verFicha = true, _sinRed = false;
  Timer? _reloj, _espera;
  Map<String, Object?>? _memoria;

  @override
  void initState() {
    super.initState();
    final persona = context.read<AuthProvider>().appUser;
    final empresa = persona?.currentWorkspaceId;
    if (empresa == null) return;
    _usuario = persona!.id;
    _memoria = memoriaDeLista('comunicaciones', _usuario, empresa);
    _filtro.addAll(
        (_memoria!['filtro'] as Map<String, String?>?) ?? const {});
    _busca.text = _filtro['q'] ?? '';
    _servicio = ComunicacionService(empresa);
    _cargar();
    // Solo hacen falta para filtrar y nombrar contratas: si fallan, la bandeja funciona igual.
    IncidenciaService(empresa).catalogos().then((c) {
      if (mounted) setState(() => _catalogos = c);
    }, onError: (_) {});
    _reloj = Timer.periodic(const Duration(seconds: 12), (_) {
      final estado = WidgetsBinding.instance.lifecycleState;
      if (estado == null || estado == AppLifecycleState.resumed) _cargar();
    });
  }

  @override
  void dispose() {
    _memoria?['filtro'] = <String, String?>{..._filtro, 'q': _busca.text};
    _reloj?.cancel();
    _espera?.cancel();
    _busca.dispose();
    _ficha.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final esta = ++_peticion;
    try {
      final b = await _servicio!.bandeja(filtroBandeja(_filtro), _limite);
      // Si mientras tanto se ha cambiado el filtro, manda la última petición.
      if (!mounted || esta != _peticion) return;
      setState(() {
        _bandeja = b;
        _error = null;
        _sinRed = false;
      });
    } catch (e) {
      if (!mounted || esta != _peticion) return;
      setState(() => _bandeja == null ? _error = e : _sinRed = true);
    }
  }

  void _filtra(String clave, String? valor) {
    setState(() {
      _filtro[clave] = valor;
      _limite = 50;
    });
    _cargar();
  }

  void _abrir(String? id) =>
      context.go(id == null ? '/communications' : '/communications?c=$id');

  Future<void> _masFiltros() async {
    final c = _catalogos;
    if (c == null) return;
    final f = {..._filtro};
    Widget campo(StateSetter refrescar, String etiqueta, String clave,
            Map<String?, String> opciones) =>
        desplegable(etiqueta, f[clave], {null: 'Todas', ...opciones},
            (v) => refrescar(() => f[clave] = v));
    await mostrarFormulario(
      context,
      icono: Icons.filter_list,
      titulo: 'Filtrar conversaciones',
      boton: 'Aplicar',
      campos: (_, refrescar) => [
        campo(refrescar, 'Atención', 'estado', atenciones),
        campo(refrescar, 'Persona', 'persona', c.personas),
        campo(refrescar, 'Cuadrilla', 'cuadrilla', {
          for (final k in c.cuadrillas)
            k['id'] as String: k['nombre'] as String,
        }),
        campo(refrescar, 'Contrata', 'contrata', c.contratas),
        desplegable('Zona', f['zona'], opcionesArbol(c.zonas, 'Todas'),
            (v) => refrescar(() => f['zona'] = v)),
      ],
      enviar: () async {
        setState(() {
          _filtro.addAll(f);
          _limite = 50;
        });
        return null;
      },
      luego: _cargar,
    );
  }

  static const _claves = ['estado', 'persona', 'cuadrilla', 'contrata', 'zona'];

  Widget _lista() {
    final b = _bandeja!, contadores = (b['contadores'] as Map);
    final filas = hijas(b, 'conversaciones');
    final total = contadores['total'] as int;
    final puestos = _claves.where((k) => _filtro[k] != null).length;
    Widget ficha(String texto, bool elegida, VoidCallback alElegir) =>
        ChoiceChip(
            label: Text(texto),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            selected: elegida,
            onSelected: (_) => alElegir());
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _busca,
                  decoration: const InputDecoration(
                      labelText: 'Buscar',
                      hintText: 'Nombre, teléfono o texto',
                      isDense: true,
                      prefixIcon: Icon(Icons.search)),
                  onChanged: (v) {
                    _espera?.cancel();
                    _espera = Timer(const Duration(milliseconds: 400),
                        () {
                      if (mounted) _filtra('q', v);
                    });
                  },
                ),
              ),
              IconButton(
                  tooltip: puestos == 0
                      ? 'Más filtros'
                      : 'Más filtros: $puestos puestos',
                  icon: Badge(
                      isLabelVisible: puestos > 0,
                      label: Text('$puestos'),
                      child: const Icon(Icons.filter_list)),
                  onPressed: _catalogos == null ? null : _masFiltros),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final v in vistasBandeja.entries)
                ficha('${v.value} ${contadores[v.key] ?? 0}',
                    _filtro['vista'] == v.key, () => _filtra('vista', v.key)),
              for (final c in nombresCanal.entries)
                ficha(
                    c.value,
                    _filtro['canal'] == c.key,
                    () => _filtra(
                        'canal', _filtro['canal'] == c.key ? null : c.key)),
            ]),
          ],
        ),
      ),
      if (_sinRed)
        Semantics(
          liveRegion: true,
          child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text('Sin conexión: la lista puede no estar al día.',
                  style: TextStyle(color: AppColors.errorDark))),
        ),
      const Divider(height: 1),
      Expanded(
        child: filas.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Text(
                      (contadores['todas'] ?? 0) == 0
                          ? 'Todavía no hay conversaciones. Aparecerán cuando alguien escriba por un canal activo.'
                          : 'Ninguna conversación coincide con el filtro.',
                      textAlign: TextAlign.center),
                ),
              )
            : ListView.separated(
                itemCount: filas.length + 1,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, n) => n < filas.length
                    ? _fila(filas[n])
                    : Padding(
                        padding: const EdgeInsets.all(8),
                        child: filas.length < total
                            ? TextButton(
                                onPressed: () {
                                  setState(() => _limite += 50);
                                  _cargar();
                                },
                                child: Text(
                                    'Se ven ${filas.length} de $total. Ver más'))
                            : Text(
                                total == 1
                                    ? '1 conversación'
                                    : '$total conversaciones',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.caption),
                      ),
              ),
      ),
    ]);
  }

  Widget _fila(Fila c) {
    final sinLeer = c['sin_leer'] as int;
    final ultimo = (c['ultimo'] as Map?)?.cast<String, dynamic>();
    final grosor = sinLeer > 0 ? FontWeight.w700 : FontWeight.w500;
    return ListTile(
      selected: c['id'] == widget.conversacion,
      selectedTileColor: AppColors.primarySurface,
      onTap: () => _abrir(c['id'] as String),
      title: Row(children: [
        Expanded(
          child: Text(c['nombre'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: grosor)),
        ),
        Text(momentoCorto(c['ultimo_en']), style: AppTextStyles.caption),
      ]),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (ultimo != null) ...[
              Icon(iconoCanal(ultimo['canal']),
                  size: 14,
                  semanticLabel: nombresCanal[ultimo['canal']]),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(vistaPrevia(ultimo),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (sinLeer > 0)
              Badge(label: Text('$sinLeer sin leer')),
          ]),
          const SizedBox(height: 2),
          EstadoAtencion(c),
        ],
      ),
    );
  }

  Widget _contexto() => ValueListenableBuilder(
        valueListenable: _ficha,
        builder: (_, ficha, __) =>
            ficha == null || ficha['id'] != widget.conversacion
                ? const Center(child: CircularProgressIndicator())
                : ContextoConversacion(
                    servicio: _servicio!,
                    ficha: ficha,
                    contratas: _catalogos?.contratas ?? const {},
                    luego: _recargar),
      );

  /// La lista se vuelve a leer solo si la conversación abierta ha cambiado.
  void _alCambiar(Fila ficha) {
    _ficha.value = ficha;
    final fila = hijas(_bandeja!, 'conversaciones')
        .where((c) => c['id'] == ficha['id'])
        .firstOrNull;
    if (fila != null &&
        const ['sin_leer', 'atencion', 'responsable_id', 'ultimo_en', 'nombre']
            .any((k) => fila[k] != ficha[k])) {
      _cargar();
    }
  }

  /// Tras un cambio en la ficha se vuelve a leer la conversación entera.
  Future<void> _recargar() async {
    setState(() => _version++);
    await _cargar();
  }

  Widget _hilo({required bool movil, required bool lateral}) =>
      HiloConversacion(
        key: ValueKey(widget.conversacion),
        servicio: _servicio!,
        usuario: _usuario,
        id: widget.conversacion!,
        version: _version,
        alCambiar: _alCambiar,
        alSalir: () {
          _abrir(null);
          _cargar();
        },
        volver: movil ? () => _abrir(null) : null,
        verContexto: lateral
            ? () => setState(() => _verFicha = !_verFicha)
            : () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => FractionallySizedBox(
                      heightFactor: 0.9, child: _contexto()),
                ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, espacio) {
        final movil = espacio.maxWidth < AppBreakpoints.compact;
        final lateral = espacio.maxWidth >= 1050;
        final abierta = widget.conversacion != null;
        return PopScope(
          // En el móvil, atrás vuelve a la lista con sus filtros.
          canPop: !(movil && abierta),
          onPopInvokedWithResult: (hecho, _) {
            if (!hecho) _abrir(null);
          },
          child: Scaffold(
            appBar: movil && abierta
                ? null
                : AppBar(
                    title: const Text('Comunicaciones'),
                    actions: [
                      if (_servicio != null &&
                          context
                              .read<AuthProvider>()
                              .effectivePermissions
                              .hasModuleAccess('channels_admin', 'read'))
                        IconButton(
                            tooltip: 'Canales de comunicación',
                            icon: const Icon(Icons.settings_outlined),
                            onPressed: () => context.go('/settings/channels')),
                      IconButton(
                          tooltip: 'Actualizar',
                          icon: const Icon(Icons.refresh),
                          onPressed: _servicio == null ? null : _recargar),
                    ],
                  ),
            body: cuerpoCargado(
              hayEmpresa: _servicio != null,
              error: _error,
              cargado: _bandeja != null,
              accion: 'cargar las conversaciones',
              reintentar: _cargar,
              cuerpo: () => movil
                  // La lista sigue viva debajo: al volver conserva filtros y posición.
                  ? Stack(fit: StackFit.expand, children: [
                      Offstage(offstage: abierta, child: _lista()),
                      if (abierta) _hilo(movil: true, lateral: false),
                    ])
                  : Row(children: [
                      SizedBox(width: lateral ? 340 : 300, child: _lista()),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: abierta
                            ? _hilo(movil: false, lateral: lateral)
                            : const Center(
                                child: Text('Elige una conversación.')),
                      ),
                      if (abierta && lateral && _verFicha) ...[
                        const VerticalDivider(width: 1),
                        SizedBox(width: 300, child: _contexto()),
                      ],
                    ]),
            ),
          ),
        );
      });
}
