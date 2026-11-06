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

  String get assetPath => 'assets/walnut/$name.png';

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
                            final sway = math.sin(2 * math.pi * phase);
                            return Transform.translate(
                              transformHitTests: false,
                              offset: Offset(
                                0,
                                reduced ? 0 : -jump * (evolved ? 10 : 5) - bob,
                              ),
                              child: Transform.rotate(
                                transformHitTests: false,
                                angle: reduced
                                    ? 0
                                    : drag != null
                                    ? .14
                                    : sway * .07,
                                child: Transform.scale(
                                  transformHitTests: false,
                                  scale: reduced
                                      ? 1
                                      : 1 + jump * (evolved ? .10 : .06),
                                  child: WalnutArt(stage: pet.stage),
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
  const WalnutArt({super.key, required this.stage});

  final WalnutStage stage;

  @override
  Widget build(BuildContext context) => Image.asset(
    stage.assetPath,
    fit: BoxFit.contain,
    alignment: Alignment.bottomCenter,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}
