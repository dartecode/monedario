import 'dart:io';

import 'package:image/image.dart' as image;

/// Generates padded native artwork without changing the original logo.
void main() {
  final source = File('assets/images/app_logo.png');
  final logo = image.decodePng(source.readAsBytesSync());
  if (logo == null || logo.width != logo.height) {
    throw StateError('assets/images/app_logo.png debe ser un PNG cuadrado.');
  }
  final directory = Directory('assets/branding')..createSync(recursive: true);

  void generate(
    String name, {
    required int size,
    required int logoSize,
    bool opaque = false,
  }) {
    final canvas = image.Image(width: size, height: size, numChannels: 4);
    if (opaque) {
      image.fill(canvas, color: image.ColorRgba8(252, 252, 253, 255));
    }
    final resized = image.copyResize(
      logo,
      width: logoSize,
      height: logoSize,
      interpolation: image.Interpolation.cubic,
    );
    image.compositeImage(
      canvas,
      resized,
      dstX: (size - logoSize) ~/ 2,
      dstY: (size - logoSize) ~/ 2,
    );
    File('${directory.path}/$name').writeAsBytesSync(image.encodePng(canvas));
  }

  generate('app_icon.png', size: 1024, logoSize: 800, opaque: true);
  generate('app_icon_foreground.png', size: 1024, logoSize: 660);
  // Android 12 masks the artwork. This padding keeps the entire pig and coins
  // inside the safe area, at approximately 128 logical pixels on launch.
  generate('app_splash_android12.png', size: 1152, logoSize: 512);
  stdout.writeln(
    'Recursos de marca generados desde ${logo.width}×${logo.height}.',
  );
}
