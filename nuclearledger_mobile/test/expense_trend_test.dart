import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/expense_trend.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/stats.dart';

void main() {
  test('当期含零支出期间但不含未来，历史按完整期间统计', () {
    final rows = [
      Entry(DateTime(2024, 2, 1), false, '餐饮', 600, ''),
      Entry(DateTime(2024, 2, 1), false, '餐饮', 100, ''),
      Entry(DateTime(2024, 2, 2), true, '工资', 900, ''),
      Entry(DateTime(2024, 2, 4), false, '交通', 200, ''),
      Entry(DateTime(2024, 1, 1), false, '购物', 1200, ''),
    ];
    final today = DateTime(2024, 2, 3);
    final month = DateTime(2024, 2);
    expect(expenseTrend(rows, month, annual: false, today: today), [700, 0, 0]);
    expect(expenseTrend(rows, month, annual: true, today: today), [1200, 700]);
    expect(
      expenseTrend(rows, month, annual: false, today: DateTime(2025)),
      hasLength(29),
    );
  });

  testWidgets('窄屏可在日均和月均之间切换', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final january = Entry(DateTime(2020, 1, 1), false, '餐饮', 37200, '');
    final february = Entry(DateTime(2020, 2, 1), false, '交通', 12400, '');
    final otherYear = Entry(DateTime(2021, 1, 1), false, '购物', 8000, '');
    var annual = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, update) => StatsContent(
                all: [january, february, otherYear],
                month: DateTime(2020, 1),
                income: false,
                annual: annual,
                onIncome: (_) {},
                onPeriodChanged: (value) => update(() => annual = value),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('日均花费 ¥12.00'), findsOneWidget);
    await tester.tap(find.text('当年'));
    await tester.pumpAndSettle();
    expect(find.textContaining('月均花费 ¥41.33'), findsOneWidget);
    expect(find.text('当年支出占比'), findsOneWidget);
    expect(find.text('¥496.00'), findsOneWidget);
    expect(find.text('75.0%'), findsOneWidget);
    expect(find.text('25.0%'), findsOneWidget);
    expect(find.text('购物'), findsNothing);
  });

  test('累计前缀和', () {
    expect(cumulativeTotals([]), isEmpty);
    expect(cumulativeTotals([500]), [500]);
    expect(cumulativeTotals([100, 0, 50]), [100, 100, 150]);
  });

  Widget host(ExpenseTrend child) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: Center(child: child)),
    ),
  );

  testWidgets('当月有预算：累计汇总行与日均可花', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [
            Entry(DateTime(now.year, now.month, 1), false, '餐饮', 125500, ''),
            Entry(DateTime(now.year, now.month, 2), false, '交通', 40000, ''),
          ],
          month: DateTime(now.year, now.month),
          annual: false,
          onPeriodChanged: (_) {},
          budgetCents: 300000,
        ),
      ),
    );
    expect(find.textContaining('预算 ¥3000.00'), findsOneWidget);
    expect(find.textContaining('已花 ¥1655.00'), findsOneWidget);
    expect(find.textContaining('日均可花'), findsOneWidget);
    expect(find.textContaining('剩 '), findsOneWidget);
    expect(find.text('赭橙线：累计支出 · 金线：月预算'), findsOneWidget);
    expect(find.byTooltip('编辑月预算'), findsOneWidget);
  });

  testWidgets('超支：已超支文案', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [
            Entry(DateTime(now.year, now.month, 1), false, '餐饮', 125500, ''),
          ],
          month: DateTime(now.year, now.month),
          annual: false,
          onPeriodChanged: (_) {},
          budgetCents: 50000,
        ),
      ),
    );
    expect(find.textContaining('已超支 ¥755.00'), findsOneWidget);
  });

  testWidgets('过去月有预算：无剩余日均行', (tester) async {
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [Entry(DateTime(2020, 1, 5), false, '餐饮', 37200, '')],
          month: DateTime(2020, 1),
          annual: false,
          onPeriodChanged: (_) {},
          budgetCents: 300000,
        ),
      ),
    );
    expect(find.textContaining('预算 ¥3000.00'), findsOneWidget);
    expect(find.textContaining('已花 ¥372.00'), findsOneWidget);
    expect(find.textContaining('日均可花'), findsNothing);
  });

  testWidgets('未设置预算：维持日均花费', (tester) async {
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [Entry(DateTime(2020, 1, 5), false, '餐饮', 37200, '')],
          month: DateTime(2020, 1),
          annual: false,
          onPeriodChanged: (_) {},
          onEditBudget: () {},
        ),
      ),
    );
    expect(find.textContaining('日均花费'), findsOneWidget);
    expect(find.textContaining('设置月预算'), findsOneWidget); // 未设置入口
    expect(find.byTooltip('编辑月预算'), findsNothing);
  });

  testWidgets('当年模式：月预算虚线图例、无剩余行', (tester) async {
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [Entry(DateTime(2020, 3, 5), false, '餐饮', 37200, '')],
          month: DateTime(2020, 6),
          annual: true,
          onPeriodChanged: (_) {},
          budgetCents: 300000,
        ),
      ),
    );
    expect(find.textContaining('月均花费'), findsOneWidget);
    expect(find.text('赭橙线：月支出 · 金色虚线：月预算'), findsOneWidget);
    expect(find.textContaining('日均可花'), findsNothing);
  });

  testWidgets('编辑与设置入口回调', (tester) async {
    var tapped = 0;
    final now = DateTime.now();
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [Entry(DateTime(now.year, now.month, 1), false, '餐饮', 5000, '')],
          month: DateTime(now.year, now.month),
          annual: false,
          onPeriodChanged: (_) {},
          budgetCents: 300000,
          onEditBudget: () => tapped++,
        ),
      ),
    );
    await tester.tap(find.byTooltip('编辑月预算'));
    expect(tapped, 1);

    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: [Entry(DateTime(2020, 1, 5), false, '餐饮', 37200, '')],
          month: DateTime(2020, 1),
          annual: false,
          onPeriodChanged: (_) {},
          onEditBudget: () => tapped++,
        ),
      ),
    );
    await tester.tap(find.text('设置月预算'));
    expect(tapped, 2);
  });

  testWidgets('未来月有预算：空数据点击图表不崩溃', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(
      host(
        ExpenseTrend(
          rows: const [],
          month: DateTime(now.year, now.month + 1),
          annual: false,
          onPeriodChanged: (_) {},
          budgetCents: 300000,
        ),
      ),
    );
    await tester.tap(
      find.byWidgetPredicate((w) => w is SizedBox && w.height == 138),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
