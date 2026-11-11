import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'forest_island_state.dart';
import 'stardew_art.dart';

class CarrotGarden extends StatelessWidget {
  const CarrotGarden({super.key, required this.island});
  final ForestIsland island;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ui.Image>>(
    future: Future.wait([StardewArt.load('soil'), StardewArt.load('fence')]),
    builder: (context, snapshot) => CustomPaint(
      painter: _GardenPainter(
        island,
        DateTime.now(),
        snapshot.data?[0],
        snapshot.data?[1],
      ),
      size: Size.infinite,
    ),
  );
}

class _GardenPainter extends CustomPainter {
  const _GardenPainter(this.island, this.now, this.soil, this.fence);
  final ForestIsland island;
  final DateTime now;
  final ui.Image? soil;
  final ui.Image? fence;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 400, size.height / 260);
    final brush = Paint()..isAntiAlias = false;
    void block(double x, double y, double width, double height, int color) {
      canvas.drawRect(
        Rect.fromLTWH(x, y, width, height),
        brush..color = Color(color),
      );
    }

    final spriteBrush = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;
    for (var bed = 0; bed < ForestIsland.carrotBeds; bed++) {
      final column = bed % 4;
      final row = bed ~/ 4;
      final x = 56.0 + column * 72;
      final y = 20.0 + row * 72;
      if (soil != null) {
        canvas.drawImageRect(
          soil!,
          StardewArt.soilTile(column, row, 4, 3),
          Rect.fromLTWH(x, y, 72, 72),
          spriteBrush,
        );
      }
      final planted = island.plantedAt(bed);
      if (planted == null) continue;
      final ready = island.carrotReady(bed, now);
      for (var plant = 0; plant < 3; plant++) {
        final px = x + 14 + plant * 24;
        if (ready) {
          block(px, y + 29, 13, 18, 0xffe78a2e);
          block(px + 4, y + 47, 5, 6, 0xffb75a24);
        }
        block(px + 4, y + 16, 5, 18, 0xff375b35);
        block(px - 2, y + 16, 7, 7, 0xff72a044);
        block(px + 9, y + 12, 7, 9, 0xff8db651);
      }
    }
    if (fence != null) {
      for (var column = 0; column < 11; column++) {
        final x = 24.0 + column * 32;
        canvas.drawImageRect(
          fence!,
          const Rect.fromLTWH(16, 32, 16, 32),
          Rect.fromLTWH(x, -20, 32, 64),
          spriteBrush,
        );
        if (column < 4 || column > 6) {
          canvas.drawImageRect(
            fence!,
            const Rect.fromLTWH(16, 32, 16, 32),
            Rect.fromLTWH(x, 196, 32, 64),
            spriteBrush,
          );
        }
      }
      for (var row = 0; row < 4; row++) {
        for (final x in [24.0, 344.0]) {
          canvas.drawImageRect(
            fence!,
            const Rect.fromLTWH(0, 32, 16, 32),
            Rect.fromLTWH(x, 26 + row * 48.0, 32, 64),
            spriteBrush,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GardenPainter oldDelegate) =>
      oldDelegate.island != island ||
      oldDelegate.now != now ||
      soil != oldDelegate.soil ||
      fence != oldDelegate.fence;
}
