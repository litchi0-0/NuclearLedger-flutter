import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/walnut_chat.dart';

void main() {
  test('聊天回复可不带草稿，记账草稿保留精确金额和日期', () {
    expect(decodeWalnutDraft(null), isNull);
    final draft = decodeWalnutDraft({
      'type': 'expense',
      'cents': 1800,
      'category': '餐饮',
      'date': '2026-11-09',
      'note': '午饭',
    })!;
    expect(draft.cents, 1800);
    expect(draft.date, DateTime(2026, 11, 9));
    expect(draft.note, '午饭');
  });

  test('拒绝模型生成的无效日期或负数金额', () {
    final invalid = {
      'type': 'expense',
      'cents': 1800,
      'category': '餐饮',
      'date': '2026-02-30',
    };
    expect(() => decodeWalnutDraft(invalid), throwsFormatException);
    expect(
      () => decodeWalnutDraft({...invalid, 'date': '2026-02-28', 'cents': -1}),
      throwsFormatException,
    );
  });
}
