import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nuclearledger_mobile/forest_island_page.dart';
import 'package:nuclearledger_mobile/forest_island_map.dart';
import 'package:nuclearledger_mobile/forest_world_layout.dart';
import 'package:nuclearledger_mobile/forest_island_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  final start = DateTime.utc(2026, 11, 10);

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('松鼠全部设施限制在大世界左下区域，其他区域留给未来居民', () {
    final region = ForestWorldLayout.squirrelRegion;
    expect(ForestWorldLayout.plots.length, IslandFacility.values.length);
    for (final anchor in ForestWorldLayout.plots.values) {
      expect(region.contains(anchor), isTrue);
    }
    expect(region.contains(ForestWorldLayout.start), isTrue);
    expect(region.right, lessThan(ForestWorldLayout.world.width / 2));
    expect(region.top, greaterThan(ForestWorldLayout.world.height / 2));
  });

  test('新岛赠送金币，按时间收益且保留不足一分钟的部分', () {
    final island = ForestIsland.fresh(start);
    expect(island.coins, 120);
    final half = island.settle(start.add(const Duration(seconds: 30)));
    expect(half.coins, 120);
    expect(half.settle(start.add(const Duration(minutes: 1))).coins, 121);
  });

  test('离线收益封顶八小时，结算后不能重复领取', () {
    final now = start.add(const Duration(days: 2));
    final settled = ForestIsland.fresh(start).settle(now);
    expect(settled.coins, 600);
    expect(settled.settle(now).coins, 600);
  });

  test('升级前按旧产速结算，升级后提速，余额不足不能购买', () {
    final before = ForestIsland.fresh(start);
    final upgraded = before.buy(
      IslandFacility.berry,
      start.add(const Duration(minutes: 1)),
    )!;
    expect(upgraded.coins, 61);
    expect(upgraded.rate, 2);
    expect(upgraded.settle(start.add(const Duration(minutes: 2))).coins, 63);
    expect(upgraded.buy(IslandFacility.pond, upgraded.updatedAt), isNull);
  });

  test('时间回拨不增加收益且不后移结算锚点', () {
    final island = ForestIsland.fresh(start);
    final earlier = island.settle(start.subtract(const Duration(hours: 1)));
    expect(earlier.updatedAt, start);
    expect(earlier.settle(start.add(const Duration(minutes: 1))).coins, 121);
  });

  test('胡萝卜播种扣费、十分钟成熟、收获只能领取一次', () {
    final fresh = ForestIsland.fresh(start);
    expect(fresh.tendCarrot(0, start), isNull);
    final garden = fresh.buy(IslandFacility.berry, start)!;
    final planted = garden.tendCarrot(0, start)!;
    expect(planted.coins, 58);
    expect(
      planted.tendCarrot(0, start.add(const Duration(minutes: 9))),
      isNull,
    );
    final reopened = ForestIsland.fromJson(planted.toJson());
    final mature = start.add(const Duration(minutes: 10));
    expect(reopened.carrotReady(0, mature), isTrue);
    final harvest = reopened.tendCarrot(0, mature)!;
    expect(harvest.coins, 86);
    expect(harvest.plantedAt(0), isNull);
    final replanted = harvest.tendCarrot(0, mature)!;
    expect(replanted.coins, 84);
    expect(replanted.carrotReady(0, mature), isFalse);
  });

  test('旧存档菜地为空，升级和离线结算保留作物，离线成熟不枯萎', () {
    final old = ForestIsland.fromJson({
      'units': 10000 * 60000,
      'updatedAt': start.toIso8601String(),
      'levels': [1, 1, 0],
    });
    expect(old.plantedAt(0), isNull);
    final planted = old.tendCarrot(0, start)!;
    final upgraded = planted.buy(IslandFacility.nest, start)!;
    final later = start.add(const Duration(days: 3));
    final offline = upgraded.settle(later);
    expect(offline.plantedAt(0), start);
    expect(offline.carrotReady(0, later), isTrue);
    expect(offline.tendCarrot(-1, later), isNull);
    expect(offline.tendCarrot(12, later), isNull);
    expect(
      offline.carrotReady(0, start.subtract(const Duration(days: 1))),
      isFalse,
    );
  });

  test('余额不足不能播种，菜地存档结构校验', () {
    final poor = ForestIsland(units: 0, updatedAt: start, levels: const [1]);
    expect(poor.tendCarrot(0, start), isNull);
    expect(
      () => ForestIsland.fromJson({
        'units': 0,
        'updatedAt': start.toIso8601String(),
        'levels': [1, 0, 0],
        'carrots': ['2026-11-11'],
      }),
      throwsFormatException,
    );
  });

  test('三建筑旧存档保留等级和产速，新地块从零开始', () {
    final island = ForestIsland.fromJson({
      'units': 1000 * 60000,
      'updatedAt': start.toIso8601String(),
      'levels': [4, 2, 1],
    });
    expect(island.coins, 1000);
    expect(island.rate, 12);
    expect(island.level(IslandFacility.mill), 0);
    final bought = island.buy(IslandFacility.mill, start)!;
    expect(bought.coins, 740);
    expect(bought.rate, 16);
    final reopened = ForestIsland.fromJson(bought.toJson());
    expect(reopened.level(IslandFacility.berry), 4);
    expect(reopened.level(IslandFacility.mill), 1);
  });

  test('不同建筑有各自上限，五级和十级切换外观阶段', () {
    const mill = IslandFacility.mill;
    expect(IslandFacility.storehouse.maxLevel, 16);
    expect(IslandFacility.observatory.maxLevel, 20);
    var island = ForestIsland(units: 10000000 * 60000, updatedAt: start);
    for (var level = 1; level <= 12; level++) {
      island = island.buy(mill, start)!;
      if (level == 4) expect(island.stage(mill), IslandBuildingStage.starter);
      if (level == 5) expect(island.stage(mill), IslandBuildingStage.expanded);
      if (level == 10) expect(island.stage(mill), IslandBuildingStage.master);
    }
    expect(island.buy(mill, start), isNull);
  });

  test('存档重开保留设施与收益，并防止同时重复购买', () async {
    var now = start;
    final prefs = SharedPreferencesAsync();
    final game = ForestIslandStore(prefs, clock: () => now);
    await game.load();
    final results = await Future.wait([
      game.buy(IslandFacility.berry),
      game.buy(IslandFacility.berry),
    ]);
    expect(results, [true, false]);
    now = start.add(const Duration(hours: 1));
    final reopened = ForestIslandStore(prefs, clock: () => now);
    await reopened.load();
    expect(reopened.island!.level(IslandFacility.berry), 1);
    expect(reopened.island!.coins, 180);
    final again = ForestIslandStore(prefs, clock: () => now);
    await again.load();
    expect(again.welcomeCoins, 0);
    game.dispose();
    reopened.dispose();
    again.dispose();
  });

  testWidgets('短横屏大字号下可缩放地图并通过建造面板购买', (tester) async {
    final orientations = <List<Object?>>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add(List<Object?>.from(call.arguments as List));
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.binding.setSurfaceSize(const Size(740, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      ForestIslandStore.storageKey,
      '{"units":21600000,"updatedAt":"${DateTime.now().toIso8601String()}","levels":[0,0,0]}',
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.6),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const ForestIslandPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(orientations.single, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    expect(find.text('360 金币'), findsOneWidget);
    expect(find.text('松鼠岛 · 0/6'), findsOneWidget);
    expect(find.byKey(const ValueKey('built-berry')), findsNothing);
    expect(find.textContaining('用地'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName.endsWith('/plot.webp'),
      ),
      findsNothing,
    );
    final viewer = find.byType(InteractiveViewer);
    final camera = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    expect(camera.value.getMaxScaleOnAxis(), closeTo(3.3, 0.01));
    await tester.tap(find.byTooltip('放大地图'));
    await tester.pumpAndSettle();
    expect(camera.value.getMaxScaleOnAxis(), closeTo(4.62, 0.01));
    final previousX = camera.value.getTranslation().x;
    await tester.drag(viewer, const Offset(-110, -25));
    await tester.pumpAndSettle();
    expect(camera.value.getTranslation().x, lessThan(previousX));
    await tester.tap(find.byTooltip('缩小地图'));
    await tester.pumpAndSettle();
    expect(camera.value.getMaxScaleOnAxis(), closeTo(3.3, 0.01));
    await tester.tap(find.byTooltip('全岛总览'));
    await tester.pumpAndSettle();
    expect(camera.value.getTranslation().x, 0);
    expect(camera.value.getTranslation().y, lessThan(0));
    await tester.drag(viewer, const Offset(0, 115));
    await tester.pumpAndSettle();
    expect(camera.value.getTranslation().y, closeTo(0, 1));
    await tester.tap(find.byTooltip('全岛总览'));
    await tester.pumpAndSettle();
    expect(find.text('建造 · 60 金币'), findsNothing);
    await tester.tap(find.text('建造'));
    await tester.pumpAndSettle();
    final build = find.text('建造 · 60 金币');
    await tester.scrollUntilVisible(build, 200);
    await tester.pumpAndSettle();
    await tester.tap(build);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('关闭建造面板'));
    await tester.pumpAndSettle();
    expect(find.text('300 金币'), findsOneWidget);
    expect(find.text('每分钟 +2'), findsOneWidget);
    expect(find.text('松鼠岛 · 1/6'), findsOneWidget);
    expect(find.byKey(const ValueKey('built-berry')), findsOneWidget);
    expect(find.text('Lv.1 · 初建'), findsOneWidget);
    expect(find.text('浆果花园用地'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('定位建筑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('胡萝卜菜园'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('built-berry')));
    await tester.pumpAndSettle();
    expect(find.text('升级 · 240'), findsOneWidget);
    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();
    expect(find.text('胡萝卜菜园'), findsOneWidget);
    final bed = find.byKey(const ValueKey('carrot-bed-0'));
    await tester.ensureVisible(bed);
    await tester.pumpAndSettle();
    await tester.tap(bed);
    await tester.pumpAndSettle();
    expect(find.text('生长中'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭菜园'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('升级 · 240'));
    await tester.pumpAndSettle();
    expect(find.text('Lv.2 · 初建'), findsOneWidget);
    expect(find.text('58 金币'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(const Size(320, 740));
    await tester.pumpAndSettle();
    expect(find.text('建造'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(orientations.last, isEmpty);
  });

  test('设施满级后不能继续购买，非法存档不会被覆盖', () async {
    final maxed = ForestIsland(
      units: 10000000 * 60000,
      updatedAt: start,
      levels: const [20, 20, 20],
    );
    expect(maxed.buy(IslandFacility.berry, start), isNull);
    final prefs = SharedPreferencesAsync();
    await prefs.setString(ForestIslandStore.storageKey, 'broken save');
    final game = ForestIslandStore(prefs);
    await expectLater(game.load(), throwsFormatException);
    expect(game.island, isNull);
    expect(await prefs.getString(ForestIslandStore.storageKey), 'broken save');
    game.dispose();
  });

  testWidgets('地图上的建筑使用不同尺寸并只显示已建造设施', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForestIslandMap(
            island: ForestIsland(
              units: 0,
              updatedAt: start,
              levels: const [1, 1, 1, 0, 0, 0],
            ),
            motion: const AlwaysStoppedAnimation(0),
            onDetails: (_) {},
            onUpgrade: (_) {},
            busy: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final garden = tester.getSize(find.byKey(const ValueKey('built-berry')));
    final house = tester.getSize(find.byKey(const ValueKey('built-nest')));
    final pond = tester.getSize(find.byKey(const ValueKey('built-pond')));
    expect(garden.width, greaterThan(house.width));
    expect(garden.height, greaterThan(house.height));
    expect(pond.width, greaterThan(house.width));
    expect(pond.height, lessThan(house.height));
    expect(find.byKey(const ValueKey('built-mill')), findsNothing);
    expect(find.textContaining('用地'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
