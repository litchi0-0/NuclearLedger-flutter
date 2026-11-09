import 'package:flutter/material.dart';

import 'category_icon.dart';
import 'ledger.dart';
import 'ledger_theme.dart';

class EditResult {
  const EditResult(this.entry);
  final Entry? entry;
}

class EntryEditor extends StatefulWidget {
  const EntryEditor({
    super.key,
    required this.entry,
    required this.knownCategories,
  });
  final Entry? entry;
  final List<Entry> knownCategories;

  @override
  State<EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<EntryEditor> {
  final form = GlobalKey<FormState>();
  late final amount = TextEditingController(
    text: widget.entry == null ? '' : money(widget.entry!.cents).substring(1),
  );
  late final category = TextEditingController(text: widget.entry?.category);
  late final note = TextEditingController(text: widget.entry?.note);
  late bool income = widget.entry?.income ?? false;
  late DateTime date = widget.entry?.date ?? DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    amount.dispose();
    category.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final result = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (mounted && result != null) setState(() => date = result);
  }

  Future<void> delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这笔账单？'),
        content: const Text('删除后，明细和统计会同步更新。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      Navigator.pop(context, const EditResult(null));
    }
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(
      context,
      EditResult(
        Entry(
          date,
          income,
          category.text.trim(),
          parseCents(amount.text)!,
          note.text.trim(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = {
      ...(income ? ['工资', '奖金', '其他收入'] : ['餐饮', '交通', '购物', '日用', '其他支出']),
      ...widget.knownCategories
          .where((e) => e.income == income)
          .map((e) => e.category),
    }.take(10);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? '记一笔' : '编辑账单'),
        actions: [
          if (widget.entry != null)
            IconButton(
              tooltip: '删除账单',
              onPressed: delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('支出')),
                    ButtonSegment(value: true, label: Text('收入')),
                  ],
                  selected: {income},
                  onSelectionChanged: (value) => setState(() {
                    if (value.first != income) category.clear();
                    income = value.first;
                  }),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: amount,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: ledgerInk,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: '金额',
                    prefixText: '¥ ',
                  ),
                  validator: (value) => parseCents(value ?? '') == null
                      ? '请输入大于 0、最多两位小数的金额'
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: category,
                  decoration: const InputDecoration(labelText: '类别'),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? '请输入或选择类别' : null,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final name in suggestions)
                      ActionChip(
                        avatar: Icon(
                          categoryIcon(name, income: income),
                          size: 16,
                        ),
                        label: Text(name),
                        onPressed: () => category.text = name,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: pickDate,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text('日期：${dayLabel(date)}'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: note,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: '备注（选填）',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: submit,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('保存账单'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
