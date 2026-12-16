# Base de conocimiento — Mantenimiento Fibraport

## ADR-0001 · Infraestructura y dominio (2026-12-16)

**Estado:** decisión de arquitectura inicial; VPS contratado y pendiente de activación. Dominio adquirido, confirmado por Carlos.

### Identificación
- Proyecto: Mantenimiento Fibraport / Mantenimiento Red.
- Repositorio: https://github.com/red-telecom/Mantenimiento
- Base tecnológica heredada: FieldFleet (Flutter/Dart y Supabase/PostgreSQL).
- Dominio principal: `mantenimientored.es`.
- Subdominios previstos (pendientes de DNS): `api.mantenimientored.es` y `staging.mantenimientored.es`.
- La administración de Supabase Studio se mantendrá privada mediante VPN, sin exposición pública directa.

### Infraestructura acordada
- Ubuntu Server 24.04 LTS x86-64, limpio, sin panel preinstalado.
- Dimensionamiento recomendado: 8 vCPU, 16 GB RAM y 200 GB NVMe o superior; 4 vCPU y 8 GB como punto de partida alternativo. La configuración realmente contratada se confirmará tras la activación.
- Docker Engine + Compose; Supabase autohospedado, PostgreSQL, Auth, REST, Storage, Realtime y funciones Edge.
- Caddy para HTTPS y proxy inverso; Flutter Web como frontend.
- NetBird para administración privada; backups externos cifrados (Restic, sujeto a validar el destino y la restauración); monitorización y comprobaciones de salud.
- GitHub Actions para CI/CD con despliegue controlado, comprobaciones y rollback.
- No se prevé instalar Plesk, cPanel, MySQL, PHP ni Ploi en el despliegue inicial.

### Próximo hito: activación y despliegue
1. Confirmar recursos contratados, acceso SSH y ubicación del VPS.
2. Actualizar y endurecer el sistema; configurar firewall, acceso SSH con claves y VPN privada.
3. Revisar y actualizar de forma controlada las imágenes y scripts de `deployment/`; validar migraciones, secretos y permisos.
4. Configurar DNS y TLS de los dominios previstos.
5. Desplegar y comprobar el frontend y el backend; establecer separación de datos, credenciales y configuración entre pruebas y producción.
6. Programar copias externas, probar restauración, monitorizar y documentar el procedimiento de rollback.
7. Validar requisitos de Fibraport antes de habilitar usuarios reales.

### Criterios de seguridad y licencia
- Nunca guardar en Git contraseñas, tokens, claves, IPs de administración, copias de base de datos o datos de clientes. Mantener la configuración sensible fuera del repositorio.
- No considerar operativo ningún entorno por la mera adquisición del dominio o del VPS.
- El repositorio original se distribuye bajo Elastic License 2.0. Antes de ofrecerlo como servicio alojado o gestionado para terceros, confirmar la compatibilidad del uso previsto con la licencia y, si corresponde, obtener autorización comercial.
- El proveedor, IP, recursos efectivos, destino de backup y arquitectura definitiva de producción se registrarán cuando se verifiquen.

**Estado al cierre del 16/12/2026:** dominio comprado; VPS en espera de activación. Sin despliegue, DNS ni SSL verificados.
