#!/usr/bin/env bash
# Avisa por correo de que ha fallado una tarea programada. Lo lanza systemd (OnFailure). Uso: avisar.sh unidad
set -euo pipefail
unidad=${1:?indica la unidad}
marca=/run/mr-aviso-$unidad
[ -z "$(find "$marca" -mmin -360 2> /dev/null)" ] || exit 0
{
  printf 'Ha fallado %s en %s.\n\n' "$unidad" "$(hostname)"
  journalctl -u "$unidad" -n 200 -o cat --no-pager | grep -i fallo | tail -20 || true
  printf '\nDetalle en el servidor: sudo journalctl -u %s\n' "$unidad"
} | "$(dirname "$0")/correo.sh" --avisar "ha fallado ${unidad%.service}"
touch "$marca"
