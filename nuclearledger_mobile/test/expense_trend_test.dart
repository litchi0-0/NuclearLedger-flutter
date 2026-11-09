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
                monthly: [january],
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
}
