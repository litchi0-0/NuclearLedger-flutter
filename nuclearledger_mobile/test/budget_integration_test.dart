import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/ledger_theme.dart';
import 'package:nuclearledger_mobile/main.dart';
import 'package:nuclearledger_mobile/monthly_budget.dart';
import 'package:nuclearledger_mobile/profile_page.dart';
import 'package:nuclearledger_mobile/recurring_ledger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('我的页月预算行：显示、弹框、回调', (tester) async {
    var applied = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfilePage(
            readLocal: () async => [],
            budgetCents: 300000,
            onBudgetChanged: (cents) => applied = cents,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('月预算'), findsOneWidget);
    expect(find.text('每月 ¥3000.00'), findsOneWidget);

    await tester.tap(find.text('月预算'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2500');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(applied, 250000);
  });

  testWidgets('从设置预算到统计页显示的完整链路', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('nuclearledger/walnut_overlay'),
      (call) async => null,
    );
    final now = DateTime.now();
    await SharedPreferencesAsync().setString(
      LocalLedger.key,
      jsonEncode([
        Entry(DateTime(now.year, now.month, 1), false, '餐饮', 125500, '')
            .toJson(),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(theme: walnutLedgerTheme(), home: const LedgerHome()),
    );
    await tester.pumpAndSettle();

    // 统计页未设置预算：显示设置入口
    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    expect(find.textContaining('设置月预算'), findsOneWidget);

    // 经我的页设置预算
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('月预算'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '3000');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    // 回统计页：汇总行出现
    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    expect(find.textContaining('预算 ¥3000.00'), findsOneWidget);
    expect(find.textContaining('日均可花'), findsOneWidget);
    expect(await readMonthlyBudget(SharedPreferencesAsync()), 300000);
  });
}
