#!/usr/bin/env bash
# MR-064: un cambio en las pantallas actualiza el manual y sus novedades, o dice en un mensaje de commit «Ayuda: sin cambios visibles».
# Uso: comprobar_ayuda.sh <commit de partida>
set -euo pipefail
base=$(git merge-base "$1" HEAD)
pantallas=$(git diff --name-only "$base" HEAD -- lib/screens lib/router.dart lib/widgets)
[ -n "$pantallas" ] || { echo 'Sin cambios en pantallas'; exit 0; }
git diff --quiet "$base" HEAD -- supabase/functions/_shared/manual.json || { echo 'Manual actualizado'; exit 0; }
if git log --format=%B "$base"..HEAD | grep -q '^Ayuda: sin cambios visibles'; then echo 'Declarado sin cambios visibles'; exit 0; fi
echo 'Cambian pantallas y no el manual (supabase/functions/_shared/manual.json):'; echo "$pantallas"
echo 'Actualiza el artículo y las novedades o, si nadie lo va a notar, añade a un commit «Ayuda: sin cambios visibles».'
exit 1
