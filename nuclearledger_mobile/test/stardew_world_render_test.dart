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
    var theme = walnutLedgerTheme();
    if (const bool.fromEnvironment('CAPTURE_WORLD')) {
      final font = File('/System/Library/Fonts/STHeiti Light.ttc');
      if (font.existsSync()) {
        await tester.runAsync(() async {
          final loader = FontLoader('WorldCaptureChinese');
          loader.addFont(
            Future.value(ByteData.sublistView(await font.readAsBytes())),
          );
          await loader.load();
          final icons = FontLoader('MaterialIcons');
          icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
          await icons.load();
        });
        theme = theme.copyWith(
          textTheme: theme.textTheme.apply(fontFamily: 'WorldCaptureChinese'),
        );
      }
    }
    await tester.runAsync(
      () => Future.wait([
        for (final sheet in [
          'outdoors',
          'soil',
          'oak',
          'pine',
          'houses',
          'mill',
          'shed',
        ])
          StardewArt.load(sheet),
      ]),
    );
    await SharedPreferencesAsync().setString(
      ForestIslandStore.storageKey,
      jsonEncode({
        'units': 2811 * 60000,
        'updatedAt': DateTime.now().toIso8601String(),
        'levels': [1, 1, 1, 1, 1, 1],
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
        await File('docs/assets/stardew-world-20261111.png').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
