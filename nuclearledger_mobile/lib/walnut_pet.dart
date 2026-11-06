import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'walnut_orchard_state.dart';

enum WalnutStage {
  seed(0, '核桃'),
  cracked(5, '破壳'),
  leaves(20, '长叶'),
  sapling(40, '小树'),
  tree(60, '大树');

  const WalnutStage(this.threshold, this.label);
  final int threshold;
  final String label;

  static WalnutStage at(int count) =>
      values.lastWhere((stage) => count >= stage.threshold);

  WalnutStage? get next => this == tree ? null : values[index + 1];
}

class WalnutProgress extends ChangeNotifier {
  WalnutProgress(this.prefs);
  final SharedPreferencesAsync prefs;

  int count = 0;
  int localInteractions = 0;
  int systemInteractions = 0;
  WalnutOrchard orchard = const WalnutOrchard();
  bool savingOrchard = false;
  int get affection => orchard.active
      ? math.max(0, localInteractions - orchard.startLocal) +
            math.max(0, systemInteractions - orchard.startSystem)
      : 0;
  int get growth => orchard.active
      ? math.min(
          WalnutStage.tree.threshold,
          math.max(0, count - orchard.startCount) + affection,
        )
      : 0;
  int get nativeBaseGrowth =>
      count -
      orchard.startCount +
      localInteractions -
      orchard.startLocal -
      orchard.startSystem;
  int quickEntryRequests = 0;
  bool visible = true;
  bool left = false;
  double height = .28;
  bool ready = false;
  bool evolved = false;

  WalnutStage get stage => WalnutStage.at(growth);

  Future<void>? _loading;
  bool _disposed = false;

  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    final oldCount = await prefs.getInt('walnut.count');
    count = math.max(0, oldCount ?? 0);
    localInteractions = math.max(
      0,
      await prefs.getInt('walnut.interactions') ?? 0,
    );
    visible = await prefs.getBool('walnut.visible') ?? true;
    left = await prefs.getBool('walnut.left') ?? false;
    height = (await prefs.getDouble('walnut.height') ?? .28).clamp(0, 1);
    final savedOrchard = await prefs.getString('walnut.orchard.v1');
    orchard = savedOrchard != null
        ? WalnutOrchard.fromJson(
            jsonDecode(savedOrchard) as Map<String, dynamic>,
          )
        : WalnutOrchard(
            active:
                oldCount != null ||
                localInteractions > 0 ||
                systemInteractions > 0 ||
                await prefs.getString('ledger.entries.v1') != null,
          );
    if (savedOrchard == null) {
      await prefs.setString('walnut.orchard.v1', jsonEncode(orchard.toJson()));
    }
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

  Future<void> interact() async {
    if (!ready || _disposed || !orchard.active) return;
    final previous = stage;
    localInteractions++;
    evolved = stage != previous;
    notifyListeners();
    await prefs.setInt('walnut.interactions', localInteractions);
  }

  int untilFruit(WalnutTree tree) =>
      tree.pickedAt == null ? 0 : math.max(0, 3 - (count - tree.pickedAt!));
  bool hasFruit(WalnutTree tree) => untilFruit(tree) == 0;

  Future<bool> claimFirst() async {
    if (!ready || orchard.active || orchard.trees.isNotEmpty) return false;
    return _saveOrchard(_newPet(orchard.trees));
  }

  Future<bool> plant(int plot) async {
    if (!ready ||
        !orchard.active ||
        stage != WalnutStage.tree ||
        plot < 0 ||
        plot >= orchard.plotCount ||
        orchard.trees.any((tree) => tree.plot == plot)) {
      return false;
    }
    return _saveOrchard(
      WalnutOrchard(
        trees: [
          ...orchard.trees,
          (plot: plot, planted: DateTime.now(), pickedAt: null),
        ],
      ),
    );
  }

  Future<bool> claimFruit(int plot) async {
    if (!ready ||
        orchard.active ||
        !orchard.trees.any((tree) => tree.plot == plot && hasFruit(tree))) {
      return false;
    }
    return _saveOrchard(
      _newPet([
        for (final tree in orchard.trees)
          if (tree.plot == plot)
            (plot: tree.plot, planted: tree.planted, pickedAt: count)
          else
            tree,
      ]),
    );
  }

  WalnutOrchard _newPet(List<WalnutTree> trees) => WalnutOrchard(
    active: true,
    startCount: count,
    startLocal: localInteractions,
    startSystem: systemInteractions,
    trees: trees,
  );

  Future<bool> _saveOrchard(WalnutOrchard next) async {
    if (savingOrchard || _disposed) return false;
    savingOrchard = true;
    notifyListeners();
    try {
      await prefs.setString('walnut.orchard.v1', jsonEncode(next.toJson()));
      orchard = next;
      evolved = false;
      return true;
    } finally {
      savingOrchard = false;
      if (!_disposed) notifyListeners();
    }
  }

  void updateSystem(int interactions, {required bool quickEntry}) {
    if (_disposed) return;
    final previous = stage;
    systemInteractions = math.max(systemInteractions, interactions);
    evolved = stage != previous;
    if (quickEntry) quickEntryRequests++;
    notifyListeners();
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
    required this.onQuickEntry,
    required this.onDock,
    required this.child,
  });

  final WalnutProgress progress;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onQuickEntry;
  final void Function(bool, double) onDock;
  final Widget child;

  @override
  State<WalnutOverlay> createState() => _WalnutOverlayState();
}

class _WalnutOverlayState extends State<WalnutOverlay>
    with TickerProviderStateMixin {
  static const size = 48.0;
  static const inset = 4.0;
  late final AnimationController hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final AnimationController idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final motion = Listenable.merge([hop, idle]);
  Timer? idleTimer;
  bool reduced = false;
  late int lastCount = widget.progress.growth;
  bool evolved = false;
  late bool wasReady = widget.progress.ready;
  Offset? drag;

  @override
  void initState() {
    super.initState();
    lastCount = widget.progress.growth;
    widget.progress.addListener(onProgress);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    syncIdle();
  }

  @override
  void didUpdateWidget(WalnutOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    syncIdle();
  }

  void syncIdle() {
    if (!widget.active ||
        !widget.progress.ready ||
        !widget.progress.visible ||
        !widget.progress.orchard.active ||
        reduced) {
      idleTimer?.cancel();
      idleTimer = null;
      if (idle.isAnimating) idle.reset();
      return;
    }
    idleTimer ??= Timer.periodic(const Duration(seconds: 3), (_) {
      if (!hop.isAnimating && drag == null) idle.forward(from: 0);
    });
  }

  void onProgress() {
    final count = widget.progress.growth;
    if (!wasReady || count <= lastCount) {
      wasReady = widget.progress.ready;
      lastCount = count;
      return;
    }
    lastCount = count;
    evolved = widget.progress.evolved;
    if (widget.progress.visible) {
      if (idle.isAnimating) idle.reset();
      hop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    widget.progress.removeListener(onProgress);
    idleTimer?.cancel();
    idle.dispose();
    hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pet = widget.progress;
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final minX = padding.left + inset;
        final maxX = math.max(
          minX,
          bounds.maxWidth - padding.right - size - inset,
        );
        const top = 12.0;
        // The Scaffold already excludes the app bar and bottom navigation.
        final maxY = math.max(top, bounds.maxHeight - size - 76);
        final parked = Offset(
          pet.left ? minX : maxX,
          top + (maxY - top) * pet.height,
        );
        final point = drag ?? parked;
        final canShow =
            pet.ready &&
            pet.visible &&
            pet.orchard.active &&
            bounds.maxHeight >= size + 88 &&
            bounds.maxWidth - padding.horizontal >= size + 2 * inset;
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (canShow && widget.active)
              AnimatedPositioned(
                duration: drag != null || reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                left: point.dx.clamp(minX, maxX),
                top: point.dy.clamp(top, maxY),
                width: size,
                height: size,
                child: Semantics(
                  label: '核桃，轻点互动，长按记一笔',
                  button: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: widget.onTap,
                      onLongPress: widget.onQuickEntry,
                      child: GestureDetector(
                        onPanStart: (_) => setState(() => drag = parked),
                        onPanUpdate: (event) => setState(() {
                          final next = drag! + event.delta;
                          drag = Offset(
                            next.dx.clamp(minX, maxX),
                            next.dy.clamp(top, maxY),
                          );
                        }),
                        onPanCancel: () => setState(() => drag = null),
                        onPanEnd: (_) {
                          final end = drag ?? parked;
                          setState(() => drag = null);
                          widget.onDock(
                            end.dx < (minX + maxX) / 2,
                            maxY == top
                                ? pet.height
                                : (end.dy - top) / (maxY - top),
                          );
                        },
                        child: AnimatedBuilder(
                          animation: motion,
                          builder: (context, _) {
                            final jump = hop.isAnimating
                                ? math.sin(math.pi * hop.value)
                                : 0.0;
                            final resting =
                                !reduced &&
                                !hop.isAnimating &&
                                drag == null &&
                                idle.isAnimating;
                            final phase = resting ? idle.value : 0.0;
                            final bob = math.sin(math.pi * phase) * 4;
                            return Transform.translate(
                              transformHitTests: false,
                              offset: Offset(
                                0,
                                reduced ? 0 : -jump * (evolved ? 10 : 5) - bob,
                              ),
                              child: Transform.rotate(
                                transformHitTests: false,
                                angle: drag == null || reduced ? 0 : .14,
                                child: WalnutArt(
                                  stage: pet.stage,
                                  happy: hop.isAnimating,
                                  blink: phase > .40 && phase < .51,
                                  sway: math.sin(2 * math.pi * phase) * .16,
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
    );
  }
}

class WalnutArt extends StatelessWidget {
  const WalnutArt({
    super.key,
    required this.stage,
    this.happy = false,
    this.flourish = 0,
    this.blink = false,
    this.sway = 0,
  });

  final WalnutStage stage;
  final bool happy;
  final double flourish;
  final bool blink;
  final double sway;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _WalnutPainter(stage, happy, flourish, blink, sway));
}

class _WalnutPainter extends CustomPainter {
  const _WalnutPainter(
    this.stage,
    this.happy,
    this.flourish,
    this.blink,
    this.sway,
  );
  final WalnutStage stage;
  final bool happy;
  final double flourish;
  final bool blink;
  final double sway;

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

    void face(double y, {double spacing = 6}) {
      final ink = Paint()
        ..color = const Color(0xff374638)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.3;
      for (final x in [24 - spacing, 24 + spacing]) {
        if (happy) {
          canvas.drawPath(
            Path()
              ..moveTo(x - 2, y + 1)
              ..quadraticBezierTo(x, y - 3, x + 2, y + 1),
            ink,
          );
        } else if (blink) {
          canvas.drawLine(Offset(x - 1.5, y), Offset(x + 1.5, y), ink);
        } else {
          oval(x, y, 2.5, 3.3, const Color(0xff374638));
        }
      }
      canvas.drawPath(
        Path()
          ..moveTo(22, y + 2)
          ..quadraticBezierTo(24, y + 5, 26, y + 2),
        ink,
      );
    }

    oval(24, 43, 30, 3, const Color(0x24894e35));
    if (stage == WalnutStage.seed) {
      canvas.translate(24, 26);
      canvas.rotate(sway * 2);
      canvas.translate(-24, -26);
      oval(24, 26, 34, 33, const Color(0xffa96943));
      oval(24, 24, 31, 28, const Color(0xffcb925c));
      canvas.drawPath(
        Path()
          ..moveTo(8, 28)
          ..quadraticBezierTo(23, 33, 40, 27),
        Paint()
          ..color = const Color(0xff845033)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
      face(22);
      canvas.restore();
      return;
    }
    if (stage == WalnutStage.sapling || stage == WalnutStage.tree) {
      final mature = stage == WalnutStage.tree;
      if (mature) {
        oval(24, 42, 37, 7, const Color(0xffb38358));
      } else {
        oval(24, 38, 30, 12, const Color(0xffae734c));
        oval(24, 35, 29, 6, const Color(0xffc98e5c));
      }
      canvas.drawPath(
        Path()
          ..moveTo(mature ? 17 : 20, 40)
          ..quadraticBezierTo(23, 27, 20, 15)
          ..lineTo(15, 10)
          ..lineTo(19, 8)
          ..lineTo(25, 18)
          ..lineTo(32, 10)
          ..lineTo(35, 14)
          ..quadraticBezierTo(25, 23, mature ? 31 : 27, 40)
          ..close(),
        fill..color = const Color(0xffa66e49),
      );
      if (mature) {
        oval(24 + sway * 5, 12, 28, 18, const Color(0xff719954));
        oval(12 + sway * 5, 19, 21, 15, const Color(0xff688e4b));
        oval(35 + sway * 5, 17, 22, 16, const Color(0xff588447));
        oval(13, 21, 5, 6, const Color(0xffd2945c));
        oval(35, 21, 5, 6, const Color(0xffd2945c));
      } else {
        leaf(20, 18, -.98 + sway, 17, const Color(0xff719954));
        leaf(25, 14, .18 + sway, 13, const Color(0xff82a65e));
        leaf(30, 20, .92 + sway, 17, const Color(0xff588447));
      }
      face(mature ? 33 : 29, spacing: mature ? 3.5 : 2.8);
      canvas.restore();
      return;
    }

    if (stage == WalnutStage.leaves) {
      leaf(24, 19, -.98 - flourish * .16 + sway, 18, const Color(0xff719954));
      leaf(24, 19, .76 + flourish * .16 + sway, 18, const Color(0xff588447));
    } else {
      canvas.save();
      canvas.translate(8, 18);
      canvas.rotate(-.24 + sway);
      canvas.translate(-8, -18);
      oval(24, 12, 35, 19, const Color(0xffaf744a));
      oval(24, 10, 31, 14, const Color(0xffcf985f));
      canvas.restore();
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
    if (stage == WalnutStage.leaves) {
      canvas.drawRRect(ticket, fill..color = const Color(0xffffeed0));
    }
    face(25);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WalnutPainter oldDelegate) =>
      stage != oldDelegate.stage ||
      happy != oldDelegate.happy ||
      flourish != oldDelegate.flourish ||
      blink != oldDelegate.blink ||
      sway != oldDelegate.sway;
}
