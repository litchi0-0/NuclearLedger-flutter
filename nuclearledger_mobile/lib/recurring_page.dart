import 'package:flutter/material.dart';

import 'ledger.dart';
import 'ledger_theme.dart';
import 'recurring_ledger.dart';

class RecurringPage extends StatefulWidget {
  const RecurringPage({super.key, required this.ledger});
  final LocalLedger ledger;

  @override
  State<RecurringPage> createState() => _RecurringPageState();
}

class _RecurringPageState extends State<RecurringPage> {
  late Future<LedgerSnapshot> snapshot = widget.ledger.read();
  bool saving = false;

  Future<void> update(Future<void> Function() action) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await action();
      if (mounted) setState(() => snapshot = widget.ledger.read());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('周期账单未保存，请重试')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> edit([RecurringRule? existing]) async {
    final draft = await showDialog<_Draft>(
      context: context,
      builder: (_) => _RuleEditor(existing: existing),
    );
    if (!mounted || draft == null) return;
    await update(
      () => widget.ledger.saveRule(
        id: existing?.id,
        category: draft.category,
        income: draft.income,
        cents: draft.cents,
        day: draft.day,
        today: DateTime.now(),
      ),
    );
  }

  Future<void> remove(RecurringRule rule) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('停止「${rule.category}」？'),
        content: const Text('以后不再自动记入这项，已生成的账单会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('停止'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await update(() => widget.ledger.deleteRule(rule.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('周期账单')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: FutureBuilder<LedgerSnapshot>(
          future: snapshot,
          builder: (context, data) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('每月到期后，在打开 App 时自动记账。'),
              const SizedBox(height: 12),
              if (data.hasError)
                TextButton(
                  onPressed: () =>
                      setState(() => snapshot = widget.ledger.read()),
                  child: const Text('无法读取，点此重试'),
                )
              else if (!data.hasData)
                const Center(child: CircularProgressIndicator())
              else ...[
                if (data.data!.rules.isEmpty) const Text('还没有周期账单'),
                for (final rule in data.data!.rules)
                  Card(
                    color: ledgerSheet,
                    child: ListTile(
                      onTap: saving ? null : () => edit(rule),
                      title: Text(rule.category),
                      subtitle: Text(
                        '${rule.income ? '+' : '−'}${money(rule.cents)} / 月\n每月 ${rule.day} 日 · 下次 ${dayLabel(recurringDue(rule.nextMonth, rule.day))}',
                      ),
                      isThreeLine: true,
                      leading: Icon(
                        rule.income
                            ? Icons.south_west_rounded
                            : Icons.north_east_rounded,
                        color: rule.income ? ledgerGreen : ledgerRust,
                      ),
                      trailing: IconButton(
                        tooltip: '停止 ${rule.category}',
                        onPressed: saving ? null : () => remove(rule),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ),
                  ),
                if (data.data!.rules.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const Text('点一项可修改规则。', style: TextStyle(color: ledgerMuted)),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: saving ? null : edit,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('添加周期账单'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

typedef _Draft = ({String category, bool income, int cents, int day});

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({this.existing});
  final RecurringRule? existing;

  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  final form = GlobalKey<FormState>();
  late final category = TextEditingController(text: widget.existing?.category);
  late final amount = TextEditingController(
    text: widget.existing == null
        ? ''
        : money(widget.existing!.cents).substring(1),
  );
  late bool income = widget.existing?.income ?? false;
  late int day = widget.existing?.day ?? DateTime.now().day;

  @override
  void dispose() {
    category.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.existing == null ? '添加周期账单' : '编辑周期账单'),
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('支出')),
              ButtonSegment(value: true, label: Text('收入')),
            ],
            selected: {income},
            onSelectionChanged: (value) => setState(() => income = value.first),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: category,
            decoration: const InputDecoration(
              labelText: '分类',
              hintText: '例如房租、工资、房贷或花呗',
            ),
            validator: (value) =>
                value == null || value.trim().isEmpty ? '请输入分类' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: '每月金额',
              prefixText: '¥ ',
            ),
            validator: (value) =>
                parseCents(value ?? '') == null ? '请输入有效金额' : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: day,
            decoration: const InputDecoration(labelText: '每月记账日'),
            items: [
              for (var value = 1; value <= 31; value++)
                DropdownMenuItem(value: value, child: Text('$value 日')),
            ],
            onChanged: (value) => setState(() => day = value ?? day),
          ),
          const SizedBox(height: 8),
          const Text('遇到短月，按当月最后一天记账。', style: TextStyle(color: ledgerMuted)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(context, (
            category: category.text,
            income: income,
            cents: parseCents(amount.text)!,
            day: day,
          ));
        },
        child: const Text('保存'),
      ),
    ],
  );
}
