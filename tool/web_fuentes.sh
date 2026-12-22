#!/usr/bin/env bash
# Copia en la web compilada las fuentes de emojis y símbolos que pide el motor de Flutter, para no llamar a Google.
# Usar después de `flutter build web`. Al cambiar de versión de Flutter hay que revisar la huella.
set -euo pipefail
web=${1:-build/web}
huella=4ecd3e2a50315e12492fbe6a9aafb9444d75b5fc819f3e1c00dd22dbce03cd0a
mapfile -t rutas < <(grep -oE '"noto(coloremoji|sanssymbols2?|sansmath)/v[0-9]+/[A-Za-z0-9_.-]+\.woff2"' "$web/main.dart.js" | tr -d '"' | LC_ALL=C sort -u)
[ ${#rutas[@]} -gt 0 ] || { echo 'El motor ya no declara las fuentes de símbolos' >&2; exit 1; }
for r in "${rutas[@]}"; do
  mkdir -p "$web/fuentes/$(dirname "$r")"
  curl -fsSL --retry 3 -o "$web/fuentes/$r" "https://fonts.gstatic.com/s/$r"
done
actual=$(cd "$web/fuentes" && sha256sum "${rutas[@]}" | sed "s# \*#  #" | sha256sum | cut -d' ' -f1)
[ "$actual" = "$huella" ] || { echo "Las fuentes han cambiado: $actual" >&2; exit 1; }
cp "$(dirname "$0")/licencias/OFL-Noto.txt" "$web/fuentes/LICENSE.txt"
