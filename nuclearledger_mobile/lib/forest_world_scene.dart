import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'forest_world_layout.dart';
import 'stardew_art.dart';

enum ForestTile { grass, path, water, bridge }

class ForestProp {
  const ForestProp(this.id, this.kind, this.anchor);
  final String id;
  final String kind;
  final Offset anchor;
  String get label => switch (kind) {
    'oak' => '林间阔叶树',
    'pine' => '松树',
    'flowers' => '路边野花',
    'woodpile' => '柴堆',
    _ => '苔藓岩石',
  };
  Size get size => switch (kind) {
    'rock' => const Size(100, 70),
    'flowers' => const Size(54, 42),
    'woodpile' => const Size(90, 65),
    _ => Size(
      135 + id.codeUnits.fold<int>(0, (sum, code) => sum + code) % 39,
      190 + id.codeUnits.fold<int>(0, (sum, code) => sum + code) % 51,
    ),
  };
  Rect get bounds => Rect.fromLTWH(
    anchor.dx - size.width / 2,
    anchor.dy - size.height,
    size.width,
    size.height,
  );
  Rect get obstacle => kind == 'flowers'
      ? Rect.zero
      : Rect.fromCenter(
          center: anchor - const Offset(0, 15),
          width: kind == 'rock' ? 76 : 42,
          height: 40,
        );
}

class ForestWorldScene {
  ForestWorldScene() {
    final clearings = [
      ForestWorldLayout.squirrelRegion.inflate(60),
      const Rect.fromLTWH(300, 260, 1000, 660),
      const Rect.fromLTWH(1660, 900, 700, 600),
      const Rect.fromLTWH(3240, 250, 750, 550),
      const Rect.fromLTWH(3100, 1100, 900, 660),
    ];
    final result = <ForestProp>[];
    for (var row = 0; row < 13; row++) {
      for (var column = 0; column < 19; column++) {
        final hash = (column * 73 + row * 139) % 101;
        final anchor = Offset(
          100 + column * 230.0 + hash % 45,
          220 + row * 210.0,
        );
        if (hash % 4 == 0 ||
            anchor.dy > ForestWorldLayout.world.height - 30 ||
            clearings.any((area) => area.contains(anchor)) ||
            tileAt(anchor) != ForestTile.grass) {
          continue;
        }
        result.add(
          ForestProp(
            'forest-$row-$column',
            hash % 5 == 0
                ? 'rock'
                : hash.isEven
                ? 'oak'
                : 'pine',
            anchor,
          ),
        );
      }
    }
    for (var index = 0; index < 10; index++) {
      result.add(
        ForestProp(
          'home-north-$index',
          index.isEven ? 'oak' : 'pine',
          Offset(180 + index * 120.0 + index * 37 % 65, 1735 + index * 43 % 85),
        ),
      );
    }
    for (var index = 0; index < 5; index++) {
      result.add(
        ForestProp(
          'home-west-$index',
          index.isEven ? 'rock' : 'oak',
          Offset(125 + index * 37 % 50, 1820 + index * 133.0),
        ),
      );
    }
    result.addAll(const [
      ForestProp('home-flowers-1', 'flowers', Offset(690, 1790)),
      ForestProp('home-flowers-2', 'flowers', Offset(1020, 2010)),
      ForestProp('home-flowers-3', 'flowers', Offset(670, 2040)),
      ForestProp('home-flowers-4', 'flowers', Offset(800, 2310)),
      ForestProp('home-woodpile', 'woodpile', Offset(1090, 2240)),
      ForestProp('home-stone', 'rock', Offset(1270, 1830)),
    ]);
    for (var index = 0; index < 9; index++) {
      result.add(
        ForestProp(
          'home-path-flowers-$index',
          'flowers',
          Offset(index.isEven ? 682 : 805, 1790 + index * 63.0),
        ),
      );
    }
    result.sort((first, second) => first.anchor.dy.compareTo(second.anchor.dy));
    props = List.unmodifiable(result);
  }

  static const tileSize = 40.0;
  late final List<ForestProp> props;
  static const roads = [
    (Offset(740, 0), Offset(740, 1440)),
    (Offset(740, 1440), Offset(710, 1740)),
    (Offset(710, 1740), Offset(710, 1990)),
    (Offset(710, 1990), Offset(780, 2160)),
    (Offset(780, 2160), Offset(1040, 2120)),
    (Offset(1040, 2120), Offset(1260, 2160)),
    (Offset(780, 2160), Offset(520, 2130)),
    (Offset(520, 2130), Offset(340, 2160)),
    (Offset(710, 2050), Offset(860, 2040)),
    (Offset(740, 1440), Offset(3600, 1440)),
    (Offset(3500, 1440), Offset(3500, 500)),
  ];

  ForestTile tileAt(Offset point) {
    final river = 2640 + math.sin(point.dy / 330) * 180;
    final inWater = (point.dx - river).abs() < 100;
    if (inWater) {
      return (point.dy - 1440).abs() < 50
          ? ForestTile.bridge
          : ForestTile.water;
    }
    for (final road in roads) {
      final delta = road.$2 - road.$1;
      final amount =
          ((point - road.$1).dx * delta.dx + (point - road.$1).dy * delta.dy) /
          delta.distanceSquared;
      if ((point - (road.$1 + delta * amount.clamp(0, 1))).distance < 22) {
        return ForestTile.path;
      }
    }
    return ForestTile.grass;
  }

  bool walkable(Offset point, List<Rect> buildings) =>
      ForestWorldLayout.squirrelRegion.contains(point) &&
      tileAt(point) != ForestTile.water &&
      !props.any((prop) => prop.obstacle.inflate(12).contains(point)) &&
      !buildings.any((bounds) => bounds.inflate(12).contains(point));

  List<Offset> route(Offset from, Offset to, List<Rect> buildings) {
    math.Point<int> cell(Offset point) => math.Point(
      (point.dx / tileSize).floor(),
      (point.dy / tileSize).floor(),
    );
    Offset center(math.Point<int> point) =>
        Offset((point.x + .5) * tileSize, (point.y + .5) * tileSize);
    final first = cell(from);
    final goal = cell(to);
    if (!walkable(center(first), buildings) ||
        !walkable(center(goal), buildings)) {
      return const [];
    }
    final queue = [first];
    final previous = <math.Point<int>, math.Point<int>?>{first: null};
    for (var cursor = 0; cursor < queue.length; cursor++) {
      final current = queue[cursor];
      if (current == goal) {
        final path = <Offset>[];
        math.Point<int>? step = current;
        while (step != null) {
          path.add(center(step));
          step = previous[step];
        }
        return path.reversed.toList();
      }
      for (final delta in const [
        math.Point(1, 0),
        math.Point(-1, 0),
        math.Point(0, 1),
        math.Point(0, -1),
      ]) {
        final next = current + delta;
        if (!previous.containsKey(next) && walkable(center(next), buildings)) {
          previous[next] = current;
          queue.add(next);
        }
      }
    }
    return const [];
  }
}

class ForestPropView extends StatelessWidget {
  const ForestPropView({super.key, required this.prop});
  final ForestProp prop;

  @override
  Widget build(BuildContext context) => switch (prop.kind) {
    'oak' || 'pine' => StardewSprite(
      sheet: prop.kind,
      source: const Rect.fromLTWH(0, 0, 48, 96),
    ),
    'flowers' => const StardewSprite(
      sheet: 'outdoors',
      source: Rect.fromLTWH(0, 96, 16, 16),
    ),
    'woodpile' => const StardewSprite(
      sheet: 'oak',
      source: Rect.fromLTWH(0, 128, 16, 32),
    ),
    _ => Image.asset(
      'assets/forest_island/${prop.kind}.webp',
      filterQuality: FilterQuality.none,
      excludeFromSemantics: true,
    ),
  };
}

class ForestTerrain extends StatelessWidget {
  const ForestTerrain({super.key, required this.scene});
  final ForestWorldScene scene;

  @override
  Widget build(BuildContext context) => FutureBuilder<ui.Image>(
    future: StardewArt.load('outdoors'),
    builder: (context, snapshot) => RepaintBoundary(
      child: CustomPaint(
        painter: _TerrainPainter(scene, snapshot.data),
        size: Size.infinite,
      ),
    ),
  );
}

class _TerrainPainter extends CustomPainter {
  const _TerrainPainter(this.scene, this.tiles);
  final ForestWorldScene scene;
  final ui.Image? tiles;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()..isAntiAlias = false;
    const step = 48.0;
    for (var row = 0; row * step < size.height; row++) {
      for (var column = 0; column * step < size.width; column++) {
        final point = Offset(column * step, row * step);
        final tile = scene.tileAt(point + const Offset(step / 2, step / 2));
        final hash = (row * 71 + column * 113) % 97;
        brush.color = switch (tile) {
          ForestTile.grass => const Color(0xff8ba653),
          ForestTile.path => const Color(0xffc9a36a),
          ForestTile.water => const Color(0xff438c8a),
          ForestTile.bridge => const Color(0xffaa7946),
        };
        final destination = Rect.fromLTWH(point.dx, point.dy, step, step);
        canvas.drawRect(destination, brush);
        if (tiles != null &&
            (tile == ForestTile.grass || tile == ForestTile.path)) {
          canvas.drawImageRect(
            tiles!,
            const Rect.fromLTWH(0, 176, 16, 16),
            destination,
            Paint()
              ..filterQuality = FilterQuality.none
              ..isAntiAlias = false,
          );
          continue;
        }
        if (tile == ForestTile.grass) {
          for (var detail = 0; detail < 5; detail++) {
            final dx = (hash * 13 + detail * 19) % 34;
            final dy = (hash * 7 + detail * 11) % 34;
            brush.color = detail.isEven
                ? const Color(0xff829e4c)
                : const Color(0xff95af5c);
            canvas.drawRect(
              Rect.fromLTWH(point.dx + dx, point.dy + dy, 5, 2),
              brush,
            );
            if (detail == 1 && hash.isEven) {
              canvas.drawRect(
                Rect.fromLTWH(point.dx + dx + 2, point.dy + dy - 3, 2, 5),
                brush,
              );
            }
          }
        }
        brush.color = switch (tile) {
          ForestTile.grass => const Color(0xff718e41),
          ForestTile.path => const Color(0xffb78f5b),
          ForestTile.water => const Color(0xff83c5b2),
          ForestTile.bridge => const Color(0xff684b31),
        };
        if (tile == ForestTile.bridge) {
          for (var plank = 0; plank < 4; plank++) {
            canvas.drawRect(
              Rect.fromLTWH(point.dx, point.dy + plank * 10, 40, 2),
              brush,
            );
          }
        } else if (hash % 3 == 0) {
          canvas.drawRect(
            Rect.fromLTWH(point.dx + hash % 24, point.dy + 16, 8, 3),
            brush,
          );
          if (tile == ForestTile.grass) {
            canvas.drawRect(
              Rect.fromLTWH(point.dx + hash % 24 + 3, point.dy + 12, 3, 7),
              brush,
            );
          }
        }
        if (tile == ForestTile.grass && hash == 15) {
          brush.color = const Color(0xffefd690);
          canvas.drawRect(
            Rect.fromLTWH(point.dx + 8, point.dy + 8, 5, 5),
            brush,
          );
        }
      }
    }
    if (tiles != null) {
      for (final road in ForestWorldScene.roads) {
        final delta = road.$2 - road.$1;
        final normal = Offset(-delta.dy, delta.dx) / delta.distance * 19;
        final edge = Path()
          ..moveTo((road.$1 + normal).dx, (road.$1 + normal).dy)
          ..lineTo((road.$2 + normal).dx, (road.$2 + normal).dy)
          ..lineTo((road.$2 - normal).dx, (road.$2 - normal).dy)
          ..lineTo((road.$1 - normal).dx, (road.$1 - normal).dy)
          ..close();
        canvas.save();
        canvas.clipPath(edge, doAntiAlias: false);
        final bounds = edge.getBounds();
        for (
          var y = (bounds.top / 48).floor() * 48.0;
          y < bounds.bottom;
          y += 48
        ) {
          for (
            var x = (bounds.left / 48).floor() * 48.0;
            x < bounds.right;
            x += 48
          ) {
            final kind = scene.tileAt(Offset(x + 24, y + 24));
            if (kind == ForestTile.water || kind == ForestTile.bridge) continue;
            canvas.drawImageRect(
              tiles!,
              const Rect.fromLTWH(16, 112, 16, 16),
              Rect.fromLTWH(x, y, 48, 48),
              Paint()
                ..filterQuality = FilterQuality.none
                ..isAntiAlias = false,
            );
          }
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_TerrainPainter oldDelegate) =>
      scene != oldDelegate.scene || tiles != oldDelegate.tiles;
}
