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
}
