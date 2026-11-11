import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/spending_analysis.dart';

void main() {
  final now = DateTime(2026, 1, 9);
  test('日常花费问法触发查询并精确限定今天和昨天', () {
    for (final question in [
      '今天花费多少',
      '今天花了多少钱',
      '今日支出多少',
      '今天消费多少',
      '我今天花多少',
    ]) {
      expect(wantsSpendingAnalysis(question), isTrue, reason: question);
    }
    expect(wantsSpendingAnalysis('今天午饭花了18元'), isFalse);
    final period = spendingPeriod('今天花费多少', now)!;
    expect(period.start, DateTime(2026, 1, 9));
    expect(period.end, DateTime(2026, 1, 10));
    final report = SpendingAnalysis(period, [
      Entry(DateTime(2026, 1, 8), false, '餐饮', 9000, ''),
      Entry(DateTime(2026, 1, 9, 12), false, '餐饮', 1800, ''),
      Entry(DateTime(2026, 1, 9), true, '工资', 100000, ''),
      Entry(DateTime(2026, 1, 10), false, '交通', 3000, ''),
    ]);
    expect(report.totalCents, 1800);
    final yesterday = spendingPeriod('昨天花费多少', DateTime(2026, 1, 1))!;
    expect(yesterday.start, DateTime(2025, 12, 31));
    expect(yesterday.end, DateTime(2026, 1, 1));
  });

  test('上下文保留完整汇总并标记200笔明细上限', () {
    final context = ledgerChatContext([
      for (var i = 0; i < 201; i++)
        Entry(now.subtract(Duration(days: i)), false, '餐饮', 100, ''),
    ], now);
    expect(context['expense_cents'], 20100);
    expect(context['details_complete'], isFalse);
    expect((context['details'] as List).length, 200);
    expect((context['today'] as Map)['expense_cents'], 100);
  });

  test('剩余每日预算使用实际支出，只接受明确预算', () {
    final date = DateTime(2026, 11, 9);
    expect(wantsRemainingDailyBudget('我剩下日子平均多少钱'), isTrue);
    expect(
      remainingDailyBudgetReply(date, 180000, null),
      contains('需要你的本月总预算'),
    );
    final budget = explicitMonthlyBudget('本月预算 6000 元');
    expect(budget, 600000);
    expect(
      remainingDailyBudgetReply(date, 180000, budget),
      contains('平均每天可花 ¥200.00'),
    );
    expect(explicitMonthlyBudget('我有一笔收入 6000 元'), isNull);
  });
  test('默认本月，识别指定年月，不替换不支持的时间范围', () {
    expect(wantsSpendingAnalysis('帮我分析下我这一年的消费'), isTrue);
    expect(wantsSpendingAnalysis('午饭花了18元'), isFalse);
    expect(spendingPeriod('分析今年的消费', now)!.start, DateTime(2026));
    expect(spendingPeriod('分析今年的消费', now)!.end, DateTime(2026, 1, 10));
    expect(spendingPeriod('分析上个月的消费', now)!.start, DateTime(2025, 12));
    expect(spendingPeriod('分析2025年10月的消费', now)!.label, '2025年10月');
    expect(spendingPeriod('分析2025年13月的消费', now), isNull);
    expect(spendingPeriod('分析支出', now)!.start, DateTime(2026, 1));
    expect(spendingPeriod('分析上周支出', now), isNull);
  });

  test('只汇总选中日期内的支出，金额与比例可核对且不发送备注', () {
    final report = SpendingAnalysis(spendingPeriod('分析本月支出', now)!, [
      Entry(DateTime(2026, 1, 2), false, '餐饮', 3000, '个人备注'),
      Entry(DateTime(2026, 1, 9), false, '交通', 1000, ''),
      Entry(DateTime(2026, 1, 10), false, '未来', 3000, ''),
      Entry(DateTime(2026, 1, 4), true, '工资', 900000, ''),
      Entry(DateTime(2025, 12, 31), false, '上月', 10000, ''),
    ]);
    expect(report.display, contains('餐饮  ¥30.00（75.0%）'));
    expect(report.toJson(), {
      'period': '2026年1月',
      'total_cents': 4000,
      'categories': [
        {'name': '餐饮', 'cents': 3000},
        {'name': '交通', 'cents': 1000},
      ],
    });
  });
}
