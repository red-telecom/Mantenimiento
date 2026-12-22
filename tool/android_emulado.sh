#!/usr/bin/env bash
# Ejecuta la prueba en el emulador y guarda capturas mientras la muestra está en pantalla.
set -euo pipefail
mkdir -p salida-android
( for i in $(seq -w 1 60); do sleep 8; adb exec-out screencap -p > "salida-android/$i.png" || true; done ) &
capturas=$!
trap 'kill $capturas 2>/dev/null || true' EXIT
flutter test integration_test/android_test.dart -d emulator-5554
