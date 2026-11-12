import 'package:flutter/material.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 月预算（单一全局值，单位：分）。未设置 = 键不存在。
const monthlyBudgetKey = 'budget.monthly.cents.v1';

typedef BudgetInsight = ({
  int daysLeft,
  int remainingCents,
  int dailyAllowanceCents,
});

Future<int?> readMonthlyBudget(SharedPreferencesAsync prefs) =>
    prefs.getInt(monthlyBudgetKey);

Future<void> writeMonthlyBudget(SharedPreferencesAsync prefs, int cents) =>
    prefs.setInt(monthlyBudgetKey, cents);

Future<void> clearMonthlyBudget(SharedPreferencesAsync prefs) =>
    prefs.remove(monthlyBudgetKey);

/// 剩余天数含今天（月末当天 = 1）；超支时剩余与日均可花为负照算。
BudgetInsight budgetInsight({
  required int budgetCents,
  required int spentCents,
  required DateTime today,
}) {
  final daysLeft =
      DateUtils.getDaysInMonth(today.year, today.month) - today.day + 1;
  final remaining = budgetCents - spentCents;
  return (
    daysLeft: daysLeft,
    remainingCents: remaining,
    dailyAllowanceCents: (remaining / daysLeft).round(),
  );
}

/// 返回 null=取消；0=清除；>0=新预算（分）。持久化由调用方负责。
Future<int?> showMonthlyBudgetDialog(
  BuildContext context, {
  int? currentCents,
}) {
  final controller = TextEditingController(
    text: currentCents == null ? '' : money(currentCents).substring(1),
  );
  // error 必须声明在 StatefulBuilder 之外：builder 每次重建都会重跑，
  // 局部变量会被重置为 null，错误文案将永远无法显示。
  String? error;
  return showDialog<int>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, refresh) {
        void submit() {
          final cents = parseCents(controller.text);
          if (cents == null) {
            refresh(() => error = '请输入大于 0、最多两位小数的金额');
            return;
          }
          Navigator.pop(dialog, cents);
        }

        return AlertDialog(
          title: const Text('月预算'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '每月支出预算',
              prefixText: '¥ ',
              hintText: '0.00',
              errorText: error,
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            if (currentCents != null)
              TextButton(
                onPressed: () => Navigator.pop(dialog, 0),
                child: const Text('清除'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(onPressed: submit, child: const Text('保存')),
          ],
        );
      },
    ),
  );
}
