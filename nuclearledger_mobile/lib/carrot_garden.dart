import 'package:flutter/material.dart';

import 'forest_island_state.dart';

class CarrotGarden extends StatelessWidget {
  const CarrotGarden({super.key, required this.island});
  final ForestIsland island;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GardenPainter(island, DateTime.now()),
    size: Size.infinite,
  );
}

class _GardenPainter extends CustomPainter {
  const _GardenPainter(this.island, this.now);
  final ForestIsland island;
  final DateTime now;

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

    block(0, 0, 400, 260, 0xff774b2c);
    block(8, 8, 384, 244, 0xffd3a366);
    block(16, 16, 368, 228, 0xff76924e);
    for (var bed = 0; bed < ForestIsland.carrotBeds; bed++) {
      final x = 23.0 + bed % 4 * 90;
      final y = 24.0 + bed ~/ 4 * 72;
      block(x, y, 84, 64, 0xff805332);
      for (var row = 0; row < 3; row++) {
        block(x + 5, y + 10 + row * 18, 74, 3, 0xffa57645);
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
    for (var index = 0; index < 5; index++) {
      block(index * 95.0, 0, 20, 24, 0xffb17b43);
      block(index * 95.0, 236, 20, 24, 0xffb17b43);
    }
  }

  @override
  bool shouldRepaint(_GardenPainter oldDelegate) =>
      oldDelegate.island != island || oldDelegate.now != now;
}
