import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/backend.dart';
import 'package:nuclearledger_mobile/ledger.dart';

void main() {
  final url = Platform.environment['LEDGER_TEST_API_URL'];
  test('在隔离后端注册、导入、修改、读回并删除账单', () async {
    final api = LedgerBackend(Uri.parse(url!), 'nl_flutter_2026');
    addTearDown(api.close);
    final username = 'qa_${DateTime.now().microsecondsSinceEpoch}';
    await api.login(username, 'test-password-123', register: true);
    final account = (await api.accounts()).single;
    expect(await api.entries(), isEmpty);
    final date = DateTime(2026, 11, 5);
    final expense = Entry(date, false, '验收支出', 1990, '中文备注');
    final income = Entry(date, true, '验收收入', 10000, '');
    final first = await api.importEntries([expense, income], account.id);
    expect(first.error, isNull);
    expect(first.saved, 2);
    final retry = await api.importEntries([expense, income], account.id);
    expect(retry.error, isNull);
    expect(retry.saved, 0);
    expect(retry.skipped, 2);
    final saved = retry.entries.singleWhere((entry) => !entry.income);
    expect(saved.note, '中文备注');
    final edited = await api.writeEntry(
      Entry(date, false, expense.category, 2500, '更新'),
      account.id,
      existing: saved,
    );
    expect(edited.id, saved.id);
    final reopened = LedgerBackend(Uri.parse(url), 'nl_flutter_2026');
    addTearDown(reopened.close);
    await reopened.login(username, 'test-password-123');
    final persisted = await reopened.entries();
    expect(total(persisted, false), 2500);
    expect(total(persisted, true), 10000);
    for (final entry in persisted) {
      await reopened.deleteEntry(entry.id!);
    }
    expect(await reopened.entries(), isEmpty);
  }, skip: url == null ? '仅对临时测试后端设置 LEDGER_TEST_API_URL' : false);
}
