import 'dart:convert';

class Entry {
  const Entry(
    this.date,
    this.income,
    this.category,
    this.cents,
    this.note, {
    this.id,
    this.accountId,
    this.accountName,
    this.serverTime,
  });

  final int? id, accountId;
  final String? accountName, serverTime;

  final DateTime date;
  final bool income;
  final String category;
  final int cents;
  final String note;

  List<Object> toJson() => [dayLabel(date), income, category, cents, note];
  factory Entry.fromJson(List<dynamic> row) => Entry(
    DateTime.parse((row[0] as String).padLeft(10, '0')),
    row[1] as bool,
    row[2] as String,
    row[3] as int,
    row[4] as String,
  );

  String get fingerprint => jsonEncode(toJson());
}

String dayLabel(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String money(int cents) =>
    '${cents < 0 ? '-' : ''}¥${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';

int? parseCents(String input) {
  final m = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$').firstMatch(input.trim());
  if (m == null) return null;
  final cents =
      int.parse(m[1]!) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
  return cents > 0 ? cents : null;
}

List<Entry> inMonth(Iterable<Entry> entries, DateTime month) => entries
    .where((e) => e.date.year == month.year && e.date.month == month.month)
    .toList();

int total(Iterable<Entry> entries, bool income) =>
    entries.fold(0, (sum, e) => sum + (e.income == income ? e.cents : 0));

Map<String, int> categories(Iterable<Entry> entries, bool income) {
  final sums = <String, int>{};
  for (final e in entries.where((e) => e.income == income)) {
    sums.update(
      e.category,
      (value) => value + e.cents,
      ifAbsent: () => e.cents,
    );
  }
  return Map.fromEntries(
    sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
  );
}

List<Entry> mergeImport(Iterable<Entry> existing, Iterable<Entry> incoming) {
  final counts = <String, int>{};
  for (final entry in existing) {
    counts.update(entry.fingerprint, (n) => n + 1, ifAbsent: () => 1);
  }
  return [
    for (final entry in incoming)
      if (counts.update(entry.fingerprint, (n) => n - 1, ifAbsent: () => -1) <
          0)
        entry,
  ];
}

List<Entry> parseLedger(List<int> bytes) {
  var source = _decode(bytes);
  if (source.startsWith('\uFEFF')) source = source.substring(1);
  final firstLine = source.split(RegExp(r'[\r\n]')).first;
  final rows = _rows(source, firstLine.contains('\t') ? '\t' : ',').iterator;
  const required = ['日期', '收支类型', '类别', '金额'];
  if (!rows.moveNext()) throw const FormatException('文件没有表头');
  final headers = rows.current.map((s) => s.trim()).toList();
  if (required.any((name) => !headers.contains(name))) {
    throw const FormatException('表头需要包含日期、收支类型、类别和金额');
  }
  final records = <Entry>[];
  var rowNumber = 1;
  while (rows.moveNext()) {
    rowNumber++;
    final row = rows.current;
    if (row.every((s) => s.trim().isEmpty)) continue;
    if (row.length != headers.length) {
      throw FormatException('第 $rowNumber 条记录的列数不正确');
    }
    String get(String key) => row[headers.indexOf(key)].trim();
    final d = RegExp(r'^(\d{4})(?:年|[-/])(\d{1,2})(?:月|[-/])(\d{1,2})日?$')
        .firstMatch(get('日期'));
    DateTime? date;
    if (d != null) {
      final y = int.parse(d[1]!);
      final m = int.parse(d[2]!);
      final day = int.parse(d[3]!);
      final candidate = DateTime(y, m, day);
      if (y >= 1 &&
          candidate.year == y &&
          candidate.month == m &&
          candidate.day == day) {
        date = candidate;
      }
    }
    final kind = get('收支类型');
    final category = get('类别');
    final cents = parseCents(get('金额'));
    if (date == null ||
        (kind != '收入' && kind != '支出') ||
        category.isEmpty ||
        cents == null) {
      throw FormatException('第 $rowNumber 条记录的日期、收支类型、类别或金额无效');
    }
    records.add(
      Entry(
        date,
        kind == '收入',
        category,
        cents,
        headers.contains('备注') ? get('备注') : '',
      ),
    );
  }
  if (records.isEmpty) throw const FormatException('文件里没有账单');
  return records;
}

String _decode(List<int> bytes) {
  if (bytes.length >= 2) {
    final little = bytes[0] == 255 && bytes[1] == 254;
    final big = bytes[0] == 254 && bytes[1] == 255;
    if (little || big) {
      if (bytes.length.isOdd) throw const FormatException('UTF-16 文件不完整');
      return String.fromCharCodes([
        for (var i = 2; i < bytes.length; i += 2)
          little
              ? bytes[i] | (bytes[i + 1] << 8)
              : (bytes[i] << 8) | bytes[i + 1],
      ]);
    }
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('文件需要使用 UTF-8 或带 BOM 的 UTF-16 编码');
  }
}

Iterable<List<String>> _rows(String source, String delimiter) sync* {
  var row = <String>[];
  var field = StringBuffer();
  var quoted = false;
  var closed = false;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < source.length && source[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      } else {
        field.write(c);
      }
    } else if (c == delimiter || c == '\r' || c == '\n') {
      row.add(field.toString());
      field = StringBuffer();
      closed = false;
      if (c != delimiter) {
        if (c == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
        yield row;
        row = [];
      }
    } else if (c == '"' && field.isEmpty && !closed) {
      quoted = true;
    } else if (closed) {
      throw const FormatException('引号结束后需要分隔符或换行');
    } else {
      field.write(c);
    }
  }
  if (quoted) throw const FormatException('文件含有未闭合的引号');
  if (row.isNotEmpty || field.isNotEmpty || closed) {
    yield [...row, field.toString()];
  }
}
