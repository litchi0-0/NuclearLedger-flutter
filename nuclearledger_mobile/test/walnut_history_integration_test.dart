import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/backend.dart';

void main() {
  final url = Platform.environment['LEDGER_TEST_API_URL'];
  test('对话可在重登后分页读回，不会出现在其他账号或应用', () async {
    final name = 'chat_qa_${DateTime.now().microsecondsSinceEpoch}';
    const password = 'test-password-123';
    LedgerBackend client([String key = 'nl_flutter_2026']) {
      final api = LedgerBackend(Uri.parse(url!), key);
      addTearDown(api.close);
      return api;
    }

    final owner = client();
    await owner.login(name, password, register: true);
    for (var i = 0; i < 51; i++) {
      await owner.saveWalnutExchange('问题 $i', '回答 $i', '汇总 $i');
    }
    final secondDevice = client();
    await secondDevice.login(name, password);
    final firstPage = await secondDevice.walnutHistory();
    expect(firstPage.length, 50);
    expect(firstPage.first.reply, '回答 50');
    final older = await secondDevice.walnutHistory(before: firstPage.last.id);
    expect(older.single.question, '问题 0');
    expect(older.single.summary, '汇总 0');

    final otherUser = client();
    await otherUser.login('${name}_other', password, register: true);
    expect(await otherUser.walnutHistory(), isEmpty);
    final otherApp = client('nl_web_2026');
    await otherApp.login(name, password, register: true);
    expect(await otherApp.walnutHistory(), isEmpty);
  }, skip: url == null ? '仅对隔离后端设置 LEDGER_TEST_API_URL' : false);
}
