import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/forms/stacked_field.dart';
import '../incidencias/piezas.dart';
import '../settings/configuracion_comun.dart';

/// Cuadrillas propias y de contratas. Quien va en una ve las órdenes que se le asignan.
class CuadrillasScreen extends StatefulWidget {
  const CuadrillasScreen({super.key});

  @override
  State<CuadrillasScreen> createState() => _CuadrillasScreenState();
}

class _CuadrillasScreenState extends State<CuadrillasScreen> {
  IncidenciaService? _servicio;
  Object? _error;
  bool _gestiona = false;
  Catalogos? _catalogos;

  @override
  void initState() {
    super.initState();
    final empresa = context.read<AuthProvider>().appUser?.currentWorkspaceId;
    if (empresa != null) {
      _servicio = IncidenciaService(empresa);
      _cargar();
    }
  }

  Future<void> _cargar() async {
    try {
      final (g, c) =
          await (_servicio!.gestiona(), _servicio!.catalogos()).wait;
      if (!mounted) return;
      setState(() {
        _error = null;
        _gestiona = g;
        _catalogos = c;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _editar([Fila? c]) {
    final nombre = TextEditingController(text: c?['nombre'] as String?);
    var contrata = c?['vendor_id'] as String?;
    var activa = c?['activa'] as bool? ?? true;
    final horas = TextEditingController(
        text: '${c?['horas_dia'] ?? 8}'.replaceFirst('.', ','));
    final vehiculo = TextEditingController(text: c?['vehiculo'] as String?);
    final personas = {...miembrosDe(c ?? {})};
    final zonas = {...relacion(c ?? {}, 'cuadrilla_zonas', 'zona_id')};
    final habilidades = {
      ...relacion(c ?? {}, 'cuadrilla_habilidades', 'skill_id')
    };
    return mostrarFormulario(
      context,
      icono: Icons.groups_outlined,
      titulo: c == null ? 'Nueva cuadrilla' : 'Editar cuadrilla',
      boton: c == null ? 'Crear' : 'Guardar',
      campos: (_, refrescar) => [
        StackedField(
            label: 'Nombre',
            child: TextField(controller: nombre, autofocus: true)),
        desplegable('Contrata', contrata,
            {null: 'Personal propio', ..._catalogos!.contratas},
            (v) => contrata = v),
        StackedField(
          label: 'Personas',
          child: Column(children: [
            for (final p in _catalogos!.personas.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.value),
                value: personas.contains(p.key),
                onChanged: (v) => refrescar(() => v == true
                    ? personas.add(p.key!)
                    : personas.remove(p.key)),
              ),
          ]),
        ),
        StackedField(
            label: 'Horas de trabajo al día',
            child: TextField(
                controller: horas,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true))),
        StackedField(
            label: 'Vehículo', child: TextField(controller: vehiculo)),
        StackedField(
          label: 'Zonas (ninguna marcada: trabaja en todas)',
          child: elegirVarias(
              opcionesArbol(_catalogos!.zonas, '')..remove(null),
              zonas,
              refrescar),
        ),
        if (_catalogos!.habilidades.isNotEmpty)
          StackedField(
            label: 'Habilidades',
            child: elegirVarias(
                _catalogos!.habilidades, habilidades, refrescar),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Disponible para asignar'),
          value: activa,
          onChanged: (v) => refrescar(() => activa = v),
        ),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe un nombre.';
        final jornada = double.tryParse(horas.text.trim().replaceFirst(',', '.'));
        if (jornada == null || jornada <= 0 || jornada > 24) {
          return 'Indica las horas de trabajo al día.';
        }
        final s = _servicio!;
        final id = await s.guardarCuadrilla(c?['id'] as String?, {
          'nombre': nombre.text.trim(),
          'vendor_id': contrata,
          'activa': activa,
          'horas_dia': jornada,
          'vehiculo': oNulo(vehiculo),
        });
        for (final (tabla, campo, ahora) in [
          ('cuadrilla_miembros', 'user_id', personas),
          ('cuadrilla_zonas', 'zona_id', zonas),
          ('cuadrilla_habilidades', 'skill_id', habilidades),
        ]) {
          await s.relacionar(tabla, 'cuadrilla_id', id, campo,
              relacion(c ?? {}, tabla, campo), ahora);
        }
        return null;
      },
      luego: _cargar,
    );
  }

  Widget _fila(Fila c) {
    final personas = [
      for (final p in miembrosDe(c)) _catalogos!.personas[p] ?? 'No disponible'
    ]..sort();
    return ListTile(
      leading: const Icon(Icons.groups_outlined),
      title: Text(c['nombre'] as String),
      subtitle: Text([
        c['vendor_id'] == null
            ? 'Personal propio'
            : _catalogos!.contratas[c['vendor_id']] ?? 'Contrata no disponible',
        personas.isEmpty ? 'Sin personas' : personas.join(', '),
        if (c['vehiculo'] != null) c['vehiculo'],
        for (final z in relacion(c, 'cuadrilla_zonas', 'zona_id'))
          nombreDe(_catalogos!.zonas, z),
        for (final h in relacion(c, 'cuadrilla_habilidades', 'skill_id'))
          _catalogos!.habilidades[h] ?? 'Habilidad no disponible',
        if (c['activa'] != true) 'No disponible',
      ].join(' · ')),
      trailing: _gestiona ? const Icon(Icons.edit_outlined) : null,
      onTap: _gestiona ? () => _editar(c) : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Cuadrillas')),
        body: _error != null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(UserFacingError.uiMessage(_error,
                      action: 'cargar las cuadrillas')),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: _cargar, child: const Text('Reintentar')),
                ]),
              )
            : _catalogos == null
                ? const Center(child: CircularProgressIndicator())
                : listaConAcciones(
                    _catalogos!.cuadrillas,
                    _fila,
                    'Todavía no hay cuadrillas.',
                    [
                      if (_gestiona)
                        FilledButton.icon(
                            icon: const Icon(Icons.add),
                            label: const Text('Cuadrilla'),
                            onPressed: _editar),
                    ],
                  ),
      );
}
