import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'forest_island_state.dart';

class ForestIslandPage extends StatefulWidget {
  const ForestIslandPage({super.key});

  @override
  State<ForestIslandPage> createState() => _ForestIslandPageState();
}

class _ForestIslandPageState extends State<ForestIslandPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final game = ForestIslandStore(SharedPreferencesAsync());
  late final AnimationController motion;
  Timer? timer;
  String? error;
  int seconds = 0;
  bool active = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game.addListener(refresh);
    motion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 36),
    );
    load();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!active) return;
      if (++seconds % 30 == 0) save();
      refresh();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || !active) {
      motion.stop();
    } else {
      motion.repeat();
    }
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      await game.load();
    } catch (_) {
      if (mounted) setState(() => error = '小岛存档未能读取，请重试');
    }
  }

  Future<void> save([IslandFacility? facility]) async {
    try {
      final changed = facility == null
          ? await game.checkpoint()
          : await game.buy(facility);
      if (changed && mounted) {
        setState(() => error = null);
        if (facility != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${facility.label}升级了，小松鼠有了新去处')),
          );
        }
      }
    } catch (_) {
      if (mounted) setState(() => error = '进度未保存，请点击重试');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (active && !MediaQuery.disableAnimationsOf(context)) {
      motion.repeat();
    } else {
      motion.stop();
    }
    save();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    game.removeListener(refresh);
    unawaited(game.checkpoint().catchError((_) => false));
    game.dispose();
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final island = game.island?.settle(DateTime.now());
    return Scaffold(
      backgroundColor: const Color(0xffedf3e9),
      appBar: AppBar(
        backgroundColor: const Color(0xffedf3e9),
        title: const Text('森林小岛'),
        actions: [
          IconButton(
            tooltip: '小岛玩法',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('慢慢来，小岛一直在'),
                content: const Text(
                  '小松鼠会自己散步、采果和休息。所有活动都按相同产速赚取金币，休息也有收益。\n\n'
                  '初始每分钟 1 金币，设施升级可永久提速。离开后最多累计 8 小时，回来自动存入。\n\n'
                  '金币只是游戏道具，不会进入收支统计。无需喂食，没有惩罚。小岛进度保存在当前设备，不随账号同步。',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('知道了'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: island == null
            ? Center(
                child: error == null
                    ? const CircularProgressIndicator()
                    : TextButton(onPressed: load, child: Text('$error · 重试')),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                    children: [
                      Text(
                        '把日子记好，也让生活慢慢长大。',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${island.coins} 金币',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Color(0xff315743),
                            ),
                          ),
                          Text('每分钟 +${island.rate}'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AnimatedBuilder(
                        animation: motion,
                        builder: (context, _) {
                          final activity = (motion.value * 6).floor() % 3;
                          final labels = ['在林间散步', '在收集小果子', '正在安心打盹'];
                          return Column(
                            children: [
                              Semantics(
                                label: '森林小岛，小松鼠${labels[activity]}',
                                image: true,
                                child: AspectRatio(
                                  aspectRatio: 368 / 288,
                                  child: RepaintBoundary(
                                    child: CustomPaint(
                                      painter: _IslandPainter(
                                        phase: motion.value,
                                        levels: island.levels,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                '小松鼠${labels[activity]}',
                                style: const TextStyle(
                                  color: Color(0xff315743),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      if (game.welcomeCoins > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            '欢迎回来！小松鼠攒下的 ${game.welcomeCoins} 金币已存入。',
                          ),
                        ),
                      if (error != null)
                        TextButton(
                          onPressed: game.busy ? null : () => save(),
                          child: Text(error!),
                        ),
                      Text(
                        '给它添一点喜欢的东西',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text('每次升级都会增加产速，不需要每天来照顾。'),
                      const SizedBox(height: 12),
                      for (final facility in IslandFacility.values)
                        _facilityTile(island, facility),
                      const SizedBox(height: 12),
                      const Text(
                        '金币只在小岛使用 · 离线收益上限 8 小时',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _facilityTile(ForestIsland island, IslandFacility facility) {
    final level = island.level(facility);
    final maxed = level >= 20;
    final cost = island.cost(facility);
    final icons = [Icons.local_florist, Icons.cottage_outlined, Icons.water];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icons[facility.index], color: const Color(0xff42664c)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${facility.label}  Lv.$level',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(facility.description),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('升级后每分钟 +${facility.bonus}'),
                FilledButton(
                  onPressed: game.busy || maxed || island.coins < cost
                      ? null
                      : () => save(facility),
                  child: Text(
                    maxed ? '已满级' : '${level == 0 ? "建造" : "升级"} · $cost 金币',
                  ),
                ),
                if (!maxed && island.coins < cost)
                  Text('还差 ${cost - island.coins} 金币'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _IslandPainter extends CustomPainter {
  const _IslandPainter({required this.phase, required this.levels});
  final double phase;
  final List<int> levels;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 368, size.height / 288);
    canvas.translate(-16, -32);
    final brush = Paint()..isAntiAlias = true;
    void oval(double x, double y, double w, double h, int color) {
      canvas.drawOval(Rect.fromLTWH(x, y, w, h), brush..color = Color(color));
    }

    void wash(Path path, Color light, Color dark) {
      final bounds = path.getBounds();
      canvas.drawPath(
        path,
        brush
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, dark],
          ).createShader(bounds),
      );
      brush.shader = null;
    }

    void stroke(Path path, int color, double width) {
      canvas.drawPath(
        path,
        brush
          ..color = Color(color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
      brush.style = PaintingStyle.fill;
    }

    void tree(double x, double y, double scale) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale);
      oval(-24, 36, 59, 15, 0x28526e40);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-5, -12, 10, 60),
          const Radius.circular(4),
        ),
        brush..color = const Color(0xff947255),
      );
      stroke(
        Path()
          ..moveTo(-2, 43)
          ..quadraticBezierTo(2, 33, -1, 20),
        0xffc2a67a,
        1.5,
      );
      final crown = Path()
        ..moveTo(-5, -58)
        ..cubicTo(10, -65, 23, -50, 24, -40)
        ..cubicTo(44, -29, 37, -5, 30, 1)
        ..cubicTo(28, 21, 9, 27, -4, 21)
        ..cubicTo(-25, 25, -40, 8, -32, -8)
        ..cubicTo(-42, -28, -26, -42, -20, -42)
        ..quadraticBezierTo(-19, -55, -5, -58)
        ..close();
      wash(crown, const Color(0xffa8bb73), const Color(0xff37664e));
      for (var leaf = 0; leaf < 10; leaf++) {
        final dx = -21.0 + leaf * 17 % 43;
        final dy = -44.0 + leaf * 13 % 52;
        oval(dx, dy, 7, 3, leaf.isEven ? 0x55ecedb1 : 0x33517845);
      }
      canvas.restore();
    }

    oval(23, 264, 354, 48, 0xffd7e5dc);
    final earth = Path()
      ..moveTo(35, 199)
      ..quadraticBezierTo(200, 120, 365, 199)
      ..lineTo(316, 278)
      ..quadraticBezierTo(200, 337, 84, 278)
      ..close();
    wash(earth, const Color(0xffdec097), const Color(0xff947657));
    canvas.save();
    canvas.clipPath(earth);
    for (var layer = 0; layer < 4; layer++) {
      final depth = 249.0 + layer * 12;
      stroke(
        Path()
          ..moveTo(43, depth)
          ..cubicTo(123, depth + 38, 238, depth + 29, 345, depth - 7),
        layer.isEven ? 0x55735643 : 0x66ebcda0,
        2.5,
      );
    }
    canvas.restore();
    oval(29, 114, 342, 166, 0xff719a65);
    oval(29, 102, 342, 160, 0xffbed29a);
    wash(
      Path()..addOval(const Rect.fromLTWH(39, 106, 322, 146)),
      const Color(0xffe6ebba),
      const Color(0xffa5bd80),
    );
    canvas.drawPath(
      Path()
        ..moveTo(123, 218)
        ..quadraticBezierTo(236, 223, 268, 164),
      brush
        ..color = const Color(0xffeadab0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round,
    );
    brush.style = PaintingStyle.fill;
    tree(88, 122, 1.05);
    tree(143, 102, .85);
    tree(305, 126, .95);
    tree(338, 165, .65);
    if (levels[1] > 0) {
      oval(174, 87, 73, 83, 0xffa67b55);
      oval(194, 116, 32, 47, 0xff654b3d);
      canvas.drawPath(
        Path()
          ..moveTo(160, 108)
          ..lineTo(208, 68)
          ..lineTo(258, 108)
          ..close(),
        brush..color = const Color(0xff567a51),
      );
      oval(228, 115, 10, 12, 0xffffdf8d);
    }
    if (levels[2] > 0) {
      oval(250, 190, 76, 40, 0xff8ab9b5);
      oval(258, 193, 60, 25, 0xffafd5cb);
      oval(282, 198, 15, 4, 0xffe8f2df);
    }
    if (levels[0] > 0) {
      for (var index = 0; index < 3; index++) {
        final x = 80.0 + index * 24;
        oval(x, 192, 33, 29, 0xff668957);
        oval(x + 9, 196, 7, 7, 0xffbf7869);
        oval(x + 20, 203, 6, 6, 0xffbf7869);
      }
    }
    for (var index = 0; index < 24; index++) {
      final x = 52.0 + (index * 47 % 294);
      final y = 153.0 + (index * 23 % 93);
      if (math.pow((x - 200) / 151, 2) + math.pow((y - 177) / 67, 2) > 1) {
        continue;
      }
      stroke(
        Path()
          ..moveTo(x - 3, y - 5)
          ..quadraticBezierTo(x, y - 4, x, y)
          ..quadraticBezierTo(x + 1, y - 5, x + 4, y - 7),
        0xff779b62,
        1.1,
      );
      if (index % 3 == 0) {
        oval(x + 2, y - 9, 4, 4, 0xfffff2c8);
        oval(x + 3, y - 8, 2, 2, 0xffd79d54);
      }
    }
    final activity = (phase * 6).floor() % 3;
    final travel = math.sin(phase * math.pi * 2);
    final x = activity == 2 ? 213.0 : 190 + travel * 45;
    final y = activity == 2 ? 174.0 : 201 + math.sin(phase * math.pi * 24) * 2;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(1.2);
    if (travel < 0 && activity != 2) canvas.scale(-1, 1);
    oval(-25, 19, 55, 12, 0xffadc28e);
    oval(-36, -26, 32, 48, 0xffaa704c);
    oval(-32, -22, 24, 32, 0xffc08a5c);
    stroke(
      Path()
        ..moveTo(-29, -16)
        ..quadraticBezierTo(-39, -1, -23, 12),
      0xffdeb081,
      2,
    );
    stroke(
      Path()
        ..moveTo(-24, -18)
        ..quadraticBezierTo(-31, -7, -21, 3),
      0xffd5a273,
      1,
    );
    oval(-18, -7, 39, 36, 0xffba8157);
    oval(-5, 1, 20, 25, 0xffeed3a1);
    oval(-6, -32, 12, 20, 0xffac734f);
    oval(12, -31, 12, 20, 0xffac734f);
    oval(-3, -29, 6, 13, 0xffe7b493);
    oval(15, -28, 6, 12, 0xffe7b493);
    oval(-10, -24, 39, 33, 0xffc59161);
    oval(13, -10, 21, 16, 0xfff0d5a8);
    oval(28, -8, 5, 5, 0xff523e31);
    stroke(
      Path()
        ..moveTo(26, -3)
        ..quadraticBezierTo(24, 2, 20, 0),
      0xff876149,
      1,
    );
    if (activity == 2) {
      canvas.drawLine(
        const Offset(12, -12),
        const Offset(18, -12),
        brush
          ..color = const Color(0xff523e31)
          ..strokeWidth = 2,
      );
    } else {
      oval(15, -16, 4, 5, 0xff523e31);
      oval(16, -16, 1.5, 1.5, 0xffffffff);
    }
    oval(10, -5, 7, 4, 0xffd9977b);
    oval(-11, 23, 16, 8, 0xff9e6848);
    oval(10, 23, 16, 8, 0xff9e6848);
    if (activity == 1) {
      oval(18, 5, 11, 14, 0xffa47745);
      oval(21, 3, 6, 5, 0xff678650);
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IslandPainter oldDelegate) =>
      phase != oldDelegate.phase || levels != oldDelegate.levels;
}
