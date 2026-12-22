#!/usr/bin/env bash
# Programa la copia diaria, la prueba semanal de restauración y la comprobación de salud. Idempotente.
set -euo pipefail
umask 077
BASE=${BASE:-/opt/mantenimientored}
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shortcut: el repositorio inicial es local; no protege de la pérdida del VPS, cambiar RESTIC_REPOSITORY al destino externo antes de abrir.
[ -f "$BASE/copias.clave" ] || openssl rand -hex 32 > "$BASE/copias.clave"
[ -f "$BASE/copias.env" ] || printf 'RESTIC_REPOSITORY=%s\nRESTIC_PASSWORD_FILE=%s\n' "$BASE/copias" "$BASE/copias.clave" > "$BASE/copias.env"

tarea() { # tarea nombre script calendario
  cat > "/etc/systemd/system/$1.service" <<F
[Unit]
Description=MantenimientoRed: $1
After=docker.service
OnFailure=mr-aviso@%n.service
[Service]
Type=oneshot
Environment=HOME=/root
ExecStart=$AQUI/$2
F
  cat > "/etc/systemd/system/$1.timer" <<F
[Unit]
Description=MantenimientoRed: $1
[Timer]
OnCalendar=$3
Persistent=true
[Install]
WantedBy=timers.target
F
  chmod 644 "/etc/systemd/system/$1".{service,timer}
}
# %i es la unidad que ha fallado. Un aviso por unidad cada 6 horas, para no enviar uno cada 15 minutos.
cat > /etc/systemd/system/mr-aviso@.service <<F
[Unit]
Description=MantenimientoRed: aviso de fallo de %i
[Service]
Type=oneshot
ExecStart=$AQUI/avisar.sh %i
F
chmod 644 /etc/systemd/system/mr-aviso@.service
tarea mr-copia copia.sh '*-*-* 02:30:00'
tarea mr-restauracion probar-restauracion.sh 'Sun *-*-* 04:00:00'
tarea mr-salud comprobar.sh '*:0/15'
systemctl daemon-reload
systemctl enable --now mr-copia.timer mr-restauracion.timer mr-salud.timer
