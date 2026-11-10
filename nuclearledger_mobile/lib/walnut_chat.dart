import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'backend.dart';
import 'ledger.dart';
import 'ledger_theme.dart';
import 'spending_analysis.dart';
import 'walnut_pet.dart';

typedef WalnutTurn = ({String role, String content});

Entry? decodeWalnutDraft(Object? raw) {
  if (raw == null) return null;
  if (raw is! Map<String, dynamic>) throw const FormatException('账单草稿格式不正确');
  final cents = raw['cents'];
  final category = raw['category'];
  final type = raw['type'];
  final note = raw['note'] ?? '';
  final day = raw['date'];
  final date = day is String ? DateTime.tryParse(day) : null;
  if (cents is! int ||
      cents <= 0 ||
      cents > 999999999999 ||
      category is! String ||
      category.trim().isEmpty ||
      category.runes.length > 50 ||
      (type != 'income' && type != 'expense') ||
      note is! String ||
      note.runes.length > 255 ||
      date == null ||
      date.year < 1000 ||
      dayLabel(date) != day) {
    throw const FormatException('账单草稿格式不正确');
  }
  return Entry(date, type == 'income', category.trim(), cents, note.trim());
}

List<Entry> decodeWalnutDrafts(Map<String, dynamic> body) {
  final batch = body['drafts'];
  if (batch is List && batch.isNotEmpty && batch.length <= 5) {
    return [
      for (final row in batch)
        decodeWalnutDraft(row) ?? (throw const FormatException('账单草稿格式不正确')),
    ];
  }
  final single = decodeWalnutDraft(body['draft']);
  return [?single];
}

String walnutReplyForLedger(String reply, {required bool hasDraft}) {
  if (hasDraft) return '我整理好了一笔草稿，请核对后保存。';
  final claimsSaved = RegExp(
    r'(?:已经|已|成功)(?:帮你|为你)?(?:添加|记下|记账|记录|保存|入账)'
    r'|(?:添加|记账|记录|保存|入账)(?:完成|成功|好[了啦])',
  );
  if (claimsSaved.hasMatch(reply)) {
    return '这条消息没有生成可保存的账单。请再发一次金额和用途，例如「午饭花了 18 元，帮我记一笔」。';
  }
  return reply;
}

class WalnutChat extends StatefulWidget {
  const WalnutChat({
    super.key,
    required this.stage,
    required this.readEntries,
    this.backend,
    this.onReviewDraft,
  });
  final WalnutStage stage;
  final Future<List<Entry>> Function() readEntries;
  final LedgerBackend? backend;
  final Future<bool> Function(Entry)? onReviewDraft;

  @override
  State<WalnutChat> createState() => _WalnutChatState();
}

class _WalnutChatState extends State<WalnutChat> {
  static const endpoint = String.fromEnvironment(
    'WALNUT_AI_URL',
    defaultValue: 'https://www.cshyt.com/ai/walnut/chat',
  );
  final controller = TextEditingController();
  final client = http.Client();
  final turns = <({WalnutTurn message, List<Entry> drafts, String? summary})>[];
  bool sending = false;
  bool reviewing = false;
  final savedDrafts = <Entry>{};

  Future<void> review(Entry draft) async {
    final callback = widget.onReviewDraft;
    if (callback == null || reviewing || savedDrafts.contains(draft)) return;
    setState(() => reviewing = true);
    try {
      final saved = await callback(draft);
      if (mounted && saved) setState(() => savedDrafts.add(draft));
    } finally {
      if (mounted) setState(() => reviewing = false);
    }
  }

  String? error;
  String? historyError;
  bool loadingHistory = false;
  bool moreHistory = true;
  int? before;

  @override
  void initState() {
    super.initState();
    if (widget.backend != null) loadHistory();
  }

  Future<void> loadHistory() async {
    final api = widget.backend;
    if (api == null || loadingHistory || !moreHistory || sending) return;
    setState(() {
      loadingHistory = true;
      historyError = null;
    });
    try {
      final page = await api.walnutHistory(before: before);
      if (!mounted) return;
      setState(() {
        turns.insertAll(0, [
          for (final row in page.reversed) ...[
            (
              message: (role: 'user', content: row.question),
              drafts: const [],
              summary: null,
            ),
            (
              message: (role: 'assistant', content: row.reply),
              drafts: const [],
              summary: row.summary,
            ),
          ],
        ]);
        if (page.isNotEmpty) before = page.last.id;
        moreHistory = page.length == 50;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          historyError = e is ApiError && e.expired ? e.message : '聊天记录加载失败';
        });
      }
    } finally {
      if (mounted) setState(() => loadingHistory = false);
    }
  }

  Future<void> persist(String question, String reply, String? summary) async {
    try {
      await widget.backend?.saveWalnutExchange(question, reply, summary);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is ApiError && e.expired
              ? '登录已失效，本轮对话未同步'
              : '本轮对话未确认同步，请在重新进入聊天后核对';
        });
      }
    }
  }

  @override
  void dispose() {
    client.close();
    controller.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (sending || loadingHistory || text.isEmpty) return;
    final previousQuestions = turns.reversed
        .where((turn) => turn.message.role == 'user')
        .map((turn) => turn.message.content)
        .where((question) => !isLedgerFollowUp(question));
    final previous = previousQuestions.firstOrNull;
    final followUp = isLedgerFollowUp(text) && previous != null;
    final query = followUp ? previous : text;
    final now = DateTime.now();
    final budget = explicitMonthlyBudget(text);
    final budgetFollowUp =
        budget != null &&
        previous != null &&
        wantsRemainingDailyBudget(previous);
    final dailyBudget = wantsRemainingDailyBudget(query) || budgetFollowUp;
    final analyze = dailyBudget || wantsSpendingAnalysis(query);
    final period = analyze
        ? spendingPeriod(dailyBudget ? '本月' : query, now)
        : null;
    // Draft and report exchanges stay in the visible transcript, but are
    // not examples for extracting another transaction from a new message.
    bool ledgerResult(int index) =>
        turns[index].drafts.isNotEmpty || turns[index].summary != null;
    final history = [
      for (var i = 0; i < turns.length; i++)
        if (!ledgerResult(i) &&
            !(turns[i].message.role == 'user' &&
                i + 1 < turns.length &&
                turns[i + 1].message.role == 'assistant' &&
                ledgerResult(i + 1)))
          turns[i],
    ].reversed.take(8).toList().reversed;
    setState(() {
      sending = true;
      error = null;
      turns.add((
        message: (role: 'user', content: text),
        drafts: const [],
        summary: null,
      ));
      controller.clear();
    });
    try {
      SpendingAnalysis? report;
      if (period != null) {
        final List<Entry> latest;
        try {
          latest = await widget.readEntries();
        } catch (_) {
          throw const FormatException('暂时无法读取本机账本，请重试');
        }
        if (!mounted) return;
        report = SpendingAnalysis(period, latest);
      }
      if (dailyBudget && report != null) {
        final reply = remainingDailyBudgetReply(now, report.totalCents, budget);
        setState(
          () => turns.add((
            message: (role: 'assistant', content: reply),
            drafts: const [],
            summary: null,
          )),
        );
        await persist(text, reply, null);
        return;
      }
      if (analyze && (report == null || report.totalCents == 0)) {
        final reply = report == null
            ? '这个时间范围暂不支持。可以试试「分析上个月支出」或「分析2026年10月消费」。'
            : '${report.label}在本机账本没有支出记录，暂时算不了占比。';
        setState(
          () => turns.add((
            message: (role: 'assistant', content: reply),
            drafts: const [],
            summary: null,
          )),
        );
        await persist(text, reply, null);
        return;
      }
      final response = await client
          .post(
            Uri.parse(endpoint),
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode({
              'message': report == null ? text : query,
              'multiple_drafts': true,
              if (report != null) 'analysis': report.toJson(),
              'history': [
                for (final turn in report == null ? history : <Never>[])
                  {'role': turn.message.role, 'content': turn.message.content},
              ],
            }),
          )
          .timeout(const Duration(seconds: 25));
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw FormatException(
          body['detail'] is String ? body['detail'] as String : '核桃暂时无法回复',
        );
      }
      final modelReply = body['reply'] as String;
      if (report != null && body['analyzed'] != true) {
        throw const FormatException('AI 服务还不能分析消费');
      }
      final drafts = report == null ? decodeWalnutDrafts(body) : <Entry>[];
      final reply = drafts.length > 1
          ? '整理了 ${drafts.length} 笔账单草稿，请逐笔核对后保存。'
          : report == null
          ? walnutReplyForLedger(modelReply, hasDraft: drafts.isNotEmpty)
          : modelReply;
      if (!mounted) return;
      setState(
        () => turns.add((
          message: (role: 'assistant', content: reply),
          drafts: drafts,
          summary: report?.display,
        )),
      );
      final archivedSummary =
          report?.display ??
          (drafts.isEmpty
              ? null
              : [
                  '当时识别的草稿：',
                  for (final draft in drafts)
                    '${draft.income ? '收入' : '支出'} ${money(draft.cents)} · ${draft.category} · ${dayLabel(draft.date)}',
                ].join('\n'));
      await persist(text, reply, archivedSummary);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        turns.removeLast();
        if (controller.text.isEmpty) controller.text = text;
        error = e is FormatException && e.source == null
            ? e.message
            : '没能连上核桃，请重试';
      });
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !sending && !reviewing,
    child: Scaffold(
      appBar: AppBar(title: const Text('和核桃聊天')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (sending)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            '核桃正在想…',
                            style: TextStyle(color: ledgerMuted),
                          ),
                        ),
                      for (final turn in turns.reversed)
                        _bubble(
                          turn.message.content,
                          user: turn.message.role == 'user',
                          drafts: turn.drafts,
                          summary: turn.summary,
                        ),
                      if (loadingHistory)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('正在加载聊天记录…'),
                          ),
                        )
                      else if (widget.backend != null && moreHistory)
                        TextButton(
                          onPressed: sending ? null : loadHistory,
                          child: Text(historyError ?? '加载更早的对话'),
                        ),
                      _bubble('你好呀，我是核桃！可以说「午饭花了 18 元」记账，也可以问「帮我分析这个月的消费」。'),
                    ],
                  ),
                ),
                if (error case final message?)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    widget.backend == null
                        ? '未登录，聊天不会保存。消息和消费汇总会发给 AI 服务。'
                        : '对话保存到当前账号。消息和消费汇总会发给 AI 服务。',
                    style: const TextStyle(color: ledgerMuted, fontSize: 12),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          maxLength: 300,
                          decoration: const InputDecoration(
                            hintText: '发消息给核桃',
                            counterText: '',
                          ),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => send(),
                        ),
                      ),
                      IconButton(
                        tooltip: '发送消息',
                        onPressed: sending || loadingHistory ? null : send,
                        icon: const Icon(
                          Icons.send_rounded,
                          color: ledgerGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _bubble(
    String text, {
    bool user = false,
    List<Entry> drafts = const [],
    String? summary,
  }) => Align(
    alignment: user ? Alignment.centerRight : Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!user)
            SizedBox.square(
              dimension: 36,
              child: WalnutArt(stage: widget.stage),
            ),
          if (!user) const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: user ? const Color(0xffe1e8d4) : const Color(0xfff7e3bd),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (summary != null) ...[Text(summary), const Divider()],
                  Text(text),
                  for (final draft in drafts) ...[
                    const Divider(),
                    Text(savedDrafts.contains(draft) ? '已保存到账本' : '账单草稿 · 未保存'),
                    Text(
                      '${draft.income ? '收入' : '支出'} ${money(draft.cents)} · ${draft.category}',
                    ),
                    Text(dayLabel(draft.date)),
                    if (draft.note.isNotEmpty) Text(draft.note),
                    if (!savedDrafts.contains(draft))
                      TextButton(
                        onPressed:
                            sending || reviewing || savedDrafts.contains(draft)
                            ? null
                            : () => review(draft),
                        child: const Text('核对账单'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
