#!/usr/bin/env bash
# Configura el SMTP de invitaciones, recuperación de contraseña y avisos. Los datos los escribe quien administra; la
# contraseña no se muestra ni pasa por la línea de órdenes. Uso: sudo ./correo.sh
# Buzón de la bandeja de Comunicaciones (IMAP y SMTP): sudo ./correo.sh --buzon
# Prueba: sudo ./correo.sh --probar correo@dominio. Aviso a quien administra: texto | sudo ./correo.sh --avisar asunto
set -euo pipefail
umask 077
cd "${BASE:-/opt/mantenimientored}/supabase"
val() { sed -n "s/^$1=//p" .env | sed "s/^'\(.*\)'$/\1/"; }
poner() { # entre comillas simples: Docker Compose no interpreta $ ni # dentro
  V="'$2'" awk -v k="$1" 'index($0, k "=") == 1 { print k "=" ENVIRON["V"]; v = 1; next } { print } END { if (!v) print k "=" ENVIRON["V"] }' .env > .env.tmp
  cat .env.tmp > .env; rm .env.tmp
}

if [ "${1:-}" = --probar ] || [ "${1:-}" = --avisar ]; then
  if [ "$1" = --probar ]; then
    destino=${2:?indica el correo de destino}; asunto='Prueba de correo de MantenimientoRed'; texto='El correo de MantenimientoRed funciona.'
  else
    destino=$(val CORREO_AVISOS); asunto="MantenimientoRed: ${2:?indica el asunto}"; texto=$(cat)
    [ -n "$destino" ] || { echo 'Sin aviso: falta CORREO_AVISOS (sudo ./correo.sh)' >&2; exit 1; }
  fi
  protocolo=smtp; [ "$(val SMTP_PORT)" != 465 ] || protocolo=smtps
  tls=(--ssl-reqd); [ "$(val SMTP_HOST)" != supabase-mail ] || tls=()
  printf 'From: MantenimientoRed <%s>\r\nTo: %s\r\nSubject: %s\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n%s\r\n' "$(val SMTP_ADMIN_EMAIL)" "$destino" "$asunto" "$texto" |
    curl -sS "${tls[@]}" --url "$protocolo://$(val SMTP_HOST):$(val SMTP_PORT)" --mail-from "$(val SMTP_ADMIN_EMAIL)" --mail-rcpt "$destino" -T - \
      -K <(u=$(val SMTP_USER):$(val SMTP_PASS); u=${u//\\/\\\\}; printf 'user = "%s"\n' "${u//\"/\\\"}")
  # Solo la prueba queda anotada para la puesta en marcha; un aviso de fallo no.
  [ "$1" != --probar ] || docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U postgres -d postgres -c "insert into public.operacion_hitos(clave) values ('correo_prueba') on conflict (clave) do update set momento = now()" < /dev/null || echo 'Aviso: no se ha anotado en la base de datos'
  echo "Enviado a $destino"
  exit
fi

if [ "${1:-}" = --buzon ]; then
  read -rp 'Dirección del buzón: ' direccion
  read -rp 'Usuario: ' usuario
  read -rsp 'Contraseña (no se ve al escribir): ' clave; echo
  read -rp 'Servidor IMAP: ' imap
  read -rp 'Puerto IMAP con TLS [993]: ' pimap
  read -rp 'Servidor SMTP: ' smtp
  read -rp 'Puerto SMTP (587 o 465) [587]: ' psmtp
  pimap=${pimap:-993} psmtp=${psmtp:-587}
  [[ $imap =~ ^[A-Za-z0-9.-]+$ && $smtp =~ ^[A-Za-z0-9.-]+$ && $pimap =~ ^[0-9]+$ && $psmtp =~ ^[0-9]+$ && $direccion == *@*.* ]] || { echo 'Servidor, puerto o dirección no válidos' >&2; exit 1; }
  [[ $usuario$clave$direccion != *\'* ]] || { echo "No se admite la comilla simple (')" >&2; exit 1; }
  poner BUZON_DIRECCION "$direccion"; poner BUZON_USUARIO "$usuario"; poner BUZON_CLAVE "$clave"
  poner BUZON_IMAP_HOST "$imap"; poner BUZON_IMAP_PORT "$pimap"; poner BUZON_SMTP_HOST "$smtp"; poner BUZON_SMTP_PORT "$psmtp"
  docker compose up -d --wait functions
  echo 'Guardado. Falta conectarlo y activarlo en la aplicación: Ajustes > Canales de comunicación.'
  exit
fi

read -rp 'Servidor SMTP: ' host
read -rp 'Puerto (587 o 465): ' puerto
read -rp 'Usuario: ' usuario
read -rsp 'Contraseña (no se ve al escribir): ' clave; echo
read -rp 'Dirección remitente: ' remitente
read -rp 'Correo que recibe los avisos de fallo: ' avisos
[[ $host =~ ^[A-Za-z0-9.-]+$ && $puerto =~ ^[0-9]+$ && $remitente == *@*.* && $avisos == *@*.* ]] || { echo 'Servidor, puerto o remitente no válidos' >&2; exit 1; }
[[ $usuario$clave$remitente$avisos != *\'* ]] || { echo "No se admite la comilla simple (')" >&2; exit 1; }
# Con otros datos, la prueba anterior ya no vale. Se borra antes: si algo falla después, no queda dada por buena.
docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U postgres -d postgres -c "delete from public.operacion_hitos where clave = 'correo_prueba'" < /dev/null
poner SMTP_HOST "$host"; poner SMTP_PORT "$puerto"; poner SMTP_USER "$usuario"; poner SMTP_PASS "$clave"; poner SMTP_ADMIN_EMAIL "$remitente"; poner CORREO_AVISOS "$avisos"
docker compose up -d --wait auth functions
echo 'Configurado. Prueba: sudo ./correo.sh --probar tu@correo'
