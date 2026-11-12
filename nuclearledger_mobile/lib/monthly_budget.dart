import 'package:flutter/material.dart';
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
