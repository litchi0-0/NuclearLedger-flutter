import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:nuclearledger_mobile/walnut_orchard_page.dart';
import 'package:nuclearledger_mobile/walnut_pet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('种两代树，重复领果，换代不继承旧宠成长', () async {
    final pet = WalnutProgress(SharedPreferencesAsync());
    await pet.load();
    expect(pet.orchard.active, isFalse);
    expect(await pet.claimFirst(), isTrue);
    expect(pet.stage, WalnutStage.seed);
    expect(await pet.claimFirst(), isFalse);
    for (var i = 1; i <= 60; i++) {
      await pet.interact();
      if (i == 5) expect(pet.stage, WalnutStage.cracked);
      if (i == 20) expect(pet.stage, WalnutStage.leaves);
      if (i == 40) expect(pet.stage, WalnutStage.sapling);
    }
    expect(pet.stage, WalnutStage.tree);
    expect(await pet.plant(0), isTrue);
    expect(await pet.claimFruit(0), isTrue);
    expect(pet.growth, 0);
    expect(pet.affection, 0);
    expect(await pet.claimFruit(0), isFalse);

    for (var i = 0; i < 3; i++) {
      await pet.record();
    }
    expect(pet.hasFruit(pet.orchard.trees.single), isTrue);
    for (var i = 0; i < 57; i++) {
      await pet.interact();
    }
    expect(await pet.plant(1), isTrue);
    expect(await pet.claimFruit(0), isTrue);
    expect(pet.growth, 0);

    final reopened = WalnutProgress(SharedPreferencesAsync());
    await reopened.load();
    expect(reopened.orchard.trees.map((tree) => tree.plot), [0, 1]);
    expect(reopened.orchard.active, isTrue);
    expect(reopened.growth, 0);
    expect(reopened.count, 3);
    expect(reopened.hasFruit(reopened.orchard.trees.first), isFalse);
    expect(reopened.hasFruit(reopened.orchard.trees.last), isTrue);
  });

  testWidgets('窄屏果园可以首领、选择空地种树并从树上领下一颗', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final pet = WalnutProgress(SharedPreferencesAsync());
    await pet.load();
    await tester.pumpWidget(MaterialApp(home: WalnutOrchardPage(pet: pet)));
    await tester.tap(find.text('领取第一颗核桃'));
    await tester.pumpAndSettle();
    expect(find.text('当前核桃 · 核桃'), findsOneWidget);
    for (var i = 0; i < 60; i++) {
      await pet.interact();
    }
    await tester.pumpAndSettle();
    expect(find.text('当前核桃 · 大树'), findsOneWidget);
    await tester.tap(find.text('空地 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认种下'));
    await tester.pumpAndSettle();
    expect(find.text('悬浮位空着'), findsOneWidget);
    await tester.tap(find.text('核桃树 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('领取小核桃'));
    await tester.pumpAndSettle();
    expect(find.text('当前核桃 · 核桃'), findsOneWidget);
    expect(find.text('成长值 0 · 好感度 0'), findsOneWidget);
    expect(find.text('核桃树 2'), findsOneWidget);
  });
}
