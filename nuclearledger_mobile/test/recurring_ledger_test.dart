import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/recurring_ledger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('兼容旧账本，短月补记并持久化进度，删除明细后不会再生成', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({
          LocalLedger.key: '[["2024-01-01",true,"工资",50000,""]]',
        });
    final store = LocalLedger(SharedPreferencesAsync());
    await store.saveRule(
      id: null,
      category: '房租',
      income: false,
      cents: 30000,
      day: 31,
      today: DateTime(2024, 1, 28),
    );
    final updated = await store.applyDue(DateTime(2024, 3, 1));
    expect(updated.entries.map((e) => e.date), [
      DateTime(2024, 1, 1),
      DateTime(2024, 1, 31),
      DateTime(2024, 2, 29),
    ]);
    final reopened = LocalLedger(SharedPreferencesAsync());
    await reopened.writeEntries(updated.entries.take(2).toList());
    expect(
      (await reopened.applyDue(DateTime(2024, 3, 1))).entries,
      hasLength(2),
    );
    expect(
      (await reopened.applyDue(DateTime(2024, 3, 31))).entries,
      hasLength(3),
    );
  });
}
