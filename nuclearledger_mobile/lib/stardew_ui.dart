import 'package:flutter/material.dart';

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
