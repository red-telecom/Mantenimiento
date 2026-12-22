#!/usr/bin/env bash
# MR-051: falla si reaparece una marca heredada. Uso: comprobar_marca.sh [carpeta de la web compilada]
# Se permiten los avisos de licencia y los identificadores técnicos internos, que nadie ve en la aplicación.
set -euo pipefail
marca='field ?fleet|task ?fleet'
tecnico='package:taskfleet_ops/|^pubspec.yaml:1:name: taskfleet_ops$|com[./]taskfleet[./](room_scan|taskfleet)|taskfleet/room_scan'
aviso='(FieldFleet.*(©|\(c\))|(©|\(c\)).*FieldFleet).*Elastic License 2\.0'
if [ $# = 0 ]; then
  # Documentos de licencia y de historia del proyecto, y migraciones ya aplicadas (no se reescriben).
  restos=$(git grep -nIiE "$marca" -- . ':!LICENSE' ':!README.md' ':!AGENTS.md' ':!CHANGELOG.md' ':!BLUEPRINT.md' ':!roadmap.md' \
    ':!docs/BACKLOG.md' ':!docs/PROJECT_MASTER.md' ':!docs/KNOWLEDGE_BASE*' ':!docs/adr' ':!supabase/migrations' ':!tool/comprobar_marca.sh' |
    grep -vE "$tecnico|$aviso" || true)
else
  restos=$(grep -raoiE --include='*.js' --include='*.html' --include='*.json' ".{0,60}($marca).{0,60}" "$1" | grep -vE "$tecnico|FieldFleet, (©|\\xa9) TaskFleet" || true)
fi
[ -z "$restos" ] || { echo "Marca heredada:"; echo "$restos"; exit 1; }
echo "Sin marcas heredadas"
