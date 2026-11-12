import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'expense_trend.dart';
import 'ledger.dart';
import 'ledger_theme.dart';

const incomeColor = ledgerGreen;
const expenseColor = ledgerRust;
const _ink = ledgerInk;
/// 当月/当年占比图分类色板（果茶）。顺序是 dataviz 验证器枚举出的
/// 最优环序（环形图首尾相接，验证含首尾对）：色盲 ΔE 13.1、常人
/// ΔE 15.6，明度带/彩度全过；杏橙、蜂蜜金对纸面对比度 2.87/2.98，
/// 由图例墨色金额文字兜底。改动须重跑验证器，见
/// docs/superpowers/specs/2026-11-12-统计占比果茶色板-design.md。
const statsCategoryPalette = [
  Color(0xff3e966a), // 豆绿
  Color(0xff8d6bb8), // 莓紫
  Color(0xffd97f35), // 杏橙
  Color(0xffb95577), // 干玫
  Color(0xffb78c22), // 蜂蜜金
  Color(0xff3b7fb8), // 湖蓝
];

String monthLabel(DateTime date) => '${date.year}年${date.month}月';

List<Entry> statisticsPeriodRows(
  List<Entry> rows,
  DateTime month, {
  required bool annual,
}) {
  final today = DateUtils.dateOnly(DateTime.now());
  return rows
      .where(
        (entry) =>
            entry.date.year == month.year &&
            (annual || entry.date.month == month.month) &&
            !DateUtils.dateOnly(entry.date).isAfter(today),
      )
      .toList();
}

class PeriodSummary extends StatelessWidget {
  const PeriodSummary({super.key, required this.rows, required this.label});
  final List<Entry> rows;
  final String label;

  @override
  Widget build(BuildContext context) {
    final income = total(rows, true), expense = total(rows, false);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ledgerGreen,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xff204237)),
        boxShadow: const [
          BoxShadow(color: Color(0x1a39281f), offset: Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$label · ${rows.length} 笔',
                  style: const TextStyle(color: Color(0xffdee9d8)),
                ),
              ),
              const ExcludeSemantics(
                child: Icon(
                  Icons.auto_stories_outlined,
                  size: 22,
                  color: ledgerHoney,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            money(income - expense),
            style: const TextStyle(
              color: ledgerSheet,
              fontSize: 34,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const Divider(height: 26, color: Color(0xff779086)),
          Row(
            children: [
              Expanded(child: _metric('收入', income, const Color(0xffdceccf))),
              Expanded(child: _metric('支出', expense, const Color(0xffffd0a1))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, int cents, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: color)),
      Text(
        money(cents),
        style: const TextStyle(
          color: ledgerSheet,
          fontWeight: FontWeight.w700,
          fontSize: 17,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

class StatsContent extends StatelessWidget {
  const StatsContent({
    super.key,
    required this.all,
    required this.month,
    required this.income,
    required this.onIncome,
    required this.annual,
    required this.onPeriodChanged,
    this.budgetCents,
    this.onEditBudget,
  });

  final List<Entry> all;
  final DateTime month;
  final bool income, annual;
  final ValueChanged<bool> onIncome, onPeriodChanged;
  final int? budgetCents;
  final VoidCallback? onEditBudget;

  @override
  Widget build(BuildContext context) {
    final categoryRows = statisticsPeriodRows(all, month, annual: annual);
    final ranked = categories(categoryRows, income).entries.toList();
    final sum = total(categoryRows, income);
    final period = annual ? '当年' : '当月';
    final type = income ? '收入' : '支出';
    final end = month.year == 1 && month.month < 6 ? month.month - 1 : 5;
    final months = [
      for (var i = end; i >= 0; i--) DateTime(month.year, month.month - i),
    ];
    final trend = [
      for (final date in months) (date: date, rows: inMonth(all, date)),
    ];
    final values = [
      for (final point in trend)
        (
          date: point.date,
          income: total(point.rows, true),
          expense: total(point.rows, false),
        ),
    ];
    final peak = values.fold(
      1,
      (n, point) => math.max(n, math.max(point.income, point.expense)),
    );
    return Column(
      children: [
        ExpenseTrend(
          rows: all,
          month: month,
          annual: annual,
          onPeriodChanged: onPeriodChanged,
          budgetCents: budgetCents,
          onEditBudget: onEditBudget,
        ),
        const SizedBox(height: 12),
        _panel([
          _heading('$period$type占比'),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('支出')),
              ButtonSegment(value: true, label: Text('收入')),
            ],
            selected: {income},
            onSelectionChanged: (s) => onIncome(s.first),
          ),
          const SizedBox(height: 16),
          if (ranked.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text('$period没有$type记录'),
            )
          else ...[
            Center(
              child: SizedBox.square(
                dimension: 150,
                child: CustomPaint(
                  painter: _Donut(ranked.map((e) => e.value / sum).toList()),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          money(sum),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final (index, item) in ranked.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      child: _Legend(
                        item.key,
                        statsCategoryPalette[index % statsCategoryPalette.length],
                      ),
                    ),
                    Text(
                      money(item.value),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    SizedBox(
                      width: 60,
                      child: Text(
                        '${(item.value * 100 / sum).toStringAsFixed(1)}%',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ]),
        const SizedBox(height: 12),
        _panel([
          _heading('近六个月收支'),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 16,
            children: [_Legend('收入', incomeColor), _Legend('支出', expenseColor)],
          ),
          const SizedBox(height: 12),
          if (values.every((p) => p.income == 0 && p.expense == 0))
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Text('这段时间还没有收支记录'),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final point in values)
                  Expanded(
                    child: Tooltip(
                      triggerMode: TooltipTriggerMode.tap,
                      message:
                          '${monthLabel(point.date)}\n收入 ${money(point.income)}\n支出 ${money(point.expense)}',
                      child: Column(
                        children: [
                          SizedBox(
                            height: 110,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _bar(point.income / peak, incomeColor),
                                const SizedBox(width: 4),
                                _bar(point.expense / peak, expenseColor),
                              ],
                            ),
                          ),
                          const Divider(height: 8),
                          Text(
                            '${point.date.month}月',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ]),
      ],
    );
  }

  Widget _heading(String title) => Text(
    title,
    style: const TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w800,
      color: _ink,
    ),
  );

  Widget _panel(List<Widget> children) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ledgerSheet,
      border: Border.all(color: ledgerRule),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  Widget _bar(double fraction, Color color) => Container(
    width: 10,
    height: fraction == 0 ? 0 : math.max(2, fraction * 110),
    decoration: BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: const SizedBox.square(dimension: 9),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}

class _Donut extends CustomPainter {
  const _Donut(this.fractions);
  final List<double> fractions;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(11);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22;
    var start = -math.pi / 2;
    for (final (index, fraction) in fractions.indexed) {
      final sweep = fraction * math.pi * 2;
      // 段间奶白细缝 ≈2px（r≈64 → 0.031rad），按段长比例钳制，
      // 极小段不被缝吞掉；缝隙露出纸面底色，不另画色。
      final gap = math.min(0.031, sweep * 0.4);
      paint.color = statsCategoryPalette[index % statsCategoryPalette.length];
      canvas.drawArc(rect, start, math.max(sweep - gap, 0), false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut oldDelegate) => oldDelegate.fractions != fractions;
}
