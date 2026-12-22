# Base de conocimiento — Mantenimiento Fibraport

## ADR-0001 · Infraestructura y dominio (2026-12-16)

**Estado:** VPS activo y vacío según Carlos el 22/12/2026; dominio adquirido. Identidad, recursos y acceso todavía no verificados. DEC-014 actualiza la estrategia de entornos.

### Identificación
- Proyecto: Mantenimiento Fibraport / Mantenimiento Red.
- Repositorio: https://github.com/red-telecom/Mantenimiento
- Base tecnológica heredada: FieldFleet (Flutter/Dart y Supabase/PostgreSQL).
- Dominio principal: `mantenimientored.es`.
- Subdominio previsto (pendiente de DNS): `api.mantenimientored.es`. No crear `staging.mantenimientored.es` ni otro entorno intermedio por DEC-014.
- La administración de Supabase Studio se mantendrá privada mediante VPN, sin exposición pública directa.

### Infraestructura acordada
- Ubuntu Server 24.04 LTS x86-64, limpio, sin panel preinstalado.
- Dimensionamiento recomendado: 8 vCPU, 16 GB RAM y 200 GB NVMe o superior; 4 vCPU y 8 GB como punto de partida alternativo. La configuración realmente contratada se confirmará tras la activación.
- Docker Engine + Compose; Supabase autohospedado, PostgreSQL, Auth, REST, Storage, Realtime y funciones Edge.
- Caddy para HTTPS y proxy inverso; Flutter Web como frontend.
- NetBird para administración privada; backups externos cifrados (Restic, sujeto a validar el destino y la restauración); monitorización y comprobaciones de salud.
- GitHub Actions para CI/CD con despliegue controlado, comprobaciones y rollback.
- No se prevé instalar Plesk, cPanel, MySQL, PHP ni Ploi en el despliegue inicial.

### DEC-014 · Instalación directa en el VPS definitivo (22/12/2026)

**Decisión vigente DEC-014 (22/12/2026):** Carlos confirma VPS activado, vacío, uso y operación internos de Fibraport. Se autoriza la instalación inicial directamente en el VPS definitivo en estado preoperativo, sin otro entorno de laboratorio/staging/preproducción ni piloto separado. CI y pruebas sintéticas en la instalación definitiva, acceso restringido y verificación de restauración siguen siendo obligatorios. No habilitar usuarios ni datos reales hasta la aceptación final «listo para producir». Claude Code preparará el acceso SSH/MCP dedicado; todavía no está verificado. No se autoriza por inferencia acceder a otros servidores, adquirir servicios, transferir datos ni modificar infraestructura ajena.

### Próximo hito: acceso e instalación definitiva
1. Claude Code configura acceso SSH/MCP dedicado y autorizado, verifica la identidad del VPS con el propietario, recursos, ubicación y ausencia de cargas/datos útiles. No registrar credenciales ni datos de administración en Git.
2. Actualizar y endurecer el sistema; configurar firewall, acceso SSH con claves y VPN privada.
3. Revisar y actualizar de forma controlada las imágenes y scripts de `deployment/mantenimientored/`; validar migraciones, secretos y permisos.
4. Configurar DNS y TLS de los dominios previstos.
5. Desplegar frontend/backend directamente en el VPS definitivo preoperativo, acceso restringido. Probar con datos sintéticos y credenciales de prueba; retirar fixtures/usuarios de prueba de forma controlada y verificar que no queden accesos antes de activar usuarios reales.
6. Programar copias externas, probar restauración, monitorizar y documentar el procedimiento de rollback.
7. Validar requisitos de Fibraport antes de habilitar usuarios reales.

### Criterios de seguridad y licencia
- Nunca guardar en Git contraseñas, tokens, claves, IPs de administración, copias de base de datos o datos de clientes. Mantener la configuración sensible fuera del repositorio.
- No considerar operativo ningún entorno por la mera adquisición del dominio o del VPS.
- El repositorio original se distribuye bajo Elastic License 2.0. Antes de ofrecerlo como servicio alojado o gestionado para terceros, confirmar la compatibilidad del uso previsto con la licencia y, si corresponde, obtener autorización comercial.
- El proveedor, IP, recursos efectivos, destino de backup y arquitectura definitiva de producción se registrarán cuando se verifiquen.

**Estado al cierre del 16/12/2026:** dominio comprado; VPS en espera de activación. Sin despliegue, DNS ni SSL verificados.

**Estado al 22/12/2026:** VPS activo/vacío y operador interno confirmados por Carlos; acceso por Claude Code/MCP aún pendiente. No hay instalación, DNS, TLS ni restauración acreditados. La instalación inicial está autorizada en el VPS definitivo; no equivale a aprobación de apertura real.

**Estado tras la instalación del 22/12/2026:** servidor verificado con Ubuntu 26.04 LTS (se conserva: versión con soporte largo y repositorio oficial de Docker), 4 vCPU, 8 GB y 75 GB, el punto de partida mínimo previsto. DNS, TLS, cortafuegos y restauración local acreditados. Se usa Envoy, la puerta de enlace por defecto de Supabase, en lugar de Kong. Pendientes: VPN propia y destino externo de copias.
