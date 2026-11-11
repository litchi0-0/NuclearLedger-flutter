import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/ledger_theme.dart';

void main() {
  test('全局主题使用像素字体并保留系统回退', () {
    final theme = walnutLedgerTheme();
    // ThemeData(fontFamily:) 会 apply 到整个 textTheme，覆盖全局样式。
    expect(theme.textTheme.bodyMedium?.fontFamily, 'FusionPixel');
    expect(theme.textTheme.titleLarge?.fontFamily, 'FusionPixel');
    expect(
      theme.textTheme.bodyMedium?.fontFamilyFallback,
      const ['.AppleSystemUIFont', 'Roboto'],
    );
  });
}
