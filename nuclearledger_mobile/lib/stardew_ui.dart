import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import 'ledger_theme.dart';

/// 星露谷 UI 配色（见设计文档视觉规格）。
const stardewPanelInk = Color(0xff6e4423);
const stardewPanelEdge = Color(0xffd8a866);
const stardewPanelFill = Color(0xfffff6df);
const stardewPaperBase = Color(0xfff4e6c6);
const stardewPaperDot = Color(0xffece0c0);

/// 星露谷对话框式像素面板：外 2px 深棕、内 2px 橙棕双层描边，
/// 四角 3 级台阶切角，硬边无抗锯齿。
class StardewPanel extends StatelessWidget {
  const StardewPanel({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(12),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _StardewPanelPainter(),
    child: Material(
      color: Colors.transparent,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    ),
  );
}

class _StardewPanelPainter extends CustomPainter {
  const _StardewPanelPainter();

  /// 3 级台阶像素切角矩形：每级 dx = dy = unit，总切角 3×unit。
  static Path _steppedRect(Rect r, double unit) {
    final u = unit;
    final p = Path();
    p.moveTo(r.left + 3 * u, r.top);
    p.lineTo(r.right - 3 * u, r.top);
    // 右上角
    p.lineTo(r.right - 3 * u, r.top + u);
    p.lineTo(r.right - 2 * u, r.top + u);
    p.lineTo(r.right - 2 * u, r.top + 2 * u);
    p.lineTo(r.right - u, r.top + 2 * u);
    p.lineTo(r.right - u, r.top + 3 * u);
    p.lineTo(r.right, r.top + 3 * u);
    p.lineTo(r.right, r.bottom - 3 * u);
    // 右下角
    p.lineTo(r.right - u, r.bottom - 3 * u);
    p.lineTo(r.right - u, r.bottom - 2 * u);
    p.lineTo(r.right - 2 * u, r.bottom - 2 * u);
    p.lineTo(r.right - 2 * u, r.bottom - u);
    p.lineTo(r.right - 3 * u, r.bottom - u);
    p.lineTo(r.right - 3 * u, r.bottom);
    p.lineTo(r.left + 3 * u, r.bottom);
    // 左下角
    p.lineTo(r.left + 3 * u, r.bottom - u);
    p.lineTo(r.left + 2 * u, r.bottom - u);
    p.lineTo(r.left + 2 * u, r.bottom - 2 * u);
    p.lineTo(r.left + u, r.bottom - 2 * u);
    p.lineTo(r.left + u, r.bottom - 3 * u);
    p.lineTo(r.left, r.bottom - 3 * u);
    p.lineTo(r.left, r.top + 3 * u);
    // 左上角
    p.lineTo(r.left + u, r.top + 3 * u);
    p.lineTo(r.left + u, r.top + 2 * u);
    p.lineTo(r.left + 2 * u, r.top + 2 * u);
    p.lineTo(r.left + 2 * u, r.top + u);
    p.lineTo(r.left + 3 * u, r.top + u);
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    final full = Offset.zero & size;
    paint.color = stardewPanelInk;
    canvas.drawPath(_steppedRect(full, 1), paint);
    paint.color = stardewPanelEdge;
    canvas.drawPath(_steppedRect(full.deflate(2), 1), paint);
    paint.color = stardewPanelFill;
    canvas.drawPath(_steppedRect(full.deflate(4), 1), paint);
  }

  @override
  bool shouldRepaint(covariant _StardewPanelPainter oldDelegate) => false;
}

/// 星露谷式像素进度条：深棕外框 + 米黄空槽 + 格子化填充（6px 格、1px 缝）。
class StardewProgressBar extends StatelessWidget {
  const StardewProgressBar({
    super.key,
    required this.value,
    required this.semanticsLabel,
    this.height = 12,
  });

  final double value;
  final String semanticsLabel;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _StardewProgressPainter(value)),
    ),
  );
}

class _StardewProgressPainter extends CustomPainter {
  const _StardewProgressPainter(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    // NaN.clamp 仍返回 NaN，会让下方 .round() 抛 UnsupportedError，先归零。
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final paint = Paint()..isAntiAlias = false;
    final full = Offset.zero & size;
    paint.color = stardewPanelInk;
    canvas.drawRect(full, paint);
    final track = full.deflate(2);
    paint.color = stardewPanelFill;
    canvas.drawRect(track, paint);
    const cell = 6.0;
    const gap = 1.0;
    final cells = ((track.width + gap) / (cell + gap)).floor();
    final lit = (cells * v).round();
    paint.color = ledgerGreen;
    for (var i = 0; i < lit; i++) {
      canvas.drawRect(
        Rect.fromLTWH(track.left + i * (cell + gap), track.top, cell, track.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StardewProgressPainter oldDelegate) =>
      oldDelegate.value != value;
}

/// 星露谷式纸面背景：暖米黄底 + 每 8px 一个 1px 浅色织纹点。
/// RepaintBoundary 隔离重绘，滚动列表不触发背景重画。
class StardewPaperBackground extends StatelessWidget {
  const StardewPaperBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: const _StardewPaperPainter(), child: child),
  );
}

class _StardewPaperPainter extends CustomPainter {
  const _StardewPaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    paint.color = stardewPaperBase;
    canvas.drawRect(Offset.zero & size, paint);
    final points = <Offset>[
      for (var y = 4.0; y < size.height; y += 8)
        for (var x = 4.0; x < size.width; x += 8) Offset(x, y),
    ];
    paint.color = stardewPaperDot;
    canvas.drawPoints(PointMode.points, points, paint..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _StardewPaperPainter oldDelegate) => false;
}
