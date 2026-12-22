<p align="center"><img src="assets/images/logo_icon.png" alt="" width="88" /></p>
<h1 align="center">MantenimientoRed</h1>
<p align="center">Mantenimiento de infraestructura de fibra. Herramienta interna de Fibraport.</p>

Una sola aplicación Flutter (web, Android, iOS y escritorio) sobre Supabase instalado en servidor propio.
Estado del proyecto: [BLUEPRINT](BLUEPRINT.md), [hoja de ruta](roadmap.md), [tareas](docs/BACKLOG.md) y [cambios](CHANGELOG.md).

## Desarrollo

Hacen falta el SDK de Flutter, la CLI de Supabase y Docker o Podman.

```bash
flutter pub get
supabase start
supabase migration up --local
flutter run -d chrome --dart-define=SUPABASE_ANON_KEY=clave-anon-local
```

`scripts/create_local_demo_user.sh` crea una cuenta desechable, solo en local. Más detalle en [docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md).

Antes de subir cambios:

```bash
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
tool/comprobar_marca.sh
```

## Instalación

[`deployment/mantenimientored/`](deployment/mantenimientored/): instalación, comprobaciones, copias cifradas, restauración, correo y publicación web.

## Estructura

```text
lib/                          Aplicación Flutter
supabase/                     Migraciones, funciones, plantillas de correo y pruebas de permisos
deployment/mantenimientored/  Instalación en servidor
plugins/room_scan/            Complemento nativo de escaneo
test/                         Pruebas
docs/                         Documentación y decisiones
```

## Seguridad

El repositorio es público: ni secretos, ni datos reales, ni detalles del servidor. Cómo avisar de un fallo: [SECURITY.md](SECURITY.md).

## Licencia y autoría

MantenimientoRed es una **versión modificada** por Fibraport de FieldFleet, © 2026 Taskfleet AI Inc., distribuido bajo la
[Elastic License 2.0](LICENSE). Fibraport ha cambiado, entre otras cosas, la identidad, el idioma, los permisos, el despliegue y los
módulos disponibles. La licencia no permite ofrecer el software a terceros como servicio alojado o gestionado, ni retirar sus avisos.
Taskfleet AI Inc. no participa en MantenimientoRed ni lo respalda.
