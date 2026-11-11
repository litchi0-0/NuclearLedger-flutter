import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'forest_island_state.dart';
import 'forest_island_map.dart';
import 'forest_island_pixel_panel.dart';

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
  final rotateOnMobile =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (rotateOnMobile) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
    }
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
    if (rotateOnMobile) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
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
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Scaffold(
      backgroundColor: const Color(0xffedf3e9),
      endDrawer: island == null
          ? null
          : Drawer(
              child: SafeArea(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('建造与升级'),
                      subtitle: Text(
                        '${island.coins} 金币 · 每分钟 +${island.rate}',
                      ),
                      trailing: Builder(
                        builder: (context) => IconButton(
                          tooltip: '关闭建造面板',
                          onPressed: Scaffold.of(context).closeEndDrawer,
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          if (error != null)
                            TextButton(
                              onPressed: game.busy ? null : () => save(),
                              child: Text(error!),
                            ),
                          for (final facility in IslandFacility.values)
                            _facilityTile(island, facility),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: island == null
          ? SafeArea(
              child: Column(
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(),
                  ),
                  Expanded(
                    child: Center(
                      child: error == null
                          ? const CircularProgressIndicator()
                          : TextButton(
                              onPressed: load,
                              child: Text('$error · 重试'),
                            ),
                    ),
                  ),
                ],
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                ForestIslandMap(
                  island: island,
                  motion: motion,
                  busy: game.busy,
                  onUpgrade: (facility) => save(facility),
                  onDetails: (facility) => showDetails(island, facility),
                  onGarden: showGarden,
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: SafeArea(
                    bottom: false,
                    minimum: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        hud(const BackButton()),
                        const SizedBox(width: 6),
                        Flexible(
                          child: hud(
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              child: Text(
                                '松鼠岛 · ${IslandFacility.values.where((facility) => island.level(facility) > 0).length}/${IslandFacility.values.length}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        hud(
                          IconButton(
                            tooltip: '小岛玩法',
                            icon: const Icon(Icons.info_outline),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('慢慢来，小岛一直在'),
                                content: const Text(
                                  '用地图右下角的按钮缩放、返回全岛总览或定位设施。放大后可拖动探索。点「建造」打开设施面板。\n\n'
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
                        ),
                        if (wide) ...[const Spacer(), wallet(island)],
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!wide) wallet(island),
                        if (game.welcomeCoins > 0 || error != null)
                          hud(
                            IconButton(
                              tooltip: error ?? '离线收益 +${game.welcomeCoins} 金币',
                              icon: Icon(
                                error == null
                                    ? Icons.inbox_outlined
                                    : Icons.refresh,
                              ),
                              onPressed: error != null
                                  ? () => save()
                                  : () {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '离线收益 +${game.welcomeCoins} 金币，已到账',
                                          ),
                                        ),
                                      );
                                    },
                            ),
                          ),
                        Builder(
                          builder: (context) => FilledButton.icon(
                            style: FilledButton.styleFrom(
                              foregroundColor: const Color(0xff493419),
                              backgroundColor: const Color(0xffffc86f),
                              shape: islandPixelShape,
                            ),
                            onPressed: Scaffold.of(context).openEndDrawer,
                            icon: const Icon(Icons.construction),
                            label: const Text('建造'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget wallet(ForestIsland island) => hud(
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${island.coins} 金币',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          Text('每分钟 +${island.rate}'),
        ],
      ),
    ),
  );

  Widget hud(Widget child) => IslandPixelPanel(child: child);

  Future<void> showGarden() async {
    String? gardenError;
    await showDialog<void>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, updateDialog) => ListenableBuilder(
          listenable: game,
          builder: (context, _) {
            final island = game.island!;
            final now = DateTime.now();
            return Dialog(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 560,
                  maxHeight: MediaQuery.sizeOf(context).height * .85,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(child: Text('胡萝卜菜园')),
                          IconButton(
                            tooltip: '关闭菜园',
                            onPressed: () => Navigator.pop(dialog),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Text('${island.coins} 金币 · 播种 2 金币，10 分钟成熟，收获 8 金币'),
                      const Text('成熟后会一直保留，不需要浇水。'),
                      if (gardenError != null) Text(gardenError!),
                      const SizedBox(height: 8),
                      Flexible(
                        child: GridView.builder(
                          shrinkWrap: true,
                          itemCount: ForestIsland.carrotBeds,
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 140,
                                mainAxisExtent: 140,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                              ),
                          itemBuilder: (context, bed) {
                            final planted = island.plantedAt(bed);
                            final ready = island.carrotReady(bed, now);
                            final canAct =
                                ready ||
                                (planted == null &&
                                    island.coins >= ForestIsland.seedCost);
                            return OutlinedButton(
                              key: ValueKey('carrot-bed-$bed'),
                              onPressed: game.busy || !canAct
                                  ? null
                                  : () async {
                                      try {
                                        await game.tendCarrot(bed);
                                        if (dialog.mounted) {
                                          updateDialog(
                                            () => gardenError = null,
                                          );
                                        }
                                      } catch (_) {
                                        if (dialog.mounted) {
                                          updateDialog(
                                            () => gardenError = '菜园未保存，请再试一次',
                                          );
                                        }
                                      }
                                    },
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    ready
                                        ? Icons.agriculture
                                        : planted == null
                                        ? Icons.add
                                        : Icons.grass,
                                  ),
                                  Text('菜地 ${bed + 1}'),
                                  Text(
                                    ready
                                        ? '收获 +8'
                                        : planted == null
                                        ? '播种 -2'
                                        : '生长中',
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void showDetails(ForestIsland island, IslandFacility facility) {
    if (facility == IslandFacility.berry) {
      showGarden();
      return;
    }
    final level = island.level(facility);
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(facility.label),
        scrollable: true,
        content: Text(
          '${facility.description}\n'
          'Lv.$level/${facility.maxLevel} · ${island.stage(facility).label}\n'
          '当前贡献：每分钟 +${level * facility.bonus} 金币\n'
          '${level == facility.maxLevel ? '已满级' : '下级：每分钟再 +${facility.bonus} 金币，需 ${island.cost(facility)} 金币'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('关闭'),
          ),
        ],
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
            if (facility == IslandFacility.berry && level > 0)
              TextButton.icon(
                onPressed: showGarden,
                icon: const Icon(Icons.grass),
                label: const Text('种胡萝卜'),
              ),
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
