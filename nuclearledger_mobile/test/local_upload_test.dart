import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nuclearledger_mobile/account_session.dart';
import 'package:nuclearledger_mobile/backend.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/profile_page.dart';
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
