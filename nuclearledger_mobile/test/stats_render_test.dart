import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/ledger_theme.dart';
import 'package:nuclearledger_mobile/stats.dart';

void main() {
  testWidgets('统计页占比图可完整渲染（CAPTURE_STATS 时出截图）', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    if (const bool.fromEnvironment('CAPTURE_STATS')) {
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
    final entries = [
      Entry(DateTime(2024, 2, 1), false, '餐饮', 105200, '午饭·面馆'),
      Entry(DateTime(2024, 2, 2), false, '购物', 78900, ''),
      Entry(DateTime(2024, 2, 3), false, '交通', 52600, ''),
      Entry(DateTime(2024, 2, 4), false, '居住', 39400, ''),
      Entry(DateTime(2024, 2, 5), false, '娱乐', 29600, ''),
      Entry(DateTime(2024, 2, 6), false, '医疗', 23000, ''),
      Entry(DateTime(2024, 1, 15), true, '工资', 880000, ''),
    ];
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: MaterialApp(
          theme: walnutLedgerTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatsContent(
                all: entries,
                month: DateTime(2024, 2),
                income: false,
                annual: false,
                onIncome: (_) {},
                onPeriodChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('当月支出占比'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('医疗'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_STATS')) {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes =
            (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('docs/assets/stats-fruit-tea-20261112.png').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('统计页预算模式可完整渲染（CAPTURE_STATS 时出截图）', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    if (const bool.fromEnvironment('CAPTURE_STATS')) {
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
    final entries = [
      Entry(DateTime(2024, 2, 1), false, '餐饮', 105200, '午饭·面馆'),
      Entry(DateTime(2024, 2, 2), false, '购物', 78900, ''),
      Entry(DateTime(2024, 2, 3), false, '交通', 52600, ''),
      Entry(DateTime(2024, 2, 4), false, '居住', 39400, ''),
      Entry(DateTime(2024, 2, 5), false, '娱乐', 29600, ''),
      Entry(DateTime(2024, 2, 6), false, '医疗', 23000, ''),
    ];
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: MaterialApp(
          theme: walnutLedgerTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatsContent(
                all: entries,
                month: DateTime(2024, 2),
                income: false,
                annual: false,
                budgetCents: 400000,
                onIncome: (_) {},
                onPeriodChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('预算 ¥4000.00'), findsOneWidget);
    expect(find.textContaining('已花 ¥3287.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_STATS')) {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes =
            (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('docs/assets/stats-budget-20261112.png').writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        image.dispose();
      });
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
