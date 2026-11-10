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
  };
  static const assetRoot = 'assets/forest_island';
  final camera = TransformationController();

  @override
  void dispose() {
    camera.dispose();
    super.dispose();
  }

  void lookAt(Offset target, Size viewport) {
    final left = (target.dx - viewport.width / 2).clamp(
      0.0,
      world.width - viewport.width,
    );
    final top = (target.dy - viewport.height / 2).clamp(
      0.0,
      world.height - viewport.height,
    );
    camera.value = Matrix4.identity()..setTranslationRaw(-left, -top, 0);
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '松鼠岛 · 已建成 ${built.length}/${plots.length}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text('拖动地图探索，捏合可放大。先从一片草地开始。'),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final viewport = Size(constraints.maxWidth, 340);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: viewport.height,
                    width: viewport.width,
                    child: InteractiveViewer(
                      transformationController: camera,
                      constrained: false,
                      alignment: Alignment.topLeft,
                      minScale: 1,
                      maxScale: 2,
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
                                    ? Image.asset(
                                        '$assetRoot/${entry.key.name}.webp',
                                        key: ValueKey(
                                          'built-${entry.key.name}',
                                        ),
                                        semanticLabel: entry.key.label,
                                      )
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
                                              padding: const EdgeInsets.all(6),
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
                                      anchor.dy - 63 + math.sin(angle * 20) * 2,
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
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => lookAt(start, viewport),
                      child: const Text('回起点'),
                    ),
                    for (final entry in plots.entries)
                      TextButton(
                        onPressed: () =>
                            lookAt(entry.value - const Offset(0, 45), viewport),
                        child: Text(entry.key.label),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
