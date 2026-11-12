# 核记账（nuclearledger_mobile）

本地优先的 Flutter 记账 App：本地账本、账单导入、统计、核桃宠物与果园、
森林小岛像素场景。UI 主基调为星露谷像素风（详见 docs/superpowers/specs/）。

## 常用命令

- 跑全部测试：`flutter test`
- 渲染截图：`flutter test test/home_render_test.dart --dart-define=CAPTURE_HOME=true`
  （森林小岛：`flutter test test/stardew_world_render_test.dart --dart-define=CAPTURE_WORLD=true`）
- 静态检查：`flutter analyze`

## 约定

- 提交信息用中文；一个任务一个提交。
- 像素绘制遵循 `lib/stardew_ui.dart` 的常量与「isAntiAlias=false」硬边风格。
- 金额负号用 ASCII `-`（U+2212 像素字体缺字）。
- 新文案里的汉字需确认像素字体覆盖（子集含 GB2312 一二级汉字（6763 字）+
  符号区（1-9 区）+ lib/ 源码字符 + 常用符号；源字体本身缺 36 个罕用二级字，
  走 fontFamilyFallback 系统回退；极生僻字先用 fontTools 验证，必要时重跑
  `tools/build_pixel_font.py`）。
- 图表分类色板改动须用 dataviz `validate_palette.js` 过检（明度带/彩度/
  色盲/常人四关，环形图含首尾对），参照
  `docs/superpowers/specs/2026-11-12-统计占比果茶色板-design.md`。
- widget 测试里 `SharedPreferencesAsyncPlatform.instance` 的 InMemory 注入
  必须发生在构造 `SharedPreferencesAsync()` 之前（构造时即校验平台实例，
  顺序反了抛 StateError）。

## 素材授权

- `assets/stardew/`：星露谷物语原版图集（ConcernedApe），仅限非商业学习创作，
  来源见 `assets/stardew/SOURCE.md`。
- `assets/fonts/`：Fusion Pixel Font（OFL 1.1），子集化脚本 `tools/build_pixel_font.py`。

## 文档

设计文档在 `docs/superpowers/specs/`，实现计划在 `docs/superpowers/plans/`，
业务设计（核桃果园、森林小岛等）在 `docs/` 根下。
