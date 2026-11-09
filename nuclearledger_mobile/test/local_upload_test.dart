import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:nuclearledger_mobile/backend.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('登录后可跳过或选择目标账户上传本地账单', (tester) async {
    final local = jsonEncode([
      ['2026-10-12', false, '餐饮', 1234, '午饭'],
    ]);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'ledger.entries.v1': local});
    final api = _UploadBackend();

    Future<void> open() async {
      await tester.pumpWidget(
        MaterialApp(home: LedgerHome(backend: api, offerLocalUpload: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('上传本地账单？'), findsOneWidget);
      expect(api.uploads, isEmpty);
    }

    await open();
    await tester.tap(find.text('暂不上传'));
    await tester.pumpAndSettle();
    expect(api.uploads, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await open();
    await tester.tap(find.text('选择账户'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.uploads, isEmpty);
    await tester.tap(find.text('现金'));
    await tester.pumpAndSettle();
    expect(api.uploads.single.$1, 7);
    expect(api.uploads.single.$2.single.cents, 1234);
    expect(
      await SharedPreferencesAsync().getString('ledger.entries.v1'),
      local,
    );
  });
}

class _UploadBackend extends LedgerBackend {
  _UploadBackend()
    : super(
        Uri.parse('http://localhost'),
        'test',
        client: MockClient((_) async => throw StateError('Unexpected HTTP')),
      );
  final uploads = <(int, List<Entry>)>[];

  @override
  Future<List<Entry>> entries() async => [];

  @override
  Future<List<LedgerAccount>> accounts() async => [(id: 7, name: '现金')];

  @override
  Future<ImportResult> importEntries(
    List<Entry> incoming,
    int accountId, {
    void Function(int saved, int pending)? onProgress,
  }) async {
    uploads.add((accountId, incoming));
    return (
      saved: incoming.length,
      skipped: 0,
      entries: [...incoming],
      newest: incoming.first.date,
      error: null,
    );
  }
}
