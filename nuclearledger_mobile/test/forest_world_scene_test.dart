import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/forest_world_scene.dart';
import 'package:nuclearledger_mobile/forest_world_layout.dart';
import 'package:nuclearledger_mobile/forest_island_state.dart';

void main() {
  test('场景地形与物件独立存在，水面不可通行，桥与路有独立地块', () {
    final scene = ForestWorldScene();
    expect(scene.props.length, greaterThan(50));
    expect(
      scene.props.map((prop) => prop.id).toSet().length,
      scene.props.length,
    );
    expect(scene.tileAt(const Offset(2640, 0)), ForestTile.water);
    expect(scene.tileAt(const Offset(2470, 1440)), ForestTile.bridge);
    expect(scene.tileAt(const Offset(740, 2000)), ForestTile.path);
  });

  test('松鼠路径绕过建筑和树干，每一步连续且不离开自己的区域', () {
    final scene = ForestWorldScene();
    const wall = Rect.fromLTWH(780, 2010, 40, 120);
    final path = scene.route(ForestWorldLayout.start, const Offset(900, 2070), [
      wall,
    ]);
    expect(path.length, greaterThan(5));
    for (var index = 0; index < path.length; index++) {
      expect(scene.walkable(path[index], [wall]), isTrue);
      if (index > 0) {
        expect((path[index] - path[index - 1]).distance, 40);
      }
    }
    expect(
      scene.route(ForestWorldLayout.start, const Offset(3000, 2000), []),
      isEmpty,
    );
    final tree = scene.props.firstWhere(
      (prop) => ForestWorldLayout.squirrelRegion.contains(prop.anchor),
    );
    expect(scene.walkable(tree.obstacle.center, []), isFalse);
  });

  test('现有所有建筑入口在松鼠区内仍可通过步行到达', () {
    final scene = ForestWorldScene();
    final obstacles = [
      for (final facility in IslandFacility.values)
        Rect.fromLTWH(
          ForestWorldLayout.plots[facility]!.dx -
              ForestWorldLayout.footprints[facility]!.width / 2,
          ForestWorldLayout.plots[facility]!.dy -
              ForestWorldLayout.footprints[facility]!.height *
                  (facility == IslandFacility.berry ? 1 : .45),
          ForestWorldLayout.footprints[facility]!.width,
          ForestWorldLayout.footprints[facility]!.height *
              (facility == IslandFacility.berry ? 1 : .45),
        ),
    ];
    for (final facility in IslandFacility.values) {
      final path = scene.route(
        ForestWorldLayout.start,
        ForestWorldLayout.plots[facility]! + const Offset(0, 30),
        obstacles,
      );
      expect(path, isNotEmpty, reason: facility.label);
    }
  });
}
