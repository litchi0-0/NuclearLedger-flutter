import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum WalnutStage {
  sprout(0, '小芽'),
  leaves(5, '展叶'),
  bud(20, '花苞'),
  bloom(60, '开花');

  const WalnutStage(this.threshold, this.label);
  final int threshold;
  final String label;

  static WalnutStage at(int count) =>
      values.lastWhere((stage) => count >= stage.threshold);

  WalnutStage? get next => this == bloom ? null : values[index + 1];
}

class WalnutProgress extends ChangeNotifier {
  WalnutProgress(this.prefs);
  final SharedPreferencesAsync prefs;

  int count = 0;
  bool visible = true;
  bool left = false;
  double height = .28;
  bool ready = false;
  bool evolved = false;

  WalnutStage get stage => WalnutStage.at(count);

  Future<void>? _loading;
  bool _disposed = false;

  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    count = math.max(0, await prefs.getInt('walnut.count') ?? 0);
    visible = await prefs.getBool('walnut.visible') ?? true;
    left = await prefs.getBool('walnut.left') ?? false;
    height = (await prefs.getDouble('walnut.height') ?? .28).clamp(0, 1);
    ready = true;
    if (!_disposed) notifyListeners();
  }

  Future<void> record() async {
    if (!ready) await load();
    if (_disposed) return;
    final previous = stage;
    count++;
    evolved = stage != previous;
    notifyListeners();
    await prefs.setInt('walnut.count', count);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> setVisible(bool value) async {
    visible = value;
    notifyListeners();
    await prefs.setBool('walnut.visible', value);
  }

  Future<void> dock(bool onLeft, double fraction) async {
    left = onLeft;
    height = fraction;
    notifyListeners();
    await prefs.setBool('walnut.left', onLeft);
    await prefs.setDouble('walnut.height', fraction);
  }
}

class WalnutOverlay extends StatefulWidget {
  const WalnutOverlay({
    super.key,
    required this.progress,
    required this.active,
    required this.onTap,
    required this.onMenu,
    required this.onDock,
    required this.child,
  });

  final WalnutProgress progress;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final void Function(bool, double) onDock;
  final Widget child;

  @override
  State<WalnutOverlay> createState() => _WalnutOverlayState();
}

class _WalnutOverlayState extends State<WalnutOverlay>
    with SingleTickerProviderStateMixin {
  static const size = 48.0;
  static const inset = 4.0;
  static const lane = size + inset;
  late final AnimationController hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late int lastCount = widget.progress.count;
  bool evolved = false;
  late bool wasReady = widget.progress.ready;
  Offset? drag;

  @override
  void initState() {
    super.initState();
    lastCount = widget.progress.count;
    widget.progress.addListener(onProgress);
  }

  void onProgress() {
    final count = widget.progress.count;
    if (!wasReady || count <= lastCount) {
      wasReady = widget.progress.ready;
      lastCount = count;
      return;
    }
    lastCount = count;
    evolved = widget.progress.evolved;
    if (widget.progress.visible) hop.forward(from: 0);
  }

  @override
  void dispose() {
    widget.progress.removeListener(onProgress);
    hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pet = widget.progress;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final reserve = pet.ready && pet.visible;
    return SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, bounds) {
          // Leave room for the existing extended FAB and for the hop.
          final maxX = math.max(inset, bounds.maxWidth - size - inset);
          final compact = bounds.maxWidth < 350;
          final maxY = math.max(12.0, bounds.maxHeight - size - 76);
          final top = compact ? maxY : 12.0;
          final parked = Offset(
            pet.left ? inset : maxX,
            top + (maxY - top) * pet.height,
          );
          final point = drag ?? parked;
          final canShow =
              reserve &&
              bounds.maxHeight >= (compact ? 220 : size + 88) &&
              bounds.maxWidth >= size + 2 * inset;
          return Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  left: canShow && !compact && pet.left ? lane : 0,
                  right: canShow && !compact && !pet.left ? lane : 0,
                  bottom: canShow && compact ? lane + 88 : 0,
                ),
                child: widget.child,
              ),
              if (canShow && widget.active)
                AnimatedPositioned(
                  duration: drag != null || reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  left: point.dx.clamp(inset, maxX),
                  top: point.dy.clamp(top, maxY),
                  width: size,
                  height: size,
                  child: Semantics(
                    label: '核桃，记一笔',
                    button: true,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: widget.onTap,
                        onLongPress: widget.onMenu,
                        child: GestureDetector(
                          onPanStart: (_) => setState(() => drag = parked),
                          onPanUpdate: (event) => setState(() {
                            final next = drag! + event.delta;
                            drag = Offset(
                              next.dx.clamp(inset, maxX),
                              next.dy.clamp(top, maxY),
                            );
                          }),
                          onPanCancel: () => setState(() => drag = null),
                          onPanEnd: (_) {
                            final end = drag ?? parked;
                            setState(() => drag = null);
                            widget.onDock(
                              end.dx + size / 2 < bounds.maxWidth / 2,
                              maxY == top
                                  ? pet.height
                                  : (end.dy - top) / (maxY - top),
                            );
                          },
                          child: AnimatedBuilder(
                            animation: hop,
                            builder: (context, _) {
                              final jump = hop.isAnimating
                                  ? math.sin(math.pi * hop.value)
                                  : 0.0;
                              return Transform.translate(
                                offset: Offset(
                                  0,
                                  reduced ? 0 : -jump * (evolved ? 10 : 5),
                                ),
                                child: Transform.rotate(
                                  angle: drag == null || reduced ? 0 : .14,
                                  child: WalnutArt(
                                    stage: pet.stage,
                                    happy: hop.isAnimating,
                                    flourish: !reduced && evolved ? jump : 0,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class WalnutArt extends StatelessWidget {
  const WalnutArt({
    super.key,
    required this.stage,
    this.happy = false,
    this.flourish = 0,
  });

  final WalnutStage stage;
  final bool happy;
  final double flourish;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _WalnutPainter(stage, happy, flourish));
}

class _WalnutPainter extends CustomPainter {
  const _WalnutPainter(this.stage, this.happy, this.flourish);
  final WalnutStage stage;
  final bool happy;
  final double flourish;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final scale = math.min(size.width, size.height) / 48;
    canvas.scale(scale);
    canvas.translate(-24, -24);
    final fill = Paint()..isAntiAlias = true;
    void oval(double x, double y, double w, double h, Color color) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        fill..color = color,
      );
    }

    void leaf(double x, double y, double angle, double length, Color color) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-9, -length * .68, 0, -length)
          ..quadraticBezierTo(9, -length * .72, 0, 0),
        fill..color = color,
      );
      canvas.restore();
    }

    oval(24, 43, 30, 3, const Color(0x24894e35));
    final expanded = stage != WalnutStage.sprout;
    leaf(
      24,
      19,
      (expanded ? -.98 : -.76) - flourish * .16,
      expanded ? 18 : 14,
      const Color(0xff719954),
    );
    leaf(
      24,
      19,
      (expanded ? .76 : .46) + flourish * .16,
      expanded ? 18 : 15,
      const Color(0xff588447),
    );
    if (stage == WalnutStage.bud) {
      oval(24, 10, 7, 10, const Color(0xffefbe68));
    } else if (stage == WalnutStage.bloom) {
      for (var i = 0; i < 5; i++) {
        final a = math.pi * 2 * i / 5;
        oval(
          24 + math.cos(a) * 4,
          10 + math.sin(a) * 4,
          6,
          6,
          const Color(0xffffe5a1),
        );
      }
      oval(24, 10, 5, 5, const Color(0xffce8444));
    }

    final head = Rect.fromLTWH(9, 15, 30, 25);
    canvas.drawOval(
      head,
      fill
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffd9edaf), Color(0xffa9cf91)],
        ).createShader(head),
    );
    fill.shader = null;
    final shell = Path()
      ..moveTo(5, 29)
      ..quadraticBezierTo(9, 26, 14, 30)
      ..quadraticBezierTo(24, 34, 35, 30)
      ..quadraticBezierTo(41, 27, 43, 30)
      ..cubicTo(41, 41, 34, 44, 24, 44)
      ..cubicTo(14, 44, 7, 40, 5, 29)
      ..close();
    canvas.drawPath(
      shell,
      fill
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffd99e65), Color(0xffa56842)],
        ).createShader(shell.getBounds()),
    );
    fill.shader = null;
    canvas.drawPath(
      Path()
        ..moveTo(9, 35)
        ..quadraticBezierTo(21, 41, 37, 35),
      Paint()
        ..color = const Color(0xff995b39)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final ticket = RRect.fromRectAndRadius(
      const Rect.fromLTWH(28, 31, 8, 8),
      const Radius.circular(2),
    );
    canvas.drawRRect(ticket, fill..color = const Color(0xffffeed0));
    final ink = Paint()
      ..color = const Color(0xff374638)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3;
    for (final x in [18.0, 30.0]) {
      if (happy) {
        canvas.drawPath(
          Path()
            ..moveTo(x - 2, 26)
            ..quadraticBezierTo(x, 22, x + 2, 26),
          ink,
        );
      } else {
        oval(x, 25, 2.5, 3.3, const Color(0xff374638));
      }
    }
    canvas.drawPath(
      Path()
        ..moveTo(22, 27)
        ..quadraticBezierTo(24, 30, 26, 27),
      ink,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WalnutPainter oldDelegate) =>
      stage != oldDelegate.stage ||
      happy != oldDelegate.happy ||
      flourish != oldDelegate.flourish;
}
