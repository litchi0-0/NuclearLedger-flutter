import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/main.dart';
import 'package:nuclearledger_mobile/entry_editor.dart';
import 'package:nuclearledger_mobile/walnut_live_activity.dart';
import 'package:nuclearledger_mobile/walnut_pet.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('nuclearledger/walnut_live_activity');
  final calls = <MethodCall>[];
  late WalnutLiveActivity activity;

  setUp(() {
    calls.clear();
    activity = WalnutLiveActivity();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'status') {
            return {'supported': true, 'enabled': true, 'active': false};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'starting includes current stage, growth and successful entry count',
    () async {
      await activity.start(stage: WalnutStage.leaves, growth: 23, count: 8);
      expect(calls.single.method, 'start');
      expect(calls.single.arguments, {
        'stage': 'leaves',
        'growth': 23,
        'count': 8,
      });
    },
  );

  test(
    'planting the active pet ends the activity instead of displaying a seed',
    () async {
      await activity.sync(
        active: false,
        stage: WalnutStage.seed,
        growth: 0,
        count: 8,
      );
      expect(calls.single.method, 'end');
    },
  );

  test('growth updates do not request a new activity', () async {
    await activity.sync(
      active: true,
      stage: WalnutStage.tree,
      growth: 60,
      count: 12,
    );
    expect(calls.single.method, 'update');
    expect(calls.single.arguments['stage'], 'tree');
  });

  test('missing native implementation is reported as unavailable', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    final status = await activity.status();
    expect(status.supported, false);
    expect(status.active, false);
  });

  test('permission and request failures are not treated as success', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
          throw PlatformException(code: 'disabled');
        });
    await expectLater(
      activity.start(stage: WalnutStage.seed, growth: 0, count: 0),
      throwsA(isA<PlatformException>()),
    );
  });

  testWidgets('iOS menu starts a session only after the user chooses start', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'walnut.count': 3});
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'start'), isEmpty);
    await tester.tap(find.byTooltip('账本菜单'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('灵动岛与锁屏核桃'));
    await tester.pumpAndSettle();
    expect(find.text('开始记账活动'), findsOneWidget);
    await tester.tap(find.text('开始记账活动'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'start'), hasLength(1));
    expect(find.text('核桃实时活动已开启'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'cold launch consumes the activity link and opens a single editor',
    (tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      var pending = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'takeQuickEntry') {
              final result = pending;
              pending = false;
              return result;
            }
            return null;
          });
      await tester.pumpWidget(const MainApp());
      await tester.pumpAndSettle();
      expect(find.byType(EntryEditor), findsOneWidget);
      expect(calls.where((call) => call.method == 'start'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('an activity link waits for a pending import to finish', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final originalPicker = FilePickerPlatform.instance;
    final picker = PendingFilePicker();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = originalPicker);
    var pending = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'takeQuickEntry') {
        final result = pending;
        pending = false;
        return result;
      }
      return null;
    });
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入账单'));
    await tester.pump();
    pending = true;
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('quickEntry'),
      ),
      null,
    );
    await tester.pump();
    expect(find.byType(EntryEditor), findsNothing);
    picker.selection.complete(null);
    await tester.pumpAndSettle();
    expect(find.byType(EntryEditor), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

class PendingFilePicker extends FilePickerPlatform {
  final selection = Completer<PlatformFile?>();

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) => selection.future;
}
