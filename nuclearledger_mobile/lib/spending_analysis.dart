import 'ledger.dart';

typedef SpendingPeriod = ({String label, DateTime start, DateTime end});

bool wantsSpendingAnalysis(String text) =>
    RegExp(r'账单|消费|支出|花销|开销|花费|花了?多少|花钱|花的钱').hasMatch(text) &&
    RegExp(r'分析|占比|建议|多少|总结|复盘|花在哪|都花|看看|看下|看一下|查一下|查下').hasMatch(text);

bool isLedgerFollowUp(String text) =>
    RegExp(r'^(?:你|帮我)?(?:再)?(?:看下|看看|看一下|查下|查一下)[。！？?！\s]*$')
        .hasMatch(text.trim());

bool wantsRemainingDailyBudget(String text) =>
    RegExp(r'剩下|剩余|余下|还能').hasMatch(text) &&
    RegExp(r'平均|每天|一天').hasMatch(text) &&
    RegExp(r'钱|花|预算').hasMatch(text);

int? explicitMonthlyBudget(String text) {
  final match = RegExp(
    r'(?:本月|这个月)?\s*(?:总)?预算\s*(?:是|为|有|[:：=])?\s*(\d+(?:\.\d{1,2})?)(?![\d.万千])',
  ).firstMatch(text);
  return match == null ? null : parseCents(match[1]!);
}

String remainingDailyBudgetReply(DateTime now, int spent, int? budget) {
  final prefix = '本月本机账本已支出 ${money(spent)}。';
  if (budget == null) {
    return '$prefix要算剩下每天能花多少，还需要你的本月总预算。可以回复「本月预算 6000 元」。';
  }
  final remaining = budget - spent;
  final days = DateTime(now.year, now.month + 1, 0).day - now.day;
  final detail = '按本月预算 ${money(budget)}，剩余 ${money(remaining)}。';
  if (days == 0) return '$prefix$detail 今天是月末，没有剩余天数。';
  if (remaining <= 0) return '$prefix$detail 已无可用预算，剩下 $days 天建议先只安排必要支出。';
  return '$prefix$detail 从明天到月底还有 $days 天，平均每天可花 ${money(remaining ~/ days)}。';
}

SpendingPeriod? spendingPeriod(String text, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final yearMatch = RegExp(r'(\d{4})\s*年').firstMatch(text);
  final monthMatch = RegExp(r'(\d{1,2})\s*月(?!前|后)').firstMatch(text);
  var year = yearMatch == null ? now.year : int.parse(yearMatch[1]!);
  if (yearMatch == null && text.contains('去年')) year--;
  DateTime start;
  DateTime end;
  String label;
  if (RegExp(r'今天|今日|昨天|昨日|前天').hasMatch(text)) {
    final offset = text.contains('前天')
        ? 2
        : RegExp(r'昨天|昨日').hasMatch(text)
        ? 1
        : 0;
    start = DateTime(now.year, now.month, now.day - offset);
    end = DateTime(start.year, start.month, start.day + 1);
    label = '${start.year}年${start.month}月${start.day}日';
  } else if (RegExp(r'(过去|最近|近)\s*(一|1)\s*年').hasMatch(text)) {
    final lastDay = DateTime(now.year - 1, now.month + 1, 0).day;
    start = DateTime(now.year - 1, now.month, today.day.clamp(1, lastDay));
    end = tomorrow;
    label = '近一年';
  } else if (RegExp(r'(过去|最近|近)\s*(一|1)\s*个?月').hasMatch(text)) {
    final lastDay = DateTime(now.year, now.month, 0).day;
    start = DateTime(now.year, now.month - 1, today.day.clamp(1, lastDay));
    end = tomorrow;
    label = '近一个月';
  } else if (monthMatch != null ||
      RegExp(r'上个?月|本月|这个月|当月|一个月').hasMatch(text)) {
    final month = monthMatch != null
        ? int.parse(monthMatch[1]!)
        : RegExp(r'上个?月').hasMatch(text)
        ? now.month - 1
        : now.month;
    if (monthMatch != null && (month < 1 || month > 12)) return null;
    if (year < 1 || year > 9999) return null;
    start = DateTime(year, month);
    end = DateTime(start.year, start.month + 1);
    label = '${start.year}年${start.month}月';
  } else if (yearMatch != null ||
      RegExp(r'今年|去年|这一年|本年|当年|一年').hasMatch(text)) {
    if (year < 1 || year > 9999) return null;
    start = DateTime(year);
    end = DateTime(year + 1);
    label = '${start.year}年';
  } else {
    // Do not silently replace a requested but unsupported time range.
    if (RegExp(r'周|季度|半年|[前去明后下每]年|[前下每]个?月|最近|过去|\d+\s*天').hasMatch(text)) {
      return null;
    }
    start = DateTime(now.year, now.month);
    end = tomorrow;
    label = '${now.year}年${now.month}月';
  }
  return (
    label: label,
    start: start,
    end: end.isAfter(tomorrow) ? tomorrow : end,
  );
}

class SpendingAnalysis {
  SpendingAnalysis(SpendingPeriod period, Iterable<Entry> entries)
    : label = period.label,
      rows = categories(
        entries.where(
          (e) => !e.date.isBefore(period.start) && e.date.isBefore(period.end),
        ),
        false,
      );

  final String label;
  final Map<String, int> rows;
  int get totalCents => rows.values.fold(0, (sum, cents) => sum + cents);

  List<({String name, int cents})> get breakdown {
    final top = rows.entries
        .take(5)
        .map((e) => (name: e.key, cents: e.value))
        .toList();
    if (rows.length > 5) {
      top.add((
        name: '其余分类',
        cents: rows.entries.skip(5).fold(0, (sum, e) => sum + e.value),
      ));
    }
    return top;
  }

  String get display => [
    '$label · 总支出 ${money(totalCents)}',
    for (final item in breakdown)
      '${item.name}  ${money(item.cents)}（${(item.cents * 100 / totalCents).toStringAsFixed(1)}%）',
  ].join('\n');

  Map<String, Object> toJson() => {
    'period': label,
    'total_cents': totalCents,
    'categories': [
      for (final row in breakdown)
        {
          'name': String.fromCharCodes(row.name.runes.take(50)),
          'cents': row.cents,
        },
    ],
  };
}

/// Complete totals plus a bounded detail window for each fresh chat request.
Map<String, Object> ledgerChatContext(List<Entry> entries, DateTime now) {
  final ordered = [...entries]..sort((a, b) => b.date.compareTo(a.date));
  Map<String, Object> totals(Iterable<Entry> rows) {
    final list = rows.toList();
    final income = total(list, true);
    final expense = total(list, false);
    return {
      'count': list.length,
      'income_cents': income,
      'expense_cents': expense,
      'balance_cents': income - expense,
    };
  }

  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return {
    'as_of': dayLabel(now),
    ...totals(entries),
    'today': totals(
      entries.where(
        (e) => !e.date.isBefore(today) && e.date.isBefore(tomorrow),
      ),
    ),
    'month': totals(inMonth(entries, now)),
    'year': totals(entries.where((e) => e.date.year == now.year)),
    'details_complete': entries.length <= 200,
    'details': [
      for (final e in ordered.take(200))
        {
          'date': dayLabel(e.date),
          'type': e.income ? 'income' : 'expense',
          'category': String.fromCharCodes(e.category.runes.take(50)),
          'cents': e.cents,
          'note': String.fromCharCodes(e.note.runes.take(255)),
        },
    ],
  };
}
