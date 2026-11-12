import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/monthly_budget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('预算读写清除往返', () async {
    // 本机 shared_preferences 版本在构造时即校验平台实例，
    // 故先注入 InMemory 平台再构造（仅顺序适配，断言意图不变）。
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final prefs = SharedPreferencesAsync();
    expect(await readMonthlyBudget(prefs), isNull);
    await writeMonthlyBudget(prefs, 300000);
    expect(await readMonthlyBudget(prefs), 300000);
    await clearMonthlyBudget(prefs);
    expect(await readMonthlyBudget(prefs), isNull);
  });

  test('月中：剩余天数含今天', () {
    final insight = budgetInsight(
      budgetCents: 300000,
      spentCents: 125500,
      today: DateTime(2026, 11, 12),
    );
    expect(insight.daysLeft, 19); // 30 - 12 + 1
    expect(insight.remainingCents, 174500);
    expect(insight.dailyAllowanceCents, 9184); // 174500 / 19 = 9184.2 → 9184
  });

  test('月末当天与大小月', () {
    expect(
      budgetInsight(
        budgetCents: 100000,
        spentCents: 0,
        today: DateTime(2026, 11, 30),
      ).daysLeft,
      1,
    );
    expect(
      budgetInsight(
        budgetCents: 100000,
        spentCents: 0,
        today: DateTime(2026, 2, 28),
      ).daysLeft, // 2026 非闰年，28 天
      1,
    );
    expect(
      budgetInsight(
        budgetCents: 100000,
        spentCents: 0,
        today: DateTime(2024, 2, 21),
      ).daysLeft, // 2024 闰年，29 天
      9,
    );
  });

  test('超支为负照算', () {
    final insight = budgetInsight(
      budgetCents: 50000,
      spentCents: 125500,
      today: DateTime(2026, 11, 12),
    );
    expect(insight.remainingCents, -75500);
    expect(insight.dailyAllowanceCents, -3974); // -75500 / 19 = -3973.7 → -3974
  });

  testWidgets('月预算对话框：预填、校验、返回值', (tester) async {
    int? result = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                result = await showMonthlyBudgetDialog(
                  context,
                  currentCents: 300000,
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('月预算'), findsOneWidget);
    // 预填：去 ¥ 前缀的当前值（TextField 的值在 controller，不在 Text widget）
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .controller!
          .text,
      '3000.00',
    );

    // 非法输入：错误文案、对话框不关
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('请输入大于 0、最多两位小数的金额'), findsOneWidget);
    expect(find.text('月预算'), findsOneWidget);

    // 合法输入：返回新值（分）
    await tester.enterText(find.byType(TextField), '2500.5');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(result, 250050);
  });

  testWidgets('月预算对话框：清除仅已设置时出现，取消返回 null', (tester) async {
    // 未设置：无清除按钮；取消返回 null（与清除返回 0 严格区分，
    // Task 3/4 依赖该区分决定「不动存储」还是「删键」）
    int? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                result = await showMonthlyBudgetDialog(
                  context,
                  currentCents: null,
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('清除'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(result, isNull);

    // 已设置：清除返回 0
    int? cleared;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                cleared = await showMonthlyBudgetDialog(
                  context,
                  currentCents: 300000,
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    expect(cleared, 0);
  });
}
