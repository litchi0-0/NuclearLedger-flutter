import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/ledger_theme.dart';
import 'package:nuclearledger_mobile/main.dart';
import 'package:nuclearledger_mobile/recurring_ledger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('主页像素风可完整渲染，背景卡片与账单齐全', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    // 测试环境无平台侧 handler，未 mock 的 invoke 会永久 pending，
    // 卡住 initState 的 readSystemPet，walnut.load() 永不执行、横幅不显示。
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('nuclearledger/walnut_overlay'),
      (call) async => null,
    );
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final theme = walnutLedgerTheme();
    if (const bool.fromEnvironment('CAPTURE_HOME')) {
      await tester.runAsync(() async {
        final pixel = FontLoader('FusionPixel');
        pixel.addFont(
          rootBundle.load(
            'assets/fonts/fusion-pixel-12px-proportional-zh_hans-subset.ttf',
          ),
        );
        await pixel.load();
        final icons = FontLoader('MaterialIcons');
        icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
      });
    }
    // 注入本月账单：ledger.entries.v1 有数据即自动激活核桃横幅。
    final entries = [
      Entry(DateTime(2026, 11, 11), false, '餐饮', 2500, '午饭·面馆'),
      Entry(DateTime(2026, 11, 10), false, '交通', 600, ''),
      Entry(DateTime(2026, 11, 10), true, '工资', 1200000, ''),
    ];
    await SharedPreferencesAsync().setString(
      LocalLedger.key,
      jsonEncode([for (final entry in entries) entry.toJson()]),
    );
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: MaterialApp(theme: theme, home: const LedgerHome()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('核记账'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('记一笔'), findsOneWidget);
    expect(find.textContaining('核桃'), findsWidgets);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_HOME')) {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('docs/assets/stardew-home-20261111.png').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
