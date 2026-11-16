import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/forest_island_page.dart';
import 'package:nuclearledger_mobile/forest_island_state.dart';
import 'package:nuclearledger_mobile/ledger_theme.dart';
import 'package:nuclearledger_mobile/stardew_art.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('六建筑原版图集场景可完整渲染，保留地图入口', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final theme = walnutLedgerTheme();
    if (const bool.fromEnvironment('CAPTURE_WORLD')) {
      await tester.runAsync(() async {
        final loader = FontLoader('FusionPixel');
        loader.addFont(
          rootBundle.load(
            'assets/fonts/fusion-pixel-12px-proportional-zh_hans-subset.ttf',
          ),
        );
        await loader.load();
        final icons = FontLoader('MaterialIcons');
        icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
      });
    }
    await tester.runAsync(
      () => Future.wait([
        for (final sheet in [
          'outdoors',
          'soil',
          'fence',
          'oak',
          'pine',
          'houses',
          'mill',
          'shed',
        ])
          StardewArt.load(sheet),
      ]),
    );
    final now = DateTime.now();
    await SharedPreferencesAsync().setString(
      ForestIslandStore.storageKey,
      jsonEncode({
        'units': 2811 * 60000,
        'updatedAt': now.toIso8601String(),
        'levels': [1, 1, 1, 1, 1, 1],
        'carrots': [
          for (var bed = 0; bed < ForestIsland.carrotBeds; bed++)
            bed < 4
                ? null
                : (bed < 8 ? now : now.subtract(const Duration(minutes: 11)))
                      .toIso8601String(),
        ],
      }),
    );
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const ForestIslandPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future.wait([
        for (final file in ['squirrel', 'rock', 'pond', 'observatory'])
          precacheImage(
            AssetImage('assets/forest_island/$file.webp'),
            capture.currentContext!,
          ),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('松鼠岛 · 6/6'), findsOneWidget);
    expect(find.text('建造'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_WORLD')) {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('docs/assets/stardew-garden-20261116.png').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        image.dispose();
      });
    }
    await tester.tap(find.byKey(const ValueKey('built-berry')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('种胡萝卜'));
    await tester.pumpAndSettle();
    expect(find.text('生长中'), findsNWidgets(4));
    final matureBed = find.byKey(const ValueKey('carrot-bed-8'));
    await tester.ensureVisible(matureBed);
    await tester.pumpAndSettle();
    await tester.tap(matureBed);
    await tester.pumpAndSettle();
    final saved = ForestIsland.fromJson(
      jsonDecode(
        (await SharedPreferencesAsync().getString(
          ForestIslandStore.storageKey,
        ))!,
      ) as Map<String, dynamic>,
    );
    expect(saved.coins, greaterThanOrEqualTo(2819));
    expect(saved.plantedAt(8), isNull);
    expect(saved.plantedAt(4), now);
    await tester.tap(find.byTooltip('关闭菜园'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
