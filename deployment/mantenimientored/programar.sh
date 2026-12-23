#!/usr/bin/env bash
# Programa la copia diaria, la prueba semanal de restauración, la comprobación de salud, los avisos por correo, las tareas de IA y la lectura de PDF escaneados. Idempotente.
set -euo pipefail
umask 077
command -v tesseract pdftoppm > /dev/null || apt-get install -y -q --no-install-recommends tesseract-ocr tesseract-ocr-spa poppler-utils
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
tarea mr-reconocer reconocer.sh '*:*:20' # PDF escaneados de la biblioteca técnica
tarea mr-correos correos.sh '*:*:40'
tarea mr-ia ia.sh '*:0/5' # costes pendientes, cambio de moneda, catálogos y vectores
# Mensajes de los canales: recibe de Telegram, vigila WhatsApp y vacía las colas, sin parar.
if [ -e /etc/systemd/system/mr-telegram.service ]; then systemctl disable --now mr-telegram.service; rm /etc/systemd/system/mr-telegram.service; fi
cat > /etc/systemd/system/mr-comunicaciones.service <<F
[Unit]
Description=MantenimientoRed: comunicaciones
After=docker.service
[Service]
Environment=HOME=/root
ExecStart=$AQUI/comunicaciones.sh
Restart=on-failure
RestartSec=30
[Install]
WantedBy=multi-user.target
F
chmod 644 /etc/systemd/system/mr-comunicaciones.service
systemctl daemon-reload
systemctl enable mr-comunicaciones.service
systemctl restart mr-comunicaciones.service
systemctl enable --now mr-copia.timer mr-restauracion.timer mr-salud.timer mr-reconocer.timer mr-correos.timer mr-ia.timer
