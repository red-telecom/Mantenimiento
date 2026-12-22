#!/usr/bin/env bash
# Agente de ingeniería por Telegram. Sin argumentos: recibe mensajes sin parar (servicio mr-telegram); no abre ningún puerto.
# Conectar el bot: sudo ./telegram.sh --configurar   (la clave la da @BotFather; no se muestra al escribirla)
# Apagarlo y borrar la clave: sudo ./telegram.sh --quitar
set -euo pipefail
umask 077
cd "${BASE:-/opt/mantenimientored}/supabase"
val() { sed -n "s/^$1=//p" .env; }
poner() {
  V=$2 awk -v k="$1" 'index($0, k "=") == 1 { print k "=" ENVIRON["V"]; v = 1; next } { print } END { if (!v) print k "=" ENVIRON["V"] }' .env > .env.tmp
  cat .env.tmp > .env; rm .env.tmp
}
sql() { docker compose exec -T db psql -X -Atq -v ON_ERROR_STOP=1 "$@" -U postgres -d postgres; }

case ${1:-} in
  --configurar)
    read -rsp 'Clave del bot (no se ve al escribir): ' clave; echo
    [[ $clave =~ ^[0-9]+:[A-Za-z0-9_-]{30,}$ ]] || { echo 'La clave no tiene la forma esperada' >&2; exit 1; }
    base=$(val TELEGRAM_ORIGEN_ENSAYO)
    bot=$(curl -sS -m 20 -K <(printf 'url = "%s/bot%s/getMe"\n' "${base:-https://api.telegram.org}" "$clave") | jq -r '.result.username // empty')
    [[ $bot =~ ^[A-Za-z0-9_]+$ ]] || { echo 'Telegram no reconoce esa clave' >&2; exit 1; }
    sql -v bot="$bot" <<< "insert into telegram_bot(usuario) values (:'bot') on conflict (unico) do update set ultimo = case when telegram_bot.usuario = excluded.usuario then telegram_bot.ultimo else 0 end, usuario = excluded.usuario"
    poner TELEGRAM_TOKEN "$clave"
    docker compose up -d --wait functions
    systemctl restart mr-telegram.service
    echo "Bot conectado: @$bot. Falta que la administración lo permita en Conocimiento > Telegram." ;;
  --quitar)
    poner TELEGRAM_TOKEN ''
    docker compose up -d --wait functions
    sql <<< 'delete from telegram_bot'
    systemctl restart mr-telegram.service
    echo 'Apagado. Revoca también la clave en @BotFather.' ;;
  '')
    while r=$(curl -sS -m 390 --fail-with-body -X POST -H 'Content-Type: application/json' -d '{"accion":"telegram"}' \
      -K <(printf 'header = "Authorization: Bearer %s"\n' "$(val SERVICE_ROLE_KEY)") http://127.0.0.1:8000/functions/v1/ia); do
      case $r in *apagado*) echo 'Sin bot configurado'; exit 0 ;; esac
    done
    echo "FALLO: ${r:-sin respuesta}" >&2; exit 1 ;;
  *) sed -n 2,4p "$0"; exit 1 ;;
esac
