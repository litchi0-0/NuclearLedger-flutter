import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'forest_island_state.dart';
import 'stardew_art.dart';

class CarrotGarden extends StatelessWidget {
  const CarrotGarden({super.key, required this.island});
  final ForestIsland island;

  @override
  Widget build(BuildContext context) => FutureBuilder<ui.Image>(
    future: StardewArt.load('soil'),
    builder: (context, snapshot) => CustomPaint(
      painter: _GardenPainter(island, DateTime.now(), snapshot.data),
      size: Size.infinite,
    ),
  );
}

class _GardenPainter extends CustomPainter {
  const _GardenPainter(this.island, this.now, this.soil);
  final ForestIsland island;
  final DateTime now;
  final ui.Image? soil;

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

    block(16, 20, 368, 224, 0xffb99357);
    block(23, 26, 354, 210, 0xff8d5b36);
    for (var bed = 0; bed < ForestIsland.carrotBeds; bed++) {
      final x = 23.0 + bed % 4 * 90;
      final y = 24.0 + bed ~/ 4 * 72;
      block(x + 2, y + 2, 84, 64, 0xff91603a);
      if (soil != null) {
        for (var soilRow = 0; soilRow < 2; soilRow++) {
          for (var soilColumn = 0; soilColumn < 3; soilColumn++) {
            canvas.drawImageRect(
              soil!,
              const Rect.fromLTWH(32, 16, 16, 16),
              Rect.fromLTWH(x + soilColumn * 28, y + soilRow * 32, 28, 32),
              Paint()
                ..filterQuality = FilterQuality.none
                ..isAntiAlias = false,
            );
          }
        }
      }
      for (var detail = 0; detail < 30; detail++) {
        final dx = (bed * 13 + detail * 17) % 79;
        final dy = (bed * 11 + detail * 23) % 57;
        block(
          x + dx + 3,
          y + dy + 4,
          3,
          2,
          detail.isEven ? 0xffa27145 : 0xff80512f,
        );
      }
      for (var row = 0; row < 4; row++) {
        block(x + 5, y + 10 + row * 13, 74, 1, 0xff795030);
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
    for (final y in [8.0, 16.0, 242.0, 250.0]) {
      block(5, y, y < 20 ? 390 : 160, 4, 0xff6e472b);
      block(5, y, y < 20 ? 390 : 160, 2, 0xffc49b5d);
      if (y > 20) {
        block(235, y, 160, 4, 0xff6e472b);
        block(235, y, 160, 2, 0xffc49b5d);
      }
    }
    for (var index = 0; index < 6; index++) {
      final x = 4.0 + index * 77;
      block(x, 2, 9, 23, 0xff6b452b);
      block(x + 2, 2, 5, 21, 0xffc19453);
      block(x, 236, 9, 23, 0xff6b452b);
      block(x + 2, 236, 5, 21, 0xffc19453);
    }
    for (final x in [5.0, 390.0]) {
      block(x, 20, 4, 216, 0xff8f6337);
    }
  }

  @override
  bool shouldRepaint(_GardenPainter oldDelegate) =>
      oldDelegate.island != island ||
      oldDelegate.now != now ||
      soil != oldDelegate.soil;
}
