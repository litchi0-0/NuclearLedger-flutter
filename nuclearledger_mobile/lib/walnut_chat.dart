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
  });
  final WalnutStage stage;
  final Future<List<Entry>> Function() readEntries;
  final LedgerBackend? backend;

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
  final turns = <({WalnutTurn message, Entry? draft, String? summary})>[];
  bool sending = false;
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
              draft: null,
              summary: null,
            ),
            (
              message: (role: 'assistant', content: row.reply),
              draft: null,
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
    final analyze = wantsSpendingAnalysis(text);
    final period = analyze ? spendingPeriod(text, DateTime.now()) : null;
    final history = turns
        .where((turn) => turn.summary == null)
        .toList()
        .reversed
        .take(8)
        .toList()
        .reversed;
    setState(() {
      sending = true;
      error = null;
      turns.add((
        message: (role: 'user', content: text),
        draft: null,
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
      if (analyze && (report == null || report.totalCents == 0)) {
        final reply = report == null
            ? '这个时间范围暂不支持。可以试试「分析上个月支出」或「分析2026年10月消费」。'
            : '${report.label}在本机账本没有支出记录，暂时算不了占比。';
        setState(
          () => turns.add((
            message: (role: 'assistant', content: reply),
            draft: null,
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
              'message': text,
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
      final draft = report == null ? decodeWalnutDraft(body['draft']) : null;
      final reply = report == null
          ? walnutReplyForLedger(modelReply, hasDraft: draft != null)
          : modelReply;
      if (!mounted) return;
      setState(
        () => turns.add((
          message: (role: 'assistant', content: reply),
          draft: draft,
          summary: report?.display,
        )),
      );
      final archivedSummary =
          report?.display ??
          (draft == null
              ? null
              : '当时识别的草稿：${draft.income ? '收入' : '支出'} ${money(draft.cents)} · ${draft.category} · ${dayLabel(draft.date)}');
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
    canPop: !sending,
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
                          draft: turn.draft,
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
    Entry? draft,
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
                  if (draft != null) ...[
                    const Divider(),
                    const Text('账单草稿 · 未保存'),
                    Text(
                      '${draft.income ? '收入' : '支出'} ${money(draft.cents)} · ${draft.category}',
                    ),
                    Text(dayLabel(draft.date)),
                    if (draft.note.isNotEmpty) Text(draft.note),
                    TextButton(
                      onPressed: sending
                          ? null
                          : () => Navigator.pop(context, draft),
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
