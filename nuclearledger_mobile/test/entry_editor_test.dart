import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/entry_editor.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/ledger_theme.dart';

void main() {
  testWidgets('窄屏新增只显示金额和最近常用的三个分类', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 620));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final history = [
      for (var i = 0; i < 40; i++)
        Entry(DateTime(2026, 1, i + 1), false, '历史旧类', 100, ''),
      for (var i = 0; i < 30; i++)
        Entry(
          DateTime(2026, 3, i + 1),
          false,
          i < 12
              ? '餐饮'
              : i < 22
              ? '交通'
              : i < 29
              ? '日用'
              : '娱乐',
          100,
          '',
        ),
      Entry(DateTime(2026, 4), true, '兼职', 100, ''),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: walnutLedgerTheme(),
        home: EntryEditor(entry: null, knownCategories: history),
      ),
    );
    await tester.pumpAndSettle();

    List<String> visibleCategories() => tester
        .widgetList<ActionChip>(find.byType(ActionChip))
        .map((chip) => ((chip.label as ConstrainedBox).child as Text).data!)
        .toList();

    expect(find.byType(TextFormField), findsOneWidget);
    expect(visibleCategories(), ['餐饮', '交通', '日用']);

    await tester.tap(find.byTooltip('切换收支'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收入'));
    await tester.pumpAndSettle();
    expect(visibleCategories(), ['兼职', '工资', '奖金']);

    await tester.tap(find.text('更多分类'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('其他收入'));
    await tester.pumpAndSettle();
    expect(find.text('已选：其他收入'), findsOneWidget);
  });
}
