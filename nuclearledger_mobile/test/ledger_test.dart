import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger.dart';

void main() {
  test('四位以下年份的账单可以保存和读回', () {
    final entry = Entry(DateTime(999, 1, 1), false, '餐饮', 100, '');
    expect(Entry.fromJson(entry.toJson()).date, entry.date);
    expect(
      Entry.fromJson(['999-01-01', false, '餐饮', 100, '']).date,
      entry.date,
    );
  });

  test('导入 UTF-16 LE 制表符文件并保留同批相同账单', () {
    const row = '2026年01月01日\t支出\t餐饮\t19.90\t"早\t餐"\n';
    final bytes = [
      255,
      254,
      for (final c in ('日期\t收支类型\t类别\t金额\t备注\n$row$row').codeUnits) ...[
        c & 255,
        c >> 8,
      ],
    ];
    final parsed = parseLedger(bytes);
    expect(parsed.length, 2);
    expect(parsed.first.cents, 1990);
    expect(parsed.first.note, '早\t餐');
    expect(mergeImport([], parsed).length, 2);
    expect(mergeImport(parsed, parsed), isEmpty);
  });

  test('识别逗号文件的多行备注，拒绝无效日期', () {
    const header = '日期,收支类型,类别,金额,备注\r\n';
    final records = parseLedger(
      utf8.encode('${header}2026-02-28,收入,工资,1200,"备注,含\n换行"'),
    );
    expect(records.single.note, '备注,含\n换行');
    expect(
      () => parseLedger(utf8.encode('${header}2026-02-30,支出,餐饮,12,')),
      throwsA(isA<FormatException>()),
    );
  });

  test('月统计使用整数分，并按类型和分类累加', () {
    final records = parseLedger(
      utf8.encode(
        '日期,收支类型,类别,金额,备注\n'
        '2026-01-01,支出,餐饮,0.10,\n2026-01-02,支出,餐饮,0.20,\n'
        '2026-01-03,收入,工资,10,\n2026-02-01,支出,餐饮,200,',
      ),
    );
    final january = inMonth(records, DateTime(2026, 1));
    expect(total(january, false), 30);
    expect(total(january, true), 1000);
    expect(categories(january, false), {'餐饮': 30});
  });

  test('负数金额的负号使用 ASCII 连字符', () {
    expect(money(-80000), startsWith('-¥'));
    expect(money(-80000), '-¥800.00');
    expect(money(-80000).runes, contains(0x2D));
    expect(money(-80000).runes, isNot(contains(0x2212)));
  });
}
