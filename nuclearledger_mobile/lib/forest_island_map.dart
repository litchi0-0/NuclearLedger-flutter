import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'forest_island_state.dart';

class ForestIslandMap extends StatefulWidget {
  const ForestIslandMap({
    super.key,
    required this.island,
    required this.motion,
  });

  final ForestIsland island;
  final Animation<double> motion;

  @override
  State<ForestIslandMap> createState() => _ForestIslandMapState();
}

class _ForestIslandMapState extends State<ForestIslandMap> {
  static const world = Size(1200, 800);
  static const start = Offset(160, 202);
  static const plots = {
    IslandFacility.berry: Offset(176, 302),
    IslandFacility.nest: Offset(946, 240),
    IslandFacility.pond: Offset(850, 615),
    IslandFacility.mill: Offset(473, 260),
    IslandFacility.storehouse: Offset(460, 600),
    IslandFacility.observatory: Offset(1030, 437),
  };
  static const assetRoot = 'assets/forest_island';
  final camera = TransformationController();

  @override
  void dispose() {
    camera.dispose();
    super.dispose();
  }

  void lookAt(Offset target, Size viewport) {
    final fit = math.min(
      viewport.width / world.width,
      viewport.height / world.height,
    );
    final inset = Offset(
      (viewport.width - world.width * fit) / 2,
      (viewport.height - world.height * fit) / 2,
    );
    moveCamera(viewport, inset + target * fit, 3.5);
  }

  void zoom(Size viewport, double factor) {
    final scale = (camera.value.getMaxScaleOnAxis() * factor).clamp(1.0, 5.0);
    moveCamera(viewport, camera.toScene(viewport.center(Offset.zero)), scale);
  }

  void moveCamera(Size viewport, Offset target, double scale) {
    final center = viewport.center(Offset.zero);
    final left = (center.dx - target.dx * scale).clamp(
      viewport.width * (1 - scale),
      0.0,
    );
    final top = (center.dy - target.dy * scale).clamp(
      viewport.height * (1 - scale),
      0.0,
    );
    camera.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(left, top, 0);
  }

  Widget building(IslandFacility facility) {
    final level = widget.island.level(facility);
    final stage = widget.island.stage(facility);
    final colors = switch (stage) {
      IslandBuildingStage.expanded => (const Color(0xff27544d), Colors.white),
      IslandBuildingStage.master => (
        const Color(0xff743f1d),
        const Color(0xffffe5a0),
      ),
      _ => (const Color(0xfff9edcc), const Color(0xff493419)),
    };
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(
          bottom: 12,
          child: Transform.scale(
            scale: stage.scale,
            alignment: Alignment.bottomCenter,
            child: Image.asset(
              '$assetRoot/${facility.name}.webp',
              key: ValueKey('built-${facility.name}'),
              semanticLabel: facility.label,
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.$1,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              'Lv.$level · ${stage.label}',
              style: TextStyle(color: colors.$2, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final built = plots.keys
        .where((facility) => widget.island.level(facility) > 0)
        .toSet();
    final stops = [
      if (built.isEmpty) const Offset(245, 265),
      for (final facility in built) plots[facility]! + const Offset(0, 62),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ColoredBox(
            color: const Color(0xff233629),
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    transformationController: camera,
                    minScale: 1,
                    maxScale: 5,
                    child: SizedBox.fromSize(
                      size: viewport,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: SizedBox.fromSize(
                          size: world,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Image.asset(
                                  '$assetRoot/ground.webp',
                                  fit: BoxFit.fill,
                                  excludeFromSemantics: true,
                                ),
                              ),
                              for (final entry in plots.entries)
                                Positioned(
                                  left: entry.value.dx - 95,
                                  top: entry.value.dy - 135,
                                  width: 190,
                                  height: 155,
                                  child: built.contains(entry.key)
                                      ? building(entry.key)
                                      : Stack(
                                          alignment: Alignment.bottomCenter,
                                          children: [
                                            Positioned.fill(
                                              child: Image.asset(
                                                '$assetRoot/plot.webp',
                                                excludeFromSemantics: true,
                                              ),
                                            ),
                                            DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: const Color(0xfff9edcc),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                child: Text(
                                                  '${entry.key.label}用地',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              AnimatedBuilder(
                                animation: widget.motion,
                                child: Image.asset(
                                  '$assetRoot/squirrel.webp',
                                  width: 72,
                                  height: 72,
                                  semanticLabel: '小松鼠',
                                ),
                                builder: (context, child) {
                                  final phase =
                                      (widget.motion.value * stops.length) % 1;
                                  final angle = phase * math.pi * 2;
                                  final stop =
                                      (widget.motion.value * stops.length)
                                          .floor() %
                                      stops.length;
                                  final destination = stops[stop];
                                  final travel = (1 - math.cos(angle)) / 2;
                                  final anchor = Offset.lerp(
                                    start,
                                    destination,
                                    travel,
                                  )!;
                                  return Positioned(
                                    left: anchor.dx - 36,
                                    top:
                                        anchor.dy -
                                        63 +
                                        math.sin(angle * 20) * 2,
                                    child: Transform.flip(
                                      flipX: phase > .5,
                                      child: child,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Material(
                    color: const Color(0xfff9edcc),
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '缩小地图',
                          onPressed: () => zoom(viewport, 1 / 1.4),
                          icon: const Icon(Icons.remove),
                        ),
                        IconButton(
                          tooltip: '放大地图',
                          onPressed: () => zoom(viewport, 1.4),
                          icon: const Icon(Icons.add),
                        ),
                        IconButton(
                          tooltip: '全岛总览',
                          onPressed: () => camera.value = Matrix4.identity(),
                          icon: const Icon(Icons.fit_screen),
                        ),
                        PopupMenuButton<IslandFacility>(
                          tooltip: '定位建筑',
                          icon: const Icon(Icons.place_outlined),
                          onSelected: (facility) =>
                              lookAt(plots[facility]!, viewport),
                          itemBuilder: (_) => [
                            for (final facility in plots.keys)
                              PopupMenuItem(
                                value: facility,
                                child: Text(facility.label),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
