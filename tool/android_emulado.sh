#!/usr/bin/env bash
# Ejecuta la prueba en el emulador y guarda capturas mientras la muestra está en pantalla.
set -euo pipefail
mkdir -p salida-android
( for i in $(seq -w 1 90); do sleep 6; adb exec-out screencap -p > "salida-android/$i.png" || true; done ) &
capturas=$!
trap "kill $capturas 2>/dev/null || true; find salida-android -name '*.png' | sort | head -n -4 | xargs -r rm" EXIT
flutter test integration_test/android_test.dart -d emulator-5554
