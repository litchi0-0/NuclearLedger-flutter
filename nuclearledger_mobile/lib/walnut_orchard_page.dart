import 'package:flutter/material.dart';

import 'walnut_orchard_state.dart';
import 'walnut_pet.dart';

class WalnutOrchardPage extends StatelessWidget {
  const WalnutOrchardPage({super.key, required this.pet});
  static const routeName = 'walnut-orchard';
  final WalnutProgress pet;

  Future<void> save(
    BuildContext context,
    Future<bool> Function() action,
    String message,
  ) async {
    try {
      if (await action() && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('果园进度未保存，请再试一次')));
      }
    }
  }

  Future<void> plant(BuildContext context, int plot) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('种下大树'),
        content: Text('把这只核桃种到第 ${plot + 1} 块地。它会留在果园，并马上结出一颗新的小核桃。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('确认种下'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await save(context, () => pet.plant(plot), '种下了一棵核桃树');
    }
  }

  Future<void> inspect(BuildContext context, WalnutTree tree) async {
    final remaining = pet.untilFruit(tree);
    final canClaim = !pet.orchard.active && remaining == 0;
    final date = MaterialLocalizations.of(context)
        .formatCompactDate(tree.planted);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('核桃树 ${tree.plot + 1}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox.square(
              dimension: 88,
              child: WalnutArt(stage: WalnutStage.tree),
            ),
            Text('种于 $date'),
            const SizedBox(height: 8),
            Text(
              remaining > 0
                  ? '再记 $remaining 笔就会结出新核桃'
                  : canClaim
                  ? '树上有一颗小核桃，可以带它回账本。'
                  : '小核桃已成熟，种下当前桌宠后再来领。',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('关闭'),
          ),
          if (canClaim)
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('领取小核桃'),
            ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await save(context, () => pet.claimFruit(tree.plot), '领到了一颗小核桃');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pet,
    builder: (context, _) {
      final orchard = pet.orchard;
      final trees = {for (final tree in orchard.trees) tree.plot: tree};
      final planting = orchard.active && pet.stage == WalnutStage.tree;
      final stage = pet.stage;
      final next = stage.next;
      const forest = Color(0xff345842);
      return Scaffold(
        backgroundColor: const Color(0xffe9f0dc),
        appBar: AppBar(
          title: const Text('核桃果园'),
          backgroundColor: const Color(0xffe9f0dc),
        ),
        body: CustomPaint(
          painter: const _OrchardHills(),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                      sliver: SliverToBoxAdapter(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xfffff8e9),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xffdce4c9)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    SizedBox.square(
                                      dimension: 64,
                                      child: WalnutArt(
                                        stage: orchard.active
                                            ? stage
                                            : WalnutStage.seed,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            orchard.active
                                                ? '当前核桃 · ${stage.label}'
                                                : '悬浮位空着',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  color: forest,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            orchard.active
                                                ? '成长值 ${pet.growth} · 好感度 ${pet.affection}'
                                                : orchard.trees.isEmpty
                                                ? '先领一颗小核桃，养大后种进果园。'
                                                : '看看树上有没有可领取的小核桃。',
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (orchard.active && next != null) ...[
                                  const SizedBox(height: 10),
                                  LinearProgressIndicator(
                                    value: pet.growth / next.threshold,
                                    color: forest,
                                    semanticsLabel: '成长进度',
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '还差 ${next.threshold - pet.growth} 点就能${next.label}',
                                  ),
                                ],
                                if (!orchard.active && orchard.trees.isEmpty)
                                  FilledButton(
                                    onPressed: pet.savingOrchard
                                        ? null
                                        : () => save(
                                            context,
                                            pet.claimFirst,
                                            '领到了第一颗小核桃',
                                          ),
                                    child: const Text('领取第一颗核桃'),
                                  ),
                                if (planting) const Text('选一块空地，把大树种下。'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          '果园 · 已种 ${trees.length} 棵',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: forest,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      sliver: SliverGrid.builder(
                        itemCount: orchard.plotCount,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              mainAxisExtent: 128,
                            ),
                        itemBuilder: (context, index) {
                          final tree = trees[index];
                          final label = tree == null
                              ? '空地 ${index + 1}'
                              : '核桃树 ${index + 1}';
                          final fruit = tree != null && pet.hasFruit(tree);
                          final action = pet.savingOrchard
                              ? null
                              : tree != null
                              ? () => inspect(context, tree)
                              : planting
                              ? () => plant(context, index)
                              : null;
                          return Material(
                            color: const Color(0xfff5f3e4),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: action,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (tree == null)
                                    Container(
                                      width: 52,
                                      height: 42,
                                      alignment: Alignment.center,
                                      decoration: const BoxDecoration(
                                        color: Color(0xffd5b28a),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        planting
                                            ? Icons.add
                                            : Icons.spa_outlined,
                                        size: 18,
                                        color: const Color(0xff72563f),
                                      ),
                                    )
                                  else
                                    Stack(
                                      children: [
                                        const SizedBox.square(
                                          dimension: 58,
                                          child: WalnutArt(
                                            stage: WalnutStage.tree,
                                          ),
                                        ),
                                        if (fruit)
                                          const Positioned(
                                            right: 0,
                                            top: 0,
                                            child: SizedBox.square(
                                              dimension: 23,
                                              child: WalnutArt(
                                                stage: WalnutStage.seed,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  const SizedBox(height: 4),
                                  Text(
                                    label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (tree != null)
                                    Text(
                                      fruit ? '有果实' : '结果中',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: forest,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _OrchardHills extends CustomPainter {
  const _OrchardHills();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint();
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .23)
        ..quadraticBezierTo(w * .24, h * .08, w * .58, h * .24)
        ..quadraticBezierTo(w * .8, h * .13, w, h * .22)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = const Color(0xffd7e6bf),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .5)
        ..quadraticBezierTo(w * .46, h * .36, w, h * .48)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = const Color(0xffc7dcaa),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * .83)
        ..quadraticBezierTo(w * .55, h * .69, w, h * .86)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint..color = const Color(0xffbbd39a),
    );
  }

  @override
  bool shouldRepaint(_OrchardHills oldDelegate) => false;
}
