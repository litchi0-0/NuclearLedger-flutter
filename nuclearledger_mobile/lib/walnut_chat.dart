import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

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

class WalnutChat extends StatefulWidget {
  const WalnutChat({super.key, required this.stage, required this.entries});
  final WalnutStage stage;
  final List<Entry> entries;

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

  @override
  void dispose() {
    client.close();
    controller.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (sending || text.isEmpty) return;
    final analyze = wantsSpendingAnalysis(text);
    final period = analyze ? spendingPeriod(text, DateTime.now()) : null;
    final report = period == null
        ? null
        : SpendingAnalysis(period, widget.entries);
    if (analyze && (report == null || report.totalCents == 0)) {
      setState(() {
        error = null;
        turns.add((
          message: (role: 'user', content: text),
          draft: null,
          summary: null,
        ));
        turns.add((
          message: (
            role: 'assistant',
            content: report == null
                ? '想看哪个时间段？试试说「分析今年消费」「分析上个月支出」或「分析2026年10月消费」。'
                : '${report.label}在当前账本没有支出记录，暂时算不了占比。',
          ),
          draft: null,
          summary: null,
        ));
        controller.clear();
      });
      return;
    }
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
      final reply = body['reply'] as String;
      if (report != null && body['analyzed'] != true) {
        throw const FormatException('AI 服务还不能分析消费');
      }
      final draft = report == null ? decodeWalnutDraft(body['draft']) : null;
      if (!mounted) return;
      setState(
        () => turns.add((
          message: (role: 'assistant', content: reply),
          draft: draft,
          summary: report?.display,
        )),
      );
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
  Widget build(BuildContext context) => Scaffold(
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
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '消息和消费汇总会发送到 AI 服务；账单需核对后保存。',
                  style: TextStyle(color: ledgerMuted, fontSize: 12),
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
                      onPressed: sending ? null : send,
                      icon: const Icon(Icons.send_rounded, color: ledgerGreen),
                    ),
                  ],
                ),
              ),
            ],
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
