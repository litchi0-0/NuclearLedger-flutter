import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';

void main() {
  final path = Platform.environment['SHARK_LEDGER_FILE'];
  final expected = Platform.environment['SHARK_LEDGER_TOTALS'];
  test('核对原始鲨鱼账单的笔数和收支', () async {
    final entries = parseLedger(await File(path!).readAsBytes());
    final actual = [
      entries.length,
      total(entries, true),
      total(entries, false),
    ];
    expect(actual.join(','), expected);
    expect(mergeImport(entries, entries), isEmpty);
  }, skip: path == null || expected == null ? '设置附件路径和对账基准后运行' : false);
}
