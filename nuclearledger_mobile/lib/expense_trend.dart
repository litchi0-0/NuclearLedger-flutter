import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ledger.dart';
import 'ledger_theme.dart';
import 'monthly_budget.dart';

List<int> expenseTrend(
  Iterable<Entry> rows,
  DateTime month, {
  required bool annual,
  required DateTime today,
}) {
  final comparison = annual
      ? month.year.compareTo(today.year)
      : (month.year * 12 + month.month).compareTo(
          today.year * 12 + today.month,
        );
  if (comparison > 0) return [];
  final length = comparison == 0
      ? (annual ? today.month : today.day)
      : (annual ? 12 : DateUtils.getDaysInMonth(month.year, month.month));
  final bins = List<int>.filled(length, 0);
  for (final row in rows) {
    final date = row.date;
    if (row.income ||
        date.year != month.year ||
        (!annual && date.month != month.month) ||
        DateUtils.dateOnly(date).isAfter(DateUtils.dateOnly(today))) {
      continue;
    }
    final index = (annual ? date.month : date.day) - 1;
    if (index < length) bins[index] += row.cents;
  }
  return bins;
}

/// 每日序列的累计前缀和（累计支出曲线数据）。
List<int> cumulativeTotals(List<int> daily) {
  var run = 0;
  return [for (final value in daily) run += value];
}

/// 月预算参考线（蜂蜜金）：当月实线、当年虚线。
const budgetLineColor = Color(0xffb78c22);

class ExpenseTrend extends StatefulWidget {
  const ExpenseTrend({
    super.key,
    required this.rows,
    required this.month,
    required this.annual,
    required this.onPeriodChanged,
    this.budgetCents,
    this.onEditBudget,
  });

  final List<Entry> rows;
  final DateTime month;
  final bool annual;
  final ValueChanged<bool> onPeriodChanged;
  final int? budgetCents; // null = 未设置
  final VoidCallback? onEditBudget;

  @override
  State<ExpenseTrend> createState() => _ExpenseTrendState();
}

class _ExpenseTrendState extends State<ExpenseTrend> {
  int? selected;

  @override
  void didUpdateWidget(ExpenseTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month || oldWidget.annual != widget.annual) {
      selected = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final annual = widget.annual;
    final budget = widget.budgetCents;
    final daily = expenseTrend(
      widget.rows,
      widget.month,
      annual: annual,
      today: DateTime.now(),
    );
    final cumulative = cumulativeTotals(daily);
    final now = DateTime.now();
    final isCurrentMonth =
        !annual &&
        widget.month.year == now.year &&
        widget.month.month == now.month;
    // 当月 + 已设置 → 累计曲线模式
    final cumulativeMode = !annual && budget != null;
    final values = cumulativeMode ? cumulative : daily;
    final count = values.length;
    final spent = daily.fold(0, (sum, cents) => sum + cents);
    final insight = budget == null || !isCurrentMonth
        ? null
        : budgetInsight(
            budgetCents: budget,
            spentCents: spent,
            today: now,
          );
    final average = count == 0 ? 0 : (spent / count).round();
    final dataPeak = values.fold(1, math.max);
    final peak = budget == null ? dataPeak : math.max(dataPeak, budget);
    final unit = annual ? '月' : '日';
    final active = selected;
    final label = annual
        ? '${widget.month.year}年'
        : '${widget.month.year}年${widget.month.month}月';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ledgerSheet,
        border: Border.all(color: ledgerRule),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '支出趋势',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('当月')),
              ButtonSegment(value: true, label: Text('当年')),
            ],
            selected: {annual},
            onSelectionChanged: (value) => widget.onPeriodChanged(value.first),
          ),
          const SizedBox(height: 10),
          // 当年模式不展示月预算汇总行（已花为全年口径，对月预算无意义），
          // 维持「X均花费」副标题；预算线仍以虚线呈现在图中。
          if (budget == null || annual)
            Row(
              children: [
                Expanded(
                  child: Text(
                    count == 0
                        ? '$label · 尚未开始'
                        : '$label · $unit均花费 ${money(average)}',
                    style: const TextStyle(
                      color: ledgerGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (budget == null && widget.onEditBudget != null)
                  TextButton(
                    onPressed: widget.onEditBudget,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('设置月预算'),
                  ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$label · 预算 ${money(budget)} · 已花 ${money(spent)}',
                        style: const TextStyle(
                          color: ledgerInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (insight case final view?)
                        Text(
                          view.remainingCents < 0
                              ? '已超支 ${money(-view.remainingCents)} · '
                                    '日均可花 ${money(view.dailyAllowanceCents)}'
                              : '剩 ${money(view.remainingCents)} · '
                                    '日均可花 ${money(view.dailyAllowanceCents)}'
                                    '（剩 ${view.daysLeft} 天）',
                          style: TextStyle(
                            color: view.remainingCents < 0
                                ? ledgerRust
                                : ledgerGreen,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '编辑月预算',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onEditBudget,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
              ],
            ),
          if (spent == 0 && !cumulativeMode)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(count == 0 ? '暂无可统计的花费' : '这段时间还没有支出'),
            )
          else ...[
            const SizedBox(height: 6),
            Text(
              active != null && active < count
                  ? (cumulativeMode
                        ? '${active + 1}$unit支出 ${money(daily[active])} · '
                              '累计 ${money(cumulative[active])}'
                        : '${active + 1}$unit支出 ${money(values[active])}')
                  : cumulativeMode
                  ? '赭橙线：累计支出 · 金线：月预算'
                  : annual && budget != null
                  ? '赭橙线：月支出 · 金色虚线：月预算'
                  : '赭橙线：支出 · 绿色虚线：平均',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: ledgerMuted),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, bounds) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (event) {
                  // 未来月 + 已设置预算时 count == 0，clamp(0, -1) 会抛
                  // ArgumentError，直接忽略点选。
                  if (count == 0) return;
                  final width = math.max(
                    1.0,
                    bounds.maxWidth - _TrendPainter.left - _TrendPainter.right,
                  );
                  final fraction =
                      (event.localPosition.dx - _TrendPainter.left) / width;
                  setState(
                    () => selected = (fraction * (count - 1)).round().clamp(
                      0,
                      count - 1,
                    ),
                  );
                },
                child: SizedBox(
                  width: double.infinity,
                  height: 138,
                  child: Tooltip(
                    message: cumulativeMode && active != null && active < count
                        ? '${active + 1}$unit支出 ${money(daily[active])} · '
                              '累计 ${money(cumulative[active])}'
                        : '${widget.month.year}年${widget.month.month}月\n'
                              '$unit均花费 ${money(average)}',
                    child: Semantics(
                      image: true,
                      label: cumulativeMode
                          ? '$label累计支出折线，预算${money(budget)}'
                          : '$label支出折线，$unit均花费${money(average)}',
                      child: CustomPaint(
                        painter: _TrendPainter(
                          values,
                          cumulativeMode ? 0 : average,
                          peak,
                          selected,
                          budgetCents: budget,
                          dashBudget: annual,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (count > 0)
              Row(
                children: [
                  Text('1$unit'),
                  if (count > 2) ...[
                    const Spacer(),
                    Text('${(count + 1) ~/ 2}$unit'),
                  ],
                  if (count > 1) ...[const Spacer(), Text('$count$unit')],
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(
    this.values,
    this.average,
    this.peak,
    this.selected, {
    this.budgetCents,
    this.dashBudget = false,
  });
  final List<int> values;
  final int average, peak;
  final int? selected;
  final int? budgetCents;
  final bool dashBudget;
  static const left = 5.0, right = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 7.0;
    final width = math.max(1.0, size.width - left - right);
    final bottom = size.height - 6;
    final height = bottom - top;
    double y(int cents) => bottom - height * cents / peak;
    final guide = Paint()..color = ledgerRule;
    for (var i = 0; i <= 2; i++) {
      final lineY = top + height * i / 2;
      canvas.drawLine(Offset(left, lineY), Offset(left + width, lineY), guide);
    }
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          left + (values.length == 1 ? 0 : width * i / (values.length - 1)),
          y(values[i]),
        ),
    ];
    final stroke = Paint()
      ..color = ledgerRust
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..addPolygon(points, false);
    canvas.drawPath(path, stroke);
    final avgPaint = Paint()
      ..color = ledgerGreen
      ..strokeWidth = 1.4;
    if (average > 0) {
      for (var x = left; x < left + width; x += 8) {
        canvas.drawLine(
          Offset(x, y(average)),
          Offset(math.min(x + 4, left + width), y(average)),
          avgPaint,
        );
      }
    }
    if (budgetCents case final budget?) {
      final budgetPaint = Paint()
        ..color = budgetLineColor
        ..strokeWidth = 1.6;
      final budgetY = y(budget);
      if (dashBudget) {
        for (var x = left; x < left + width; x += 8) {
          canvas.drawLine(
            Offset(x, budgetY),
            Offset(math.min(x + 4, left + width), budgetY),
            budgetPaint,
          );
        }
      } else {
        canvas.drawLine(
          Offset(left, budgetY),
          Offset(left + width, budgetY),
          budgetPaint,
        );
      }
    }
    if (points.length == 1) {
      canvas.drawCircle(points.first, 3, Paint()..color = ledgerRust);
    }
    if (selected case final index? when index < points.length) {
      final point = points[index];
      canvas.drawLine(Offset(point.dx, top), Offset(point.dx, bottom), guide);
      canvas.drawCircle(point, 4, Paint()..color = ledgerRust);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.selected != selected ||
      oldDelegate.budgetCents != budgetCents ||
      oldDelegate.dashBudget != dashBudget;
}
