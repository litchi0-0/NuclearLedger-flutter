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
    this.draft,
  });
  final Entry? entry;
  final Entry? draft;
  Entry? get initial => entry ?? draft;
  final List<Entry> knownCategories;

  @override
  State<EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<EntryEditor> {
  final form = GlobalKey<FormState>();
  late final amount = TextEditingController(
    text: widget.initial == null
        ? ''
        : money(widget.initial!.cents).substring(1),
  );
  late final category = TextEditingController(text: widget.initial?.category);
  late final note = TextEditingController(text: widget.initial?.note);
  late bool income = widget.initial?.income ?? false;
  late DateTime date =
      widget.initial?.date ?? DateUtils.dateOnly(DateTime.now());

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
    final valid = form.currentState!.validate();
    final missing = category.text.trim().isEmpty;
    setState(() => categoryMissing = missing);
    if (!valid || missing) return;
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

  List<String> get defaults =>
      income ? ['工资', '奖金', '其他收入'] : ['餐饮', '交通', '购物'];

  Iterable<Entry> get sameType =>
      widget.knownCategories.where((e) => e.income == income);

  List<String> get recentCategories {
    final recent = sameType.toList()..sort((a, b) => b.date.compareTo(a.date));
    final counts = <String, int>{};
    final latest = <String, DateTime>{};
    for (final row in recent.take(30)) {
      final name = row.category.trim();
      if (name.isEmpty) continue;
      counts.update(name, (count) => count + 1, ifAbsent: () => 1);
      latest.putIfAbsent(name, () => row.date);
    }
    final ranked = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) return byCount;
        final byDate = latest[b]!.compareTo(latest[a]!);
        return byDate != 0 ? byDate : a.compareTo(b);
      });
    return {...ranked, ...defaults}.take(3).toList();
  }

  bool categoryMissing = false;

  void selectCategory(String name) => setState(() {
    category.text = name;
    categoryMissing = false;
  });

  void selectType(bool value) {
    if (income == value) return;
    setState(() {
      income = value;
      category.clear();
      categoryMissing = false;
    });
  }

  Future<void> chooseOtherCategory() async {
    final names = {
      ...defaults,
      if (!income) '日用',
      if (!income) '其他支出',
      ...sameType
          .map((entry) => entry.category.trim())
          .where((name) => name.isNotEmpty),
    };
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('选择分类'),
        children: [
          for (final name in names)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, name),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(categoryIcon(name, income: income)),
                title: Text(name),
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, ''),
            child: const Text('自定义分类'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    if (result.isNotEmpty) {
      selectCategory(result);
      return;
    }
    var custom = '';
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('自定义分类'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(labelText: '分类名称'),
          onChanged: (value) => custom = value.trim(),
          onSubmitted: (value) => Navigator.pop(dialog, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, custom),
            child: const Text('使用'),
          ),
        ],
      ),
    );
    if (mounted && name != null && name.isNotEmpty) selectCategory(name);
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.entry == null;
    final suggestions = creating
        ? recentCategories
        : {...defaults, ...sameType.map((entry) => entry.category)}.take(10);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? '记一笔' : '编辑账单'),
        actions: [
          if (creating)
            PopupMenuButton<bool>(
              tooltip: '切换收支',
              initialValue: income,
              onSelected: selectType,
              itemBuilder: (_) => const [
                PopupMenuItem(value: false, child: Text('支出')),
                PopupMenuItem(value: true, child: Text('收入')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      income ? '收入' : '支出',
                      style: TextStyle(
                        color: income ? ledgerGreen : ledgerRust,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded, size: 18),
                  ],
                ),
              ),
            ),
          if (!creating)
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
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                if (!creating) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('支出')),
                      ButtonSegment(value: true, label: Text('收入')),
                    ],
                    selected: {income},
                    onSelectionChanged: (value) => selectType(value.first),
                  ),
                  const SizedBox(height: 20),
                ],
                TextFormField(
                  controller: amount,
                  autofocus: creating && widget.draft == null,
                  textInputAction: TextInputAction.done,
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
                    hintText: '0.00',
                  ),
                  validator: (value) => parseCents(value ?? '') == null
                      ? '请输入大于 0、最多两位小数的金额'
                      : null,
                ),
                const SizedBox(height: 12),
                if (creating)
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '分类',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ledgerInk,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: chooseOtherCategory,
                        child: const Text('更多分类'),
                      ),
                    ],
                  ),
                if (!creating)
                  TextFormField(
                    controller: category,
                    decoration: const InputDecoration(labelText: '类别'),
                    validator: (value) =>
                        (value ?? '').trim().isEmpty ? '请输入或选择类别' : null,
                  ),
                if (!creating) const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final name in suggestions)
                      ActionChip(
                        avatar: Icon(
                          categoryIcon(name, income: income),
                          size: 16,
                        ),
                        backgroundColor: creating && category.text == name
                            ? ledgerHoney
                            : ledgerSheet,
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        onPressed: () => selectCategory(name),
                      ),
                  ],
                ),
                if (creating &&
                    category.text.isNotEmpty &&
                    !suggestions.contains(category.text))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '已选：${category.text}',
                      style: const TextStyle(color: ledgerGreen),
                    ),
                  ),
                if (creating && categoryMissing)
                  Text(
                    '请选择分类',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (!creating || widget.draft != null) ...[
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
                ],
                const SizedBox(height: 16),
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
