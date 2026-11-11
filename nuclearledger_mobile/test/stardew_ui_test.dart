import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/stardew_ui.dart';

void main() {
  testWidgets('StardewPanel 渲染 child 且点击触发 onTap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: StardewPanel(
            onTap: () => taps++,
            child: const Text('面板内容'),
          ),
        ),
      ),
    );
    expect(find.text('面板内容'), findsOneWidget);
    await tester.tap(find.text('面板内容'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('StardewPanel 无 onTap 时不包含 InkWell', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: StardewPanel(child: Text('纯展示'))),
      ),
    );
    expect(find.text('纯展示'), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('StardewProgressBar 暴露语义标签且 0/1 边界不抛异常', (tester) async {
    for (final value in [0.0, 0.4, 1.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StardewProgressBar(value: value, semanticsLabel: '成长进度'),
          ),
        ),
      );
      expect(find.bySemanticsLabel('成长进度'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
