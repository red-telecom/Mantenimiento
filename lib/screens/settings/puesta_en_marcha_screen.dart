import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../providers/auth_provider.dart';
import '../../theme/theme.dart';
import 'configuracion_comun.dart';

/// Centro de puesta en marcha (MR-047). El servidor comprueba la configuración que ya existe; aquí solo se muestra
/// y se enlaza a la pantalla donde se cambia. No hay nada que marcar a mano.
class PuestaEnMarchaScreen extends StatefulWidget {
  const PuestaEnMarchaScreen({super.key, this.cargar});

  /// Solo para las pruebas.
  final Future<List<Map<String, dynamic>>> Function()? cargar;

  @override
  State<PuestaEnMarchaScreen> createState() => _PuestaEnMarchaScreenState();
}

class _PuestaEnMarchaScreenState extends State<PuestaEnMarchaScreen> {
  List<Map<String, dynamic>>? _requisitos;
  String? _error;
  String? _empresa;
  bool _cargando = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.cargar != null) {
      if (_requisitos == null && _error == null && !_cargando) _cargar();
      return;
    }
    final empresa = context.watch<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa == null || empresa == _empresa) return;
    _empresa = empresa;
    _requisitos = null;
    _cargar();
  }

  Future<List<Map<String, dynamic>>> _pedir() async {
    final filas = await Supabase.instance.client
        .rpc('puesta_en_marcha', params: {'p_workspace': _empresa});
    return (filas as List).cast<Map<String, dynamic>>();
  }

  Future<void> _cargar() async {
    final empresa = _empresa;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final filas = await (widget.cargar ?? _pedir)();
      if (mounted && empresa == _empresa) setState(() => _requisitos = filas);
    } catch (e) {
      // Sin datos frescos no se enseña un estado antiguo como si fuera el actual.
      if (mounted && empresa == _empresa) {
        setState(() {
          _requisitos = null;
          _error = e is PostgrestException && e.code == '42501'
              ? e.message
              : mensajeDeRechazo(e, 'comprobar la puesta en marcha');
        });
      }
    } finally {
      if (mounted && empresa == _empresa) setState(() => _cargando = false);
    }
  }

  Future<void> _abrir(String ruta) async {
    await context.push(ruta);
    if (mounted) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final requisitos = _requisitos;
    return Scaffold(
      appBar: AppBar(title: const Text('Puesta en marcha')),
      body: requisitos == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(AppSpacing.base),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton(
                            onPressed: _cargar,
                            child: const Text('Reintentar')),
                      ]),
                    ),
            )
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.base),
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _contenido(requisitos)),
                  ),
                ),
              ],
            ),
    );
  }

  List<Widget> _contenido(List<Map<String, dynamic>> requisitos) {
    final textos = Theme.of(context).textTheme;
    final necesarios = requisitos.where((r) => r['obligatorio'] == true);
    int cuantos(String estado) =>
        necesarios.where((r) => r['estado'] == estado).length;
    final pendientes = cuantos('pendiente');
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          'Imprescindible: ${cuantos('cumplido')} comprobados, $pendientes pendientes y ${cuantos('manual')} a comprobar a mano.',
          style: textos.titleMedium,
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      const Text(
          'Cumplido significa que la configuración existe, no que sus valores sean los correctos. Abrir esta pantalla no activa nada.'),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _cargando ? null : _cargar,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Volver a comprobar'),
        ),
      ),
      for (final (i, r) in requisitos.indexed) ...[
        if (i == 0 || requisitos[i - 1]['grupo'] != r['grupo'])
          Padding(
            padding: const EdgeInsets.only(
                top: AppSpacing.lg, bottom: AppSpacing.sm),
            child: Semantics(
                header: true,
                child: Text(r['grupo'] as String, style: textos.titleMedium)),
          ),
        _requisito(r),
      ],
    ];
  }

  Widget _requisito(Map<String, dynamic> r) {
    final textos = Theme.of(context).textTheme;
    final opcional = r['obligatorio'] != true;
    final (icono, color, estado) = switch (r['estado']) {
      'cumplido' => (Icons.check_circle, AppColors.successDark, 'Cumplido'),
      'manual' => (
          Icons.front_hand_outlined,
          AppColors.textSecondary,
          'A comprobar a mano'
        ),
      _ => opcional
          ? (
              Icons.radio_button_unchecked,
              AppColors.textSecondary,
              'Sin completar (opcional)'
            )
          : (Icons.error_outline, AppColors.errorDark, 'Pendiente'),
    };
    final ruta = r['ruta'] as String?;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r['titulo'] as String, style: textos.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Row(children: [
            Icon(icono, size: 18, color: color),
            const SizedBox(width: AppSpacing.xs),
            Flexible(child: Text('$estado · ${r['detalle']}')),
          ]),
          const SizedBox(height: AppSpacing.xs),
          Text(r['porque'] as String, style: textos.bodySmall),
          if (ruta != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _abrir(ruta),
                child: Text('Abrir',
                    semanticsLabel: 'Abrir: ${r['titulo']}'),
              ),
            ),
        ]),
      ),
    );
  }
}
