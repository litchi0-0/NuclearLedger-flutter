import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:nuclearledger_mobile/main.dart';
import 'package:nuclearledger_mobile/backend.dart';
import 'package:nuclearledger_mobile/ledger.dart';
import 'package:nuclearledger_mobile/entry_editor.dart';
import 'package:nuclearledger_mobile/walnut_pet.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'walnut.count': 0});
    const channel = MethodChannel('nuclearledger/walnut_overlay');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => null);
  });

  testWidgets('首页展示核桃状态，收支汇总只在统计页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    final summary = find.textContaining('本月结余');
    expect(find.text('好感 0 · 成长 0'), findsOneWidget);
    expect(summary, findsNothing);
    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    expect(summary, findsOneWidget);
    expect(find.text('好感 0 · 成长 0'), findsNothing);
    await tester.tap(find.text('明细'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('好感 0 · 成长 0'));
    await tester.pumpAndSettle();
    expect(find.text('核桃果园'), findsOneWidget);
  });

  testWidgets('新增才成长，破壳后重启保留进度', (tester) async {
    final pet = find.bySemanticsLabel('核桃，轻点互动，长按记一笔');
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    Future<void> viewGrowth(String label) async {
      await tester.tap(find.byTooltip('账本菜单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('核桃成长'));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
    }

    await tester.longPress(pet);
    await tester.pumpAndSettle();
    expect(pet, findsNothing);
    expect(find.byType(EntryEditor), findsOneWidget);
    Navigator.of(tester.element(find.byType(EntryEditor))).pop();
    await tester.pumpAndSettle();
    await viewGrowth('累计记账 0 笔');

    for (var i = 0; i < 5; i++) {
      await tester.longPress(pet);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '8');
      await tester.tap(find.widgetWithText(ActionChip, '餐饮'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('保存账单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存账单'));
      await tester.pumpAndSettle();
    }
    await viewGrowth('累计记账 5 笔');

    await tester.tap(find.text('餐饮').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存账单'));
    await tester.tap(find.text('保存账单'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    await viewGrowth('累计记账 5 笔');
    semantics.dispose();
  });

  testWidgets('拖动吸到左边，隐藏后可从菜单恢复', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(360, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    final pet = find.bySemanticsLabel('核桃，轻点互动，长按记一笔');
    await tester.drag(pet, const Offset(-300, 80));
    await tester.pumpAndSettle();
    expect(tester.getCenter(pet).dx, lessThan(60));
    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpAndSettle();
    expect(tester.getCenter(pet).dx, lessThan(60));
    await tester.tap(find.byTooltip('账本菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('隐藏核桃'));
    await tester.pumpAndSettle();
    expect(pet, findsNothing);
    await tester.tap(find.byTooltip('账本菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示核桃'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(pet).dx, lessThan(60));
    semantics.dispose();
  });

  testWidgets('浮层不挤动正文，待机动作不会挪动触控区域', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.binding.setSurfaceSize(const Size(360, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    final body = find.byType(CustomScrollView);
    final pet = find.bySemanticsLabel('核桃，轻点互动，长按记一笔');
    final art = find.descendant(of: pet, matching: find.byType(WalnutArt));
    final bodyRect = tester.getRect(body);
    final petRect = tester.getRect(pet);
    final initial = tester.getCenter(art);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.getCenter(art).dy, lessThan(initial.dy));
    expect(tester.getRect(pet), petRect);

    await tester.tap(find.byTooltip('账本菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('隐藏核桃'));
    await tester.pumpAndSettle();
    expect(tester.getRect(body), bodyRect);
    semantics.dispose();
  });

  testWidgets('轻点只互动，长按记账，后台互动读回不重复', (tester) async {
    const channel = MethodChannel('nuclearledger/walnut_overlay');
    final messenger = tester.binding.defaultBinaryMessenger;
    var systemTaps = 0;
    var quickEntry = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'snapshot') return null;
      final snapshot = {'interactions': systemTaps, 'quickEntry': quickEntry};
      quickEntry = false;
      return snapshot;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    final pet = find.bySemanticsLabel('核桃，轻点互动，长按记一笔');
    await tester.tap(pet);
    await tester.pumpAndSettle();
    expect(find.byType(EntryEditor), findsNothing);
    expect(pet, findsOneWidget);

    systemTaps = 4;
    quickEntry = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(EntryEditor), findsOneWidget);
    Navigator.of(tester.element(find.byType(EntryEditor))).pop();
    await tester.pumpAndSettle();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(EntryEditor), findsNothing);

    await tester.tap(find.byTooltip('账本菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('核桃成长'));
    await tester.pumpAndSettle();
    expect(find.text('好感度 5 · 成长值 5'), findsOneWidget);
    expect(find.text('累计记账 0 笔'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('核桃 · 破壳'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('跨 App 浮窗要主动开启，也能从账本菜单关闭', (tester) async {
    const channel = MethodChannel('nuclearledger/walnut_overlay');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    var enabled = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'status':
          return enabled;
        case 'enable':
          enabled = true;
          return 'enabled';
        case 'disable':
          enabled = false;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    expect(calls, ['snapshot', 'setBaseGrowth']);

    Future<void> openSettings() async {
      await tester.tap(find.byTooltip('账本菜单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('跨 App 悬浮'));
      await tester.pumpAndSettle();
    }

    await openSettings();
    expect(calls, ['snapshot', 'setBaseGrowth', 'status']);
    await tester.tap(find.text('开启悬浮'));
    await tester.pumpAndSettle();
    expect(enabled, isTrue);

    await openSettings();
    await tester.tap(find.text('关闭悬浮'));
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
  });

  testWidgets('服务器只在确认新增成功后累计成长', (tester) async {
    final backend = _TestBackend();
    await tester.pumpWidget(MaterialApp(home: LedgerHome(backend: backend)));
    await tester.pumpAndSettle();

    Future<void> addEntry() async {
      await tester.tap(find.text('记一笔'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '8');
      await tester.tap(find.widgetWithText(ActionChip, '餐饮'));
      await tester.ensureVisible(find.text('保存账单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存账单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('现金'));
      await tester.pumpAndSettle();
    }

    Future<void> expectCount(int count) async {
      await tester.tap(find.byTooltip('账本菜单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('核桃成长'));
      await tester.pumpAndSettle();
      expect(find.text('累计记账 $count 笔'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
    }

    await addEntry();
    expect(find.text('操作未完成：测试失败'), findsOneWidget);
    await expectCount(0);
    backend.fail = false;
    await addEntry();
    await expectCount(1);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    await expectCount(1);
  });
}

class _TestBackend extends LedgerBackend {
  _TestBackend()
    : super(
        Uri.parse('http://localhost'),
        'test',
        client: MockClient(
          (_) async => throw StateError('Unexpected HTTP request'),
        ),
      );
  bool fail = true;

  @override
  Future<List<Entry>> entries() async => [];

  @override
  Future<List<LedgerAccount>> accounts() async => [(id: 1, name: '现金')];

  @override
  Future<Entry> writeEntry(
    Entry entry,
    int accountId, {
    Entry? existing,
  }) async {
    if (fail) throw const ApiError('测试失败');
    return entry;
  }
}
