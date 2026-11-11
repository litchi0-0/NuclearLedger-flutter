import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'forest_island_pixel_panel.dart';
import 'forest_island_state.dart';
import 'carrot_garden.dart';
import 'forest_world_layout.dart';
import 'forest_world_scene.dart';
import 'stardew_art.dart';

class ForestIslandMap extends StatefulWidget {
  const ForestIslandMap({
    super.key,
    required this.island,
    required this.motion,
    required this.onDetails,
    required this.onUpgrade,
    required this.busy,
    this.onGarden,
  });

  final ForestIsland island;
  final Animation<double> motion;
  final ValueChanged<IslandFacility> onDetails;
  final ValueChanged<IslandFacility> onUpgrade;
  final bool busy;
  final VoidCallback? onGarden;

  @override
  State<ForestIslandMap> createState() => _ForestIslandMapState();
}

class _ForestIslandMapState extends State<ForestIslandMap> {
  static const world = ForestWorldLayout.world;
  static const start = ForestWorldLayout.start;
  static const plots = ForestWorldLayout.plots;
  static const footprints = ForestWorldLayout.footprints;
  static const assetRoot = 'assets/forest_island';
  final camera = TransformationController();
  final scene = ForestWorldScene();
  String? routeSignature;
  List<List<Offset>> routes = const [];

  void inspectProp(ForestProp prop) {
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(prop.label),
        content: Text(switch (prop.kind) {
          'rock' => '长着青苔的石头，松鼠会绕着它走。',
          'flowers' => '小路边的野花，松鼠可以从旁边经过。',
          'woodpile' => '整齐堆放的木柴，留在屋旁备用。',
          _ => '这棵树生长在林间，树干会挡住道路。',
        }),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  IslandFacility? selected;
  Size? lastViewport;

  double fit(Size viewport) =>
      math.max(viewport.width / world.width, viewport.height / world.height);

  @override
  void dispose() {
    camera.dispose();
    super.dispose();
  }

  void lookAt(Offset target, Size viewport, [double scale = 2]) {
    moveCamera(viewport, target * fit(viewport), scale);
  }

  void zoom(Size viewport, double factor) {
    final scale = (camera.value.getMaxScaleOnAxis() * factor).clamp(1.0, 5.0);
    moveCamera(viewport, camera.toScene(viewport.center(Offset.zero)), scale);
  }

  void moveCamera(Size viewport, Offset target, double scale) {
    final center = viewport.center(Offset.zero);
    final left = (center.dx - target.dx * scale).clamp(
      math.min(0.0, viewport.width - world.width * fit(viewport) * scale),
      0.0,
    );
    final top = (center.dy - target.dy * scale).clamp(
      math.min(0.0, viewport.height - world.height * fit(viewport) * scale),
      0.0,
    );
    camera.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(left.toDouble(), top.toDouble(), 0);
  }

  Widget building(IslandFacility facility) {
    final level = widget.island.level(facility);
    final stage = widget.island.stage(facility);
    final art = switch (facility) {
      IslandFacility.berry => CarrotGarden(island: widget.island),
      IslandFacility.nest => StardewSprite(
        sheet: 'houses',
        source: Rect.fromLTWH(
          0,
          stage == IslandBuildingStage.master
              ? 288
              : stage == IslandBuildingStage.expanded
              ? 144
              : 0,
          160,
          144,
        ),
      ),
      IslandFacility.storehouse => const StardewSprite(
        sheet: 'shed',
        source: Rect.fromLTWH(0, 0, 112, 128),
      ),
      IslandFacility.mill => Stack(
        children: const [
          Positioned.fill(
            child: StardewSprite(
              sheet: 'mill',
              source: Rect.fromLTWH(0, 0, 64, 128),
            ),
          ),
          Positioned(
            left: 50,
            right: 50,
            top: 48,
            height: 135,
            child: StardewSprite(
              sheet: 'mill',
              source: Rect.fromLTWH(64, 0, 32, 32),
            ),
          ),
        ],
      ),
      _ => Image.asset(
        '$assetRoot/${facility.name}.webp',
        filterQuality: FilterQuality.none,
        semanticLabel: facility.label,
      ),
    };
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
            child: KeyedSubtree(
              key: ValueKey('built-${facility.name}'),
              child: art,
            ),
          ),
        ),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.$1,
            shape: islandPixelShape,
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

  Widget buildingActions(IslandFacility facility) {
    final level = widget.island.level(facility);
    final maxed = level >= facility.maxLevel;
    final cost = widget.island.cost(facility);
    return IslandPixelPanel(
      child: Wrap(
        alignment: WrapAlignment.center,
        children: [
          if (facility == IslandFacility.berry && widget.onGarden != null)
            TextButton(onPressed: widget.onGarden, child: const Text('种胡萝卜')),
          TextButton(
            onPressed: () => widget.onDetails(facility),
            child: const Text('详情'),
          ),
          TextButton(
            onPressed: widget.busy || maxed || widget.island.coins < cost
                ? null
                : () => widget.onUpgrade(facility),
            child: Text(maxed ? '已满级' : '升级 · $cost'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final built = plots.keys
        .where((facility) => widget.island.level(facility) > 0)
        .toSet();
    final depthOrder = built.toList()
      ..sort((first, second) => plots[first]!.dy.compareTo(plots[second]!.dy));
    final signature = widget.island.levels.join(',');
    if (signature != routeSignature) {
      routeSignature = signature;
      final obstacles = [
        for (final facility in built)
          Rect.fromLTWH(
            plots[facility]!.dx - footprints[facility]!.width / 2,
            plots[facility]!.dy -
                footprints[facility]!.height *
                    (facility == IslandFacility.berry ? 1 : .45),
            footprints[facility]!.width,
            footprints[facility]!.height *
                (facility == IslandFacility.berry ? 1 : .45),
          ),
      ];
      final stops = [
        if (built.isEmpty) const Offset(850, 2100),
        for (final facility in built) plots[facility]! + const Offset(0, 30),
      ];
      routes = [for (final stop in stops) scene.route(start, stop, obstacles)]
          .where((route) => route.isNotEmpty)
          .toList();
    }
    final objects = <(double, Widget)>[
      for (final prop in scene.props)
        (
          prop.anchor.dy,
          Positioned.fromRect(
            key: ValueKey(prop.id),
            rect: prop.bounds,
            child: Semantics(
              button: true,
              label: prop.label,
              child: GestureDetector(
                onTap: () => inspectProp(prop),
                child: ForestPropView(prop: prop),
              ),
            ),
          ),
        ),
      for (final facility in depthOrder)
        (
          plots[facility]!.dy,
          Positioned(
            key: ValueKey('world-building-${facility.name}'),
            left: plots[facility]!.dx - footprints[facility]!.width / 2,
            top: plots[facility]!.dy - footprints[facility]!.height,
            width: footprints[facility]!.width,
            height: footprints[facility]!.height,
            child: Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => selected = facility),
                child: building(facility),
              ),
            ),
          ),
        ),
    ]..sort((first, second) => first.$1.compareTo(second.$1));
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        final sceneScale = fit(viewport);
        final safe = MediaQuery.paddingOf(context);
        if (lastViewport != viewport && !viewport.isEmpty) {
          lastViewport = viewport;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && lastViewport == viewport) {
              lookAt(ForestWorldLayout.homeView, viewport, 3.3);
            }
          });
        }
        return ColoredBox(
          color: const Color(0xff233629),
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: camera,
                  constrained: false,
                  alignment: Alignment.topLeft,
                  minScale: 1,
                  maxScale: 5,
                  child: SizedBox.fromSize(
                    size: Size(
                      world.width * sceneScale,
                      world.height * sceneScale,
                    ),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox.fromSize(
                        size: world,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                onTap: () => setState(() => selected = null),
                                child: ForestTerrain(scene: scene),
                              ),
                            ),
                            Positioned.fill(
                              child: AnimatedBuilder(
                                animation: widget.motion,
                                builder: (context, _) {
                                  final progress =
                                      widget.motion.value *
                                      math.max(1, routes.length);
                                  final route = routes.isEmpty
                                      ? [start]
                                      : routes[progress.floor() %
                                            routes.length];
                                  final phase = progress % 1;
                                  final fraction = phase < .5
                                      ? phase * 2
                                      : (1 - phase) * 2;
                                  final step = fraction * (route.length - 1);
                                  final index = step.floor();
                                  final anchor = Offset.lerp(
                                    route[index],
                                    route[math.min(
                                      index + 1,
                                      route.length - 1,
                                    )],
                                    step - index,
                                  )!;
                                  final direction =
                                      route[math.min(
                                            index + 1,
                                            route.length - 1,
                                          )]
                                          .dx -
                                      route[index].dx;
                                  return Stack(
                                    children: [
                                      for (final object in objects)
                                        if (object.$1 <= anchor.dy) object.$2,
                                      Positioned(
                                        left: anchor.dx - 36,
                                        top: anchor.dy - 63,
                                        child: IgnorePointer(
                                          child: Transform.flip(
                                            flipX: phase < .5
                                                ? direction < 0
                                                : direction > 0,
                                            child: Image.asset(
                                              '$assetRoot/squirrel.webp',
                                              filterQuality: FilterQuality.none,
                                              width: 72,
                                              height: 72,
                                              semanticLabel: '小松鼠',
                                            ),
                                          ),
                                        ),
                                      ),
                                      for (final object in objects)
                                        if (object.$1 > anchor.dy) object.$2,
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: safe.right + 8,
                bottom: safe.bottom + 8,
                child: IslandPixelPanel(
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
                        onPressed: () =>
                            lookAt(world.center(Offset.zero), viewport, 1),
                        icon: const Icon(Icons.fit_screen),
                      ),
                      PopupMenuButton<IslandFacility>(
                        tooltip: '定位建筑',
                        icon: const Icon(Icons.place_outlined),
                        onSelected: (facility) =>
                            lookAt(plots[facility]!, viewport, 4),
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
              if (selected case final facility?)
                AnimatedBuilder(
                  animation: camera,
                  builder: (context, child) {
                    final anchor = MatrixUtils.transformPoint(
                      camera.value,
                      (plots[facility]! -
                              Offset(
                                0,
                                footprints[facility]!.height *
                                    widget.island.stage(facility).scale,
                              )) *
                          sceneScale,
                    );
                    final foot = MatrixUtils.transformPoint(
                      camera.value,
                      plots[facility]! * sceneScale,
                    );
                    if (foot.dx < 0 ||
                        foot.dx > viewport.width ||
                        foot.dy < 0 ||
                        anchor.dy > viewport.height) {
                      return const SizedBox.shrink();
                    }
                    final width = math.min(228.0, viewport.width);
                    return Positioned(
                      width: width,
                      left: (anchor.dx - width / 2).clamp(
                        0.0,
                        viewport.width - width,
                      ),
                      top: math.max(safe.top + 54, anchor.dy - 56),
                      child: child!,
                    );
                  },
                  child: buildingActions(facility),
                ),
            ],
          ),
        );
      },
    );
  }
}
