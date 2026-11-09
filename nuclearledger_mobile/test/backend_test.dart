import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nuclearledger_mobile/backend.dart';
import 'package:nuclearledger_mobile/ledger.dart';

http.Response ok(Object? data) => http.Response.bytes(
  utf8.encode(jsonEncode({'code': 200, 'data': data})),
  200,
);

void main() {
  test('默认将注册和登录请求发往线上 HTTPS 后端', () {
    expect(configuredBackend(), Uri.parse('https://www.cshyt.com/api'));
  });

  test('登录、读取及新增使用后端约定的路径、鉴权和账单字段', () async {
    final calls = <String>[];
    final row = {
      'id': 11,
      'accountId': 4,
      'accountName': '现金',
      'categoryName': '餐饮',
      'amount': 19.9,
      'type': 'expense',
      'note': null,
      'transactionDate': '2026-11-05 09:12:00',
    };
    final client = MockClient((request) async {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['x-app-key'], 'flutter-test');
      if (request.url.path.endsWith('/login')) {
        expect(request.headers['authorization'], isNull);
        return ok({'token': 'test-token'});
      }
      expect(request.headers['authorization'], 'Bearer test-token');
      if (request.url.path.endsWith('/categories')) {
        return ok([
          {'id': 7, 'name': '餐饮', 'type': 'expense'},
        ]);
      }
      if (request.method == 'GET') return ok([row]);
      expect(jsonDecode(request.body), {
        'accountId': 4,
        'categoryId': 7,
        'amount': 19.9,
        'type': 'expense',
        'note': '',
        'transactionDate': '2026-11-05 09:12:00',
      });
      return ok(row);
    });
    final api = LedgerBackend(
      Uri.parse('http://localhost:8080/api'),
      'flutter-test',
      client: client,
    );
    await api.login('tester', 'password');
    final loaded = (await api.entries()).single;
    expect(loaded.cents, 1990);
    expect(loaded.accountId, 4);
    expect((await api.writeEntry(loaded, 4, existing: loaded)).id, 11);
    expect(calls, [
      'POST /api/auth/login',
      'GET /api/transactions',
      'GET /api/categories',
      'PUT /api/transactions/11',
    ]);
  });

  test('部分失败后重试只补传未写入的笔数，其他账户不参与去重', () async {
    final entry = Entry(DateTime(2026, 11, 5), false, '餐饮', 1990, '');
    final saved = <Map<String, Object?>>[
      {
        'id': 1,
        'accountId': 5,
        'accountName': '其他账户',
        'categoryName': '餐饮',
        'amount': 19.9,
        'type': 'expense',
        'transactionDate': '2026-11-05 00:00:00',
      },
    ];
    var attempts = 0;
    final api = LedgerBackend(
      Uri.parse('http://localhost:8080/api'),
      'test',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/login')) {
          return ok({'token': 'test-token'});
        }
        if (request.url.path.endsWith('/categories')) {
          return ok([
            {'id': 7, 'name': '餐饮', 'type': 'expense'},
          ]);
        }
        if (request.method == 'GET') return ok(saved);
        attempts++;
        if (attempts == 2) return http.Response('unavailable', 503);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final row = {
          ...body,
          'id': saved.length + 1,
          'categoryName': '餐饮',
          'accountName': '现金',
        };
        saved.add(row);
        return ok(row);
      }),
    );
    await api.login('tester', 'password');
    final first = await api.importEntries([entry, entry], 4);
    expect(first.saved, 1);
    expect(first.error, isNotNull);
    final retry = await api.importEntries([entry, entry], 4);
    expect(retry.saved, 1);
    expect(retry.skipped, 1);
    expect(retry.error, isNull);
    expect(saved.length, 3);
  });
}
