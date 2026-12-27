import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../services/supabase/incidencia_service.dart';
import '../../../services/supabase/informe_service.dart';
import '../../../services/supabase/zona_service.dart';
import '../../../theme/theme.dart';
import '../../../utils/budget_export_io.dart'
    if (dart.library.html) '../../../utils/budget_export_web.dart' as descarga;
import '../../../utils/user_facing_error.dart';
import '../../incidencias/piezas.dart';
import '../../settings/configuracion_comun.dart';

/// Trabajos, material, calidad y auditoría, con descarga y acceso al origen de cada fila (MR-045).
class InformesOperativos extends StatefulWidget {
  const InformesOperativos({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  State<InformesOperativos> createState() => _InformesOperativosState();
}

class _InformesOperativosState extends State<InformesOperativos> {
  late final _servicio = InformeService(widget.workspaceId);
  Catalogos? _catalogos;
  String? _cual, _contrata, _zona, _dias = '30';
  List<Fila>? _filas;
  Object? _error;
  bool _cargando = false;

  /// shortcut: en pantalla las 200 primeras; el CSV lleva todas.
  static const _enPantalla = 200;

  Future<void> _cargar() async {
    final cual = _cual;
    if (cual == null) {
      // Lo que estuviera cargando se descarta: sin esto quedaba girando.
      setState(() {
        _cargando = false;
        _error = null;
      });
      return;
    }
    final pedido = (cual, _contrata, _zona, _dias);
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      _catalogos ??= await IncidenciaService(widget.workspaceId).catalogos();
      final hoy = DateTime.now();
      final filas = await _servicio.informe(cual,
          desde: hoy.subtract(Duration(days: int.parse(_dias!))),
          hasta: hoy,
          contrata: _contrata,
          zona: _zona);
      if (!mounted || pedido != (_cual, _contrata, _zona, _dias)) return;
      setState(() {
        _filas = filas;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _cargando = false;
      });
    }
  }

  void _elegir(VoidCallback cambio) {
    setState(() {
      cambio();
      _filas = null;
    });
    _cargar();
  }

  String _nombre(Object? id) {
    final c = _catalogos!;
    if (id == null) return '';
    return c.contratas[id] ??
        c.personas[id] ??
        [...c.cuadrillas, ...c.zonas, ...c.tipos]
            .where((f) => f['id'] == id)
            .firstOrNull?['nombre'] as String? ??
        'No disponible';
  }

  Future<void> _exportar() => aplicarCambio(
      context,
      () => descarga.exportCsv(
          '\uFEFF${const ListToCsvConverter(fieldDelimiter: ';').convert(tablaInforme(_cual!, _filas!, _nombre))}',
          '$_cual-${fechaIso(DateTime.now())}.csv',
          informes[_cual]!),
      'exportar el informe',
      luego: () async {});

  /// Adónde lleva cada fila.
  String? _origen(Fila f) => f['orden_id'] != null
      ? '/work-orders/${_cual == 'partidas' ? 'review/' : ''}${f['orden_id']}'
      : _cual == 'saldos' || _cual == 'materiales'
          ? '/inventory?tab=delivered'
          : null;

  Widget _filtro(String texto, String? valor, Map<String?, String> opciones,
          ValueChanged<String?> alCambiar) =>
      SizedBox(
          width: 260, child: desplegable(texto, valor, opciones, alCambiar));

  @override
  Widget build(BuildContext context) {
    final permisos = context.watch<AuthProvider>().effectivePermissions;
    final visibles = {
      for (final i in informes.entries)
        if (permisos.hasModuleAccess(moduloDeInforme[i.key]!, 'read'))
          i.key: i.value,
    };
    if (visibles.isEmpty) return const SizedBox.shrink();
    final tabla =
        _filas == null ? null : tablaInforme(_cual!, _filas!, _nombre);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.base),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
            header: true,
            child: Text('Trabajos, material y calidad',
                style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: AppSpacing.sm),
        Wrap(spacing: 12, runSpacing: 12, children: [
          _filtro('Informe', _cual, {null: 'Elige un informe', ...visibles},
              (v) => _elegir(() => _cual = v)),
          if (_cual != null && _cual != 'saldos')
            _filtro(
                'Periodo',
                _dias,
                const {
                  '7': 'Últimos 7 días',
                  '30': 'Últimos 30 días',
                  '90': 'Últimos 90 días',
                  '365': 'Último año',
                },
                (v) => _elegir(() => _dias = v)),
          if (_catalogos != null && _cual != null && _cual != 'auditoria')
            _filtro(
                'Contrata',
                _contrata,
                {null: 'Todas', ..._catalogos!.contratas},
                (v) => _elegir(() => _contrata = v)),
          if (_catalogos != null &&
              const {'trabajos', 'materiales', 'calidad', 'partidas'}
                  .contains(_cual))
            _filtro(
                'Zona',
                _zona,
                {
                  null: 'Todas',
                  for (final z in _catalogos!.zonas)
                    z['id'] as String: nombreDe(_catalogos!.zonas, z['id']),
                },
                (v) => _elegir(() => _zona = v)),
        ]),
        if (_cargando)
          const Padding(
              padding: EdgeInsets.all(AppSpacing.base),
              child: Center(child: CircularProgressIndicator())),
        if (_error != null) ...[
          Semantics(
              liveRegion: true,
              child: Text(UserFacingError.uiMessage(_error,
                  action: 'cargar el informe'))),
          TextButton(onPressed: _cargar, child: const Text('Reintentar')),
        ],
        if (tabla != null && !_cargando) ...[
          const SizedBox(height: AppSpacing.sm),
          if (_cual == 'partidas')
            const Text(
                'Sirve para revisar y conciliar; no es el fichero que se envía al destinatario.'),
          if (_filas!.isEmpty)
            const Text('No hay nada con esos filtros.')
          else ...[
            Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(_filas!.length > _enPantalla
                      ? '${_filas!.length} filas; aquí las $_enPantalla primeras'
                      : '${_filas!.length} filas'),
                  OutlinedButton.icon(
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Descargar CSV'),
                      onPressed: _exportar),
                ]),
            for (var i = 0; i < _filas!.length && i < _enPantalla; i++)
              _fila(tabla[0], tabla[i + 1], _origen(_filas![i])),
          ],
        ],
      ]),
    );
  }

  Widget _fila(List<String> cabecera, List<String> celdas, String? origen) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(celdas.take(2).where((c) => c.isNotEmpty).join(' · ')),
        subtitle: Text([
          for (var i = 2; i < celdas.length; i++)
            // Los volcados de antes y después solo van en el CSV.
            if (celdas[i].isNotEmpty &&
                !const {'Antes', 'Después', 'Identificador'}
                    .contains(cabecera[i]))
              '${cabecera[i]}: ${celdas[i]}',
        ].join(' · ')),
        trailing: origen == null ? null : const Icon(Icons.chevron_right),
        onTap: origen == null ? null : () => context.go(origen),
      );
}
