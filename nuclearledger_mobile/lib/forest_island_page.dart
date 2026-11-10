import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'forest_island_state.dart';
import 'forest_island_map.dart';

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
                  '拖动地图探索松鼠岛，捏合放大，也可用地图下方的按钮找到各块用地。建造后，设施会出现在对应的位置。\n\n'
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
                      ForestIslandMap(island: island, motion: motion),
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
    final maxed = level >= facility.maxLevel;
    final cost = island.cost(facility);
    final icon = switch (facility) {
      IslandFacility.berry => Icons.local_florist,
      IslandFacility.nest => Icons.cottage_outlined,
      IslandFacility.pond => Icons.water,
      IslandFacility.mill => Icons.air,
      IslandFacility.storehouse => Icons.warehouse_outlined,
      IslandFacility.observatory => Icons.nights_stay_outlined,
    };
    final stage = island.stage(facility);
    final nextStage = switch (stage) {
      IslandBuildingStage.foundation => IslandBuildingStage.starter,
      IslandBuildingStage.starter => IslandBuildingStage.expanded,
      IslandBuildingStage.expanded => IslandBuildingStage.master,
      IslandBuildingStage.master => null,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: const Color(0xff42664c)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${facility.label}  Lv.$level/${facility.maxLevel}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(facility.description),
            if (nextStage != null)
              Text('Lv.${nextStage.minLevel} 进入「${nextStage.label}」阶段'),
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
