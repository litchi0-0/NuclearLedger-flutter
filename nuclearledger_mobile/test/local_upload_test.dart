import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nuclearledger_mobile/account_session.dart';
import 'package:nuclearledger_mobile/backend.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/profile_page.dart';
import 'package:nuclearledger_mobile/recurring_ledger.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('账号登录可跳过上传，重开后仍登录且可手动上传', (tester) async {
    final local = jsonEncode([
      ['2026-10-12', false, '餐饮', 1234, '午饭'],
    ]);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'ledger.entries.v1': local});
    final sessions = _SessionStore();
    final uploads = <(int, List<Entry>)>[];

    Future<void> open() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProfilePage(
              sessionStore: sessions,
              createBackend: () => _UploadBackend(uploads),
              readLocal: () async => [
                for (final row in jsonDecode(
                  (await SharedPreferencesAsync().getString(
                    'ledger.entries.v1',
                  ))!,
                ) as List)
                  Entry.fromJson(row as List),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('上传本地账单'), findsNothing);
    await tester.tap(find.text('登录或注册'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.text('请输入用户名'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'demo');
    await tester.enterText(find.byType(TextFormField).last, 'password');
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(find.text('上传本地账单？'), findsOneWidget);
    await tester.tap(find.text('暂不上传'));
    await tester.pumpAndSettle();
    expect(uploads, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await open();
    expect(find.text('demo'), findsOneWidget);
    expect(find.text('上传本地账单？'), findsNothing);
    await tester.tap(find.text('上传本地账单'));
    await tester.pumpAndSettle();
    expect(uploads, isEmpty);
    await tester.tap(find.text('现金'));
    await tester.pumpAndSettle();
    expect(uploads.single.$1, 7);
    expect(uploads.single.$2.single.cents, 1234);
    expect(
      await SharedPreferencesAsync().getString('ledger.entries.v1'),
      local,
    );
    await tester.tap(find.text('退出登录'));
    await tester.pumpAndSettle();
    expect(sessions.saved, isNull);
    expect(find.text('登录或注册'), findsOneWidget);
  });

  testWidgets('同步合并到本机，保留原账单并跳过重复笔数', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({});
    final ledger = LocalLedger(SharedPreferencesAsync());
    final same = Entry(DateTime(2026, 11, 1), false, '餐饮', 1800, '');
    final localOnly = Entry(DateTime(2026, 11, 2), false, '交通', 300, '');
    final remoteOnly = Entry(DateTime(2026, 11, 3), true, '工资', 10000, '');
    await ledger.writeEntries([same, localOnly]);
    final sessions = _SessionStore()
      ..saved = (username: 'demo', token: 'test-session');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfilePage(
            sessionStore: sessions,
            createBackend: () => _SyncBackend([same, same, remoteOnly]),
            readLocal: () async => (await ledger.read()).entries,
            mergeServerBills: (rows) async =>
                (await ledger.mergeEntries(rows)).added,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> sync() async {
      await tester.tap(find.text('同步账单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始同步'));
      await tester.pumpAndSettle();
    }

    await sync();
    expect(find.text('已同步 2 笔到本机，跳过 1 笔重复账单。'), findsOneWidget);
    await sync();
    expect(find.text('已同步 0 笔到本机，跳过 3 笔重复账单。'), findsOneWidget);
    final rows = (await ledger.read()).entries;
    expect(rows.map((e) => e.cents), [1800, 300, 1800, 10000]);
  });
}

class _SessionStore implements AccountSessionStore {
  AccountSession? saved;

  @override
  Future<AccountSession?> read(String scope) async => saved;

  @override
  Future<void> write(String scope, AccountSession session) async =>
      saved = session;

  @override
  Future<void> clear(String scope) async => saved = null;
}

class _UploadBackend extends LedgerBackend {
  _UploadBackend(this.uploads)
    : super(
        Uri.parse('http://localhost'),
        'test',
        client: MockClient((request) async {
          expect(request.url.path, '/auth/login');
          expect(jsonDecode(request.body), {
            'username': 'demo',
            'password': 'password',
          });
          return http.Response(
            '{"code":200,"data":{"token":"test-session"}}',
            200,
          );
        }),
      );
  final List<(int, List<Entry>)> uploads;

  @override
  Future<List<LedgerAccount>> accounts() async => [(id: 7, name: '现金')];

  @override
  Future<ImportResult> importEntries(
    List<Entry> incoming,
    int accountId, {
    bool dedupeAcrossAccounts = false,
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

class _SyncBackend extends LedgerBackend {
  _SyncBackend(this.rows) : super(Uri.parse('http://localhost'), 'test');
  final List<Entry> rows;

  @override
  Future<List<Entry>> entries() async => rows;
}
