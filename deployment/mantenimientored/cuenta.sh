#!/usr/bin/env bash
# Crea una cuenta con el correo ya confirmado (el registro público está cerrado). La contraseña la escribe la persona
# titular: no se muestra ni pasa por la línea de órdenes. Al entrar por primera vez, la aplicación crea su empresa y
# la deja como propietaria; el resto de personas entra por invitación. Uso: sudo ./cuenta.sh
set -euo pipefail
cd "${BASE:-/opt/mantenimientored}/supabase"
val() { sed -n "s/^$1=//p" .env | sed "s/^'\(.*\)'$/\1/"; }

read -rp 'Correo: ' correo
read -rp 'Nombre y apellidos: ' nombre
read -rsp 'Contraseña, 12 caracteres o más (no se ve al escribir): ' clave; echo
read -rsp 'Repite la contraseña: ' otra; echo
[[ $correo == *@*.* && -n $nombre ]] || { echo 'Correo o nombre no válidos' >&2; exit 1; }
[ "$clave" = "$otra" ] || { echo 'Las contraseñas no coinciden' >&2; exit 1; }
[ ${#clave} -ge 12 ] || { echo 'La contraseña es demasiado corta' >&2; exit 1; }

servicio=$(val SERVICE_ROLE_KEY)
estado=$(CORREO=$correo NOMBRE=$nombre CLAVE=$clave jq -n '{email: env.CORREO, password: env.CLAVE, email_confirm: true, user_metadata: {display_name: env.NOMBRE}}' |
  curl -sS -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/auth/v1/admin/users -H 'content-type: application/json' --data-binary @- \
    -K <(printf 'header = "apikey: %s"\nheader = "authorization: Bearer %s"\n' "$servicio" "$servicio"))
case $estado in
  200) echo "Cuenta creada: $correo" ;;
  422) echo 'No se ha creado: ya existe una cuenta con ese correo o la contraseña no se admite' >&2; exit 1 ;;
  *) echo "No se ha creado: el servicio ha respondido $estado" >&2; exit 1 ;;
esac
