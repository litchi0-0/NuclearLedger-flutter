import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class StardewArt {
  static Rect soilTile(int column, int row, int columns, int rows) {
    final top = row == 0;
    final bottom = row == rows - 1;
    final left = column == 0;
    final right = column == columns - 1;
    final source = switch ((top, bottom, left, right)) {
      (true, _, true, _) => const Offset(16, 0),
      (true, _, _, true) => const Offset(48, 0),
      (true, _, _, _) => const Offset(32, 0),
      (_, true, true, _) => const Offset(16, 32),
      (_, true, _, true) => const Offset(48, 32),
      (_, true, _, _) => const Offset(32, 32),
      (_, _, true, _) => const Offset(16, 16),
      (_, _, _, true) => const Offset(48, 16),
      _ => const Offset(32, 16),
    };
    return source & const Size(16, 16);
  }

  static final _images = <String, Future<ui.Image>>{};
  static Future<ui.Image> load(String name) =>
      _images.putIfAbsent(name, () async {
        final data = await rootBundle.load('assets/stardew/$name.png');
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        try {
          return (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      });
}

class StardewSprite extends StatelessWidget {
  const StardewSprite({super.key, required this.sheet, required this.source});
  final String sheet;
  final Rect source;

  @override
  Widget build(BuildContext context) => FutureBuilder<ui.Image>(
    future: StardewArt.load(sheet),
    builder: (context, snapshot) => snapshot.hasData
        ? CustomPaint(painter: _SpritePainter(snapshot.data!, source))
        : const SizedBox.shrink(),
  );
}

class _SpritePainter extends CustomPainter {
  const _SpritePainter(this.image, this.source);
  final ui.Image image;
  final Rect source;
  @override
  void paint(Canvas canvas, Size size) {
    final fitted = applyBoxFit(BoxFit.contain, source.size, size).destination;
    canvas.drawImageRect(
      image,
      source,
      Alignment.bottomCenter.inscribe(fitted, Offset.zero & size),
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(_SpritePainter oldDelegate) =>
      image != oldDelegate.image || source != oldDelegate.source;
}
