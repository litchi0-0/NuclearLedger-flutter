import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/walnut_pet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/walnut_chat.dart';

void main() {
  test('模型声称添加好了也不显示为已入账', () {
    expect(walnutReplyForLedger('账单添加好了！', hasDraft: false), contains('没有生成'));
    expect(walnutReplyForLedger('已帮你记下。', hasDraft: true), contains('草稿'));
    expect(walnutReplyForLedger('你好呀！', hasDraft: false), '你好呀！');
  });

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

  testWidgets('分析支出每次读取最新账单并附带账本上下文', (tester) async {
    var cents = 1800;
    final sent = <Map<String, dynamic>>[];
    final mock = MockClient((request) async {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({'analyzed': true, 'reply': '餐饮是主要支出', 'draft': null}),
        ),
        200,
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WalnutChat(
            stage: WalnutStage.seed,
            readEntries: () async => [
              Entry(DateTime.now(), false, '餐饮', cents, '私人备注'),
              Entry(
                DateTime.now().subtract(const Duration(days: 1)),
                false,
                '餐饮',
                99000,
                '',
              ),
              Entry(DateTime.now(), true, '工资', 100000, ''),
            ],
          ),
        ),
      );
      Future<void> ask(String question) async {
        await tester.enterText(find.byType(TextField), question);
        await tester.tap(find.byTooltip('发送消息'));
        await tester.pumpAndSettle();
      }

      await ask('今天花费多少');
      expect(find.text('餐饮是主要支出'), findsOneWidget);
      cents = 3000;
      await ask('你看下');
      expect(sent.map((body) => body['analysis']['total_cents']), [1800, 3000]);
      expect(sent.last['ledger_context']['details'], isNotEmpty);
    }, () => mock);
  });

  testWidgets('普通问题每次先读取最新账本再发送', (tester) async {
    var reads = 0;
    final sent = <Map<String, dynamic>>[];
    final mock = MockClient((request) async {
      expect(reads, sent.length + 1);
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response.bytes(
        utf8.encode(jsonEncode({'reply': '已查看账本'})),
        200,
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WalnutChat(
            stage: WalnutStage.seed,
            readEntries: () async {
              reads++;
              return [Entry(DateTime.now(), true, '工资', reads * 10000, '')];
            },
          ),
        ),
      );
      for (final question in ['工资到账了吗', '再帮我看看']) {
        await tester.enterText(find.byType(TextField), question);
        await tester.tap(find.byTooltip('发送消息'));
        await tester.pumpAndSettle();
      }
      expect(reads, 2);
      expect(sent.first['ledger_context']['income_cents'], 10000);
      expect(sent.last['ledger_context']['income_cents'], 20000);
    }, () => mock);
  });

  testWidgets('账本读取失败时不请求AI并保留问题供重试', (tester) async {
    var calls = 0;
    final mock = MockClient((_) async {
      calls++;
      return http.Response('{}', 200);
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WalnutChat(
            stage: WalnutStage.seed,
            readEntries: () async => throw StateError('read failed'),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '工资到账了吗');
      await tester.tap(find.byTooltip('发送消息'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.text('暂时无法读取本机账本，请重试'), findsOneWidget);
      expect(find.widgetWithText(TextField, '工资到账了吗'), findsOneWidget);
    }, () => mock);
  });

  testWidgets('保存后继续记账，不把上一笔送回模型', (tester) async {
    final sent = <Map<String, dynamic>>[];
    final mock = MockClient((request) async {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(
        jsonEncode({
          'reply': '请核对',
          'draft': {
            'type': 'expense',
            'cents': sent.length * 100,
            'category': '餐饮',
            'date': '2026-11-09',
          },
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WalnutChat(
            stage: WalnutStage.seed,
            readEntries: () async => [],
            onReviewDraft: (_) async => true,
          ),
        ),
      );
      Future<void> ask(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.byTooltip('发送消息'));
        await tester.pumpAndSettle();
      }

      await ask('早餐花了1元');
      await tester.tap(find.text('核对账单'));
      await tester.pumpAndSettle();
      await ask('午餐花了2元');
      expect(sent.last['message'], '午餐花了2元');
      expect(sent.last['history'], isEmpty);
      expect(find.text('已保存到账本'), findsOneWidget);
      expect(find.text('核对账单'), findsOneWidget);
    }, () => mock);
  });

  testWidgets('两笔草稿可以分别核对，第一笔保存后第二笔仍可操作', (tester) async {
    final reviewed = <int>[];
    final client = MockClient((request) async {
      expect(jsonDecode(request.body)['multiple_drafts'], isTrue);
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'reply': '两笔草稿',
            'drafts': [
              {
                'type': 'expense',
                'cents': 1600,
                'category': '餐饮',
                'date': '2026-11-09',
              },
              {
                'type': 'expense',
                'cents': 300,
                'category': '交通',
                'date': '2026-11-09',
              },
            ],
          }),
        ),
        200,
      );
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: WalnutChat(
            stage: WalnutStage.seed,
            readEntries: () async => [],
            onReviewDraft: (entry) async {
              reviewed.add(entry.cents);
              return true;
            },
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '重庆小面用了16，电瓶车租花了3块');
      await tester.tap(find.byTooltip('发送消息'));
      await tester.pumpAndSettle();
      final review = find.text('核对账单');
      expect(review, findsNWidgets(2));
      await tester.ensureVisible(review.first);
      await tester.tap(review.first);
      await tester.pumpAndSettle();
      expect(find.text('已保存到账本'), findsOneWidget);
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(reviewed, [1600, 300]);
      expect(review, findsNothing);
    }, () => client);
  });
}
