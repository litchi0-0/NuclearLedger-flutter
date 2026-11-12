import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/stats.dart';

void main() {
  test('占比色板为验证过的果茶 6 色（最优环序）', () {
    expect(statsCategoryPalette, const [
      Color(0xff3e966a), // 豆绿
      Color(0xff8d6bb8), // 莓紫
      Color(0xffd97f35), // 杏橙
      Color(0xffb95577), // 干玫
      Color(0xffb78c22), // 蜂蜜金
      Color(0xff3b7fb8), // 湖蓝
    ]);
  });

  testWidgets('占比图例按金额降序使用果茶色板，近六月图例仍是深绿/锈棕', (tester) async {
    final entries = [
      Entry(DateTime(2024, 2, 1), false, '餐饮', 105200, ''),
      Entry(DateTime(2024, 2, 2), false, '购物', 78900, ''),
      Entry(DateTime(2024, 2, 3), false, '交通', 52600, ''),
      Entry(DateTime(2024, 2, 4), false, '居住', 39400, ''),
      Entry(DateTime(2024, 2, 5), false, '娱乐', 29600, ''),
      Entry(DateTime(2024, 2, 6), false, '医疗', 23000, ''),
    ];
    await tester.pumpWidget(
      MaterialApp(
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
    );
    final dots = find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle,
    );
    final colors = [
      for (final d in dots.evaluate())
        ((d.widget as DecoratedBox).decoration as BoxDecoration).color!,
    ];
    // 前 6 个圆点是占比图例（按金额降序 = 色板顺序），后 2 个是近六月图例。
    expect(colors.sublist(0, 6), statsCategoryPalette);
    expect(colors[6], const Color(0xff28554b)); // ledgerGreen 不动
    expect(colors[7], const Color(0xff984520)); // ledgerRust 不动
  });
}
