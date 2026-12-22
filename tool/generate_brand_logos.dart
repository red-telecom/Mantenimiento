// Generates MantenimientoRed launcher/logo PNGs.
//
// Run: `dart run tool/generate_brand_logos.dart`
//
// Fondo naranja con tres nodos de red, icono provisional de MantenimientoRed. Every
// output here overwrites one of the app/web icon files used by Flutter and
// the PWA shell. Colors are kept in sync with `lib/widgets/logo_widget.dart`.

import 'dart:io';

import 'package:image/image.dart' as img;

const _outputMasterSize = 1024;
const _canvasScale = 2;
const _canvasSize = _outputMasterSize * _canvasScale;
const _orange = (r: 0xF4, g: 0x7A, b: 0x2A);

img.ColorRgba8 _color(
  int r,
  int g,
  int b, [
  int a = 255,
]) =>
    img.ColorRgba8(r, g, b, a);

int _s(num value) => (value * _canvasScale).round();

img.Image _renderMaster() {
  final image = img.Image(width: _canvasSize, height: _canvasSize);

  final orange = _color(_orange.r, _orange.g, _orange.b);
  final white = _color(255, 255, 255);

  // Solid orange field — it fills the canvas. Launcher masks round the corners.
  img.fill(image, color: orange);

  // Tres nodos de red unidos por fibra, en la cuadrícula de 1024.
  const nodes = [(270, 700), (512, 320), (754, 700)];
  for (var i = 0; i < 2; i++) {
    img.drawLine(
      image,
      x1: _s(nodes[i].$1),
      y1: _s(nodes[i].$2),
      x2: _s(nodes[i + 1].$1),
      y2: _s(nodes[i + 1].$2),
      color: white,
      thickness: _s(64),
    );
  }
  for (final (x, y) in nodes) {
    img.fillCircle(image, x: _s(x), y: _s(y), radius: _s(112), color: white);
  }

  return image;
}

img.Image _render(int size, img.Image master) {
  return img.copyResize(
    master,
    width: size,
    height: size,
    interpolation: img.Interpolation.cubic,
  );
}

void _writePng(String path, img.Image image) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(img.encodePng(image));
  stdout.writeln('  wrote ${image.width}×${image.height}  $path');
}

void main() {
  final targets = <String, int>{
    // App icon master (in-app watermark + icon source of truth).
    'assets/images/logo_icon.png': 1024,

    // Web favicon + PWA icons.
    'web/favicon.png': 32,
    'web/icons/Icon-192.png': 192,
    'web/icons/Icon-512.png': 512,
    'web/icons/Icon-maskable-192.png': 192,
    'web/icons/Icon-maskable-512.png': 512,

    // Android launcher (mipmap buckets).
    'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
    'android/app/src/main/res/mipmap-hdpi/ic_launcher.png': 72,
    'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png': 96,
    'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png': 144,
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,

    // iOS AppIcon set.
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png': 20,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png': 40,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png': 60,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png': 29,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png': 58,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png': 87,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png': 40,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png': 80,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png': 120,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png': 120,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png': 180,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png': 76,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png': 152,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png':
        167,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png':
        1024,
  };

  for (final size in [16, 32, 64, 128, 256, 512, 1024]) {
    targets['macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png'] =
        size;
  }

  final base = _renderMaster();
  for (final entry in targets.entries) {
    _writePng(entry.key, _render(entry.value, base));
  }
  // Un .ico con varios tamaños se codifica como fotogramas de una imagen.
  final ico = _render(16, base);
  for (final size in [32, 48, 256]) {
    ico.addFrame(_render(size, base));
  }
  File('windows/runner/resources/app_icon.ico')
      .writeAsBytesSync(img.encodeIco(ico));
}
