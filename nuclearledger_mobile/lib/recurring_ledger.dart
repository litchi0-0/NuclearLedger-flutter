import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ledger.dart';

typedef RecurringRule = ({
  String id,
  String category,
  bool income,
  int cents,
  int day,
  DateTime nextMonth,
});

typedef LedgerSnapshot = ({List<Entry> entries, List<RecurringRule> rules});

DateTime recurringDue(DateTime month, int day) => DateTime(
  month.year,
  month.month,
  math.min(day, DateUtils.getDaysInMonth(month.year, month.month)),
);

DateTime _monthAfter(DateTime month) => DateTime(month.year, month.month + 1);

class LocalLedger {
  LocalLedger(this.prefs);

  static const key = 'ledger.entries.v1';
  final SharedPreferencesAsync prefs;
  Future<void> _tail = Future.value();

  Future<T> _mutate<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<LedgerSnapshot> read() async {
    await _tail;
    return _read();
  }

  Future<LedgerSnapshot> _read() async {
    final raw = await prefs.getString(key);
    if (raw == null) return (entries: <Entry>[], rules: <RecurringRule>[]);
    final json = jsonDecode(raw);
    final rows = json is List
        ? json
        : (json as Map<String, dynamic>)['entries'] as List;
    final rules = json is List ? const [] : json['rules'] as List;
    return (
      entries: [for (final row in rows) Entry.fromJson(row as List)],
      rules: [
        for (final rule in rules)
          (
            id: rule['id'] as String,
            category: rule['category'] as String,
            income: rule['income'] as bool,
            cents: rule['cents'] as int,
            day: rule['day'] as int,
            nextMonth: DateTime.parse(rule['nextMonth'] as String),
          ),
      ],
    );
  }

  Future<void> _write(LedgerSnapshot snapshot) => prefs.setString(
    key,
    jsonEncode(
      snapshot.rules.isEmpty
          ? [for (final entry in snapshot.entries) entry.toJson()]
          : {
              'entries': [for (final entry in snapshot.entries) entry.toJson()],
              'rules': [
                for (final rule in snapshot.rules)
                  {
                    'id': rule.id,
                    'category': rule.category,
                    'income': rule.income,
                    'cents': rule.cents,
                    'day': rule.day,
                    'nextMonth': rule.nextMonth.toIso8601String(),
                  },
              ],
            },
    ),
  );

  Future<void> writeEntries(List<Entry> entries) => _mutate(() async {
    final snapshot = await _read();
    await _write((entries: entries, rules: snapshot.rules));
  });

  Future<({List<Entry> entries, int added})> mergeEntries(
    List<Entry> incoming,
  ) => _mutate(() async {
    final snapshot = await _read();
    final added = mergeImport(snapshot.entries, incoming);
    final entries = [...snapshot.entries, ...added];
    if (added.isNotEmpty) {
      await _write((entries: entries, rules: snapshot.rules));
    }
    return (entries: entries, added: added.length);
  });

  Future<void> saveRule({
    required String? id,
    required String category,
    required bool income,
    required int cents,
    required int day,
    required DateTime today,
  }) => _mutate(() async {
    if (category.trim().isEmpty || cents <= 0 || day < 1 || day > 31) {
      throw ArgumentError('无效的周期账单规则');
    }
    final current = _withDue(await _read(), today);
    final date = DateUtils.dateOnly(today);
    var next = DateTime(date.year, date.month);
    if (recurringDue(next, day).isBefore(date)) next = _monthAfter(next);
    final oldIndex = current.rules.indexWhere((rule) => rule.id == id);
    if (id != null && oldIndex < 0) return;
    final rules = [...current.rules];
    if (oldIndex >= 0 && rules[oldIndex].nextMonth.isAfter(next)) {
      next = rules[oldIndex].nextMonth;
    }
    final rule = (
      id: id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      category: category.trim(),
      income: income,
      cents: cents,
      day: day,
      nextMonth: next,
    );
    if (oldIndex < 0) {
      rules.add(rule);
    } else {
      rules[oldIndex] = rule;
    }
    await _write(_withDue((entries: current.entries, rules: rules), today));
  });

  Future<void> deleteRule(String id) => _mutate(() async {
    final current = await _read();
    await _write((
      entries: current.entries,
      rules: current.rules.where((rule) => rule.id != id).toList(),
    ));
  });

  Future<LedgerSnapshot> applyDue(DateTime today) => _mutate(() async {
    final snapshot = await _read();
    final updated = _withDue(snapshot, today);
    if (updated.entries.length != snapshot.entries.length) {
      await _write(updated);
    }
    return updated;
  });

  LedgerSnapshot _withDue(LedgerSnapshot snapshot, DateTime today) {
    final entries = [...snapshot.entries];
    final rules = <RecurringRule>[];
    for (final rule in snapshot.rules) {
      var month = rule.nextMonth;
      var due = recurringDue(month, rule.day);
      while (!due.isAfter(today)) {
        entries.add(Entry(due, rule.income, rule.category, rule.cents, '周期账单'));
        month = _monthAfter(month);
        due = recurringDue(month, rule.day);
      }
      rules.add((
        id: rule.id,
        category: rule.category,
        income: rule.income,
        cents: rule.cents,
        day: rule.day,
        nextMonth: month,
      ));
    }
    return (entries: entries, rules: rules);
  }
}
