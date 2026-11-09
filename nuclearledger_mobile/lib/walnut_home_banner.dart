import 'package:flutter/material.dart';

import 'ledger_theme.dart';
import 'walnut_pet.dart';

class WalnutHomeBanner extends StatelessWidget {
  const WalnutHomeBanner({
    super.key,
    required this.pet,
    required this.onOpenOrchard,
    this.onOpenChat,
  });

  final WalnutProgress pet;
  final VoidCallback onOpenOrchard;
  final VoidCallback? onOpenChat;

  @override
  Widget build(BuildContext context) {
    final active = pet.orchard.active;
    final stage = pet.stage;
    final next = stage.next;
    final first = pet.orchard.trees.isEmpty;
    final title = active ? '核桃 · ${stage.label}' : '核桃果园';
    return Material(
      color: const Color(0xfff7e3bd),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xffddbc8c)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpenOrchard,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 64,
                      child: WalnutArt(
                        stage: active
                            ? stage
                            : first
                            ? WalnutStage.seed
                            : WalnutStage.tree,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: ledgerInk,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            active
                                ? '好感 ${pet.affection} · 成长 ${pet.growth}'
                                : first
                                ? '领取第一颗小核桃'
                                : '去树上领取小核桃',
                            style: const TextStyle(color: ledgerMuted),
                          ),
                          if (active && next != null) ...[
                            const SizedBox(height: 7),
                            LinearProgressIndicator(
                              value: pet.growth / next.threshold,
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(3),
                              color: ledgerGreen,
                              backgroundColor: const Color(0xffe6c896),
                              semanticsLabel: '核桃成长进度',
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '还差 ${next.threshold - pet.growth} 点${next.label}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: ledgerMuted),
                            ),
                          ] else if (active)
                            const Text(
                              '已长成大树，可以种进果园',
                              style: TextStyle(color: ledgerGreen),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.chevron_right_rounded, color: ledgerGreen),
                  ],
                ),
              ),
            ),
          ),
          if (onOpenChat != null)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: IconButton.filledTonal(
                tooltip: '和核桃聊天',
                onPressed: onOpenChat,
                icon: const Icon(Icons.chat_bubble_outline_rounded),
              ),
            ),
        ],
      ),
    );
  }
}
