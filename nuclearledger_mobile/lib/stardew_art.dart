import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class StardewArt {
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
