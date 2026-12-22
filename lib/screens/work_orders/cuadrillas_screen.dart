import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/supabase/incidencia_service.dart';
import '../../services/supabase/zona_service.dart';
import '../../utils/user_facing_error.dart';
import '../../widgets/forms/stacked_field.dart';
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
    final antes = c == null ? <String>{} : miembrosDe(c);
    final personas = {...antes};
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Disponible para asignar'),
          value: activa,
          onChanged: (v) => refrescar(() => activa = v),
        ),
      ],
      enviar: () async {
        if (nombre.text.trim().isEmpty) return 'Escribe un nombre.';
        await _servicio!.guardarCuadrilla(
          c?['id'] as String?,
          {
            'nombre': nombre.text.trim(),
            'vendor_id': contrata,
            'activa': activa,
          },
          quitar: antes.difference(personas),
          poner: personas.difference(antes),
        );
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
