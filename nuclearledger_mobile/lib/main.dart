import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'entry_editor.dart';
import 'ledger.dart';
import 'stats.dart';

void main() => runApp(const MainApp());

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '核记账',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: incomeColor),
      scaffoldBackgroundColor: const Color(0xfff2f5fa),
      appBarTheme: const AppBarTheme(backgroundColor: Color(0xfff2f5fa)),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    ),
    home: const LedgerHome(),
  );
}

class LedgerHome extends StatefulWidget {
  const LedgerHome({super.key});

  @override
  State<LedgerHome> createState() => _LedgerHomeState();
}

class _LedgerHomeState extends State<LedgerHome> {
  final prefs = SharedPreferencesAsync();
  static const storageKey = 'ledger.entries.v1';
  List<Entry> entries = [];
  DateTime month = DateTime.now();
  bool loading = true,
      loadFailed = false,
      busy = false,
      stats = false,
      income = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final raw = await prefs.getString(storageKey);
      final loaded = raw == null
          ? <Entry>[]
          : (jsonDecode(raw) as List)
                .map((r) => Entry.fromJson(r as List))
                .toList();
      if (!mounted) return;
      setState(() {
        entries = sorted(loaded);
        if (entries.isNotEmpty) month = entries.first.date;
        loading = false;
        loadFailed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          loadFailed = true;
        });
      }
    }
  }

  List<Entry> sorted(List<Entry> rows) =>
      rows..sort((a, b) => b.date.compareTo(a.date));

  Future<void> save(List<Entry> next, {DateTime? jumpTo}) async {
    await prefs.setString(
      storageKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    if (!mounted) return;
    setState(() {
      entries = sorted(next);
      if (jumpTo != null) month = jumpTo;
    });
  }

  void notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> importFile() async {
    setState(() => busy = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv', 'tsv', 'txt'],
      );
      if (file == null || !mounted) return;
      final parsed = parseLedger(await file.readAsBytes());
      final added = mergeImport(entries, parsed);
      if (added.isNotEmpty) {
        await save([...entries, ...added], jumpTo: sorted(added).first.date);
      }
      notify('导入 ${added.length} 笔，跳过 ${parsed.length - added.length} 笔重复账单');
    } on FormatException catch (e) {
      notify('导入失败：${e.message}');
    } catch (_) {
      notify('导入失败，未能读取文件或保存账单');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Entry? entry]) async {
    final result = await Navigator.of(context).push<EditResult>(
      MaterialPageRoute(
        builder: (_) => EntryEditor(entry: entry, knownCategories: entries),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => busy = true);
    try {
      final next = [...entries];
      if (entry != null) next.remove(entry);
      if (result.entry case final updated?) next.add(updated);
      await save(next, jumpTo: result.entry?.date);
      notify(result.entry == null ? '已删除账单' : '已保存账单');
    } catch (_) {
      notify('保存失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void changeMonth(int step) {
    final next = DateTime(month.year, month.month + step);
    if (next.year >= 1 && next.year <= 9999) setState(() => month = next);
  }

  Future<void> chooseMonth() async {
    final months = <String, DateTime>{};
    for (final d in [month, DateTime.now(), ...entries.map((e) => e.date)]) {
      months[monthLabel(d)] = d;
    }
    final options = months.values.toList()..sort((a, b) => b.compareTo(a));
    final selected = await showDialog<DateTime>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('跳转月份'),
        children: [
          for (final date in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, date),
              child: Text(monthLabel(date)),
            ),
        ],
      ),
    );
    if (mounted && selected != null) setState(() => month = selected);
  }

  @override
  Widget build(BuildContext context) {
    final monthly = inMonth(entries, month);
    final enabled = !busy && !loading && !loadFailed;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          stats ? '统计' : '核记账',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: enabled ? importFile : null,
            icon: const Icon(Icons.file_upload_outlined),
            label: const Text('导入账单'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: stats ? 1 : 0,
        onDestinationSelected: (value) => setState(() => stats = value == 1),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            label: '明细',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_rounded),
            label: '统计',
          ),
        ],
      ),
      floatingActionButton: !stats && enabled
          ? FloatingActionButton.extended(
              onPressed: edit,
              icon: const Icon(Icons.add),
              label: const Text('记一笔'),
            )
          : null,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : loadFailed
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('无法读取本地账本'),
                  TextButton(onPressed: load, child: const Text('重试')),
                ],
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: CustomScrollView(
                  key: PageStorageKey(stats ? 'stats' : 'details'),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          children: [
                            if (busy) const LinearProgressIndicator(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  tooltip: '上个月',
                                  onPressed: () => changeMonth(-1),
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                TextButton.icon(
                                  onPressed: chooseMonth,
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                    size: 19,
                                  ),
                                  label: Text(
                                    monthLabel(month),
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: '下个月',
                                  onPressed: () => changeMonth(1),
                                  icon: const Icon(Icons.chevron_right),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            MonthSummary(rows: monthly),
                          ],
                        ),
                      ),
                    ),
                    if (stats)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        sliver: SliverToBoxAdapter(
                          child: StatsContent(
                            all: entries,
                            monthly: monthly,
                            month: month,
                            income: income,
                            onIncome: (v) => setState(() => income = v),
                          ),
                        ),
                      )
                    else if (monthly.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.receipt_long_outlined,
                                size: 44,
                                color: incomeColor,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                entries.isEmpty ? '开始记录第一笔账单' : '这个月还没有账单',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (entries.isEmpty) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  '可以直接记一笔，也可以导入鲨鱼记账明细。',
                                  textAlign: TextAlign.center,
                                ),
                                TextButton(
                                  onPressed: enabled ? importFile : null,
                                  child: const Text('从文件导入'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        sliver: SliverList.builder(
                          itemCount: monthly.length,
                          itemBuilder: (context, index) {
                            final item = monthly[index];
                            final showDate =
                                index == 0 ||
                                monthly[index - 1].date != item.date;
                            final color = item.income
                                ? incomeColor
                                : expenseColor;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (showDate)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      6,
                                      14,
                                      6,
                                      6,
                                    ),
                                    child: Text(
                                      dayLabel(item.date),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                Material(
                                  color: Colors.white,
                                  child: ListTile(
                                    onTap: enabled ? () => edit(item) : null,
                                    leading: CircleAvatar(
                                      backgroundColor: color.withValues(
                                        alpha: .09,
                                      ),
                                      foregroundColor: color,
                                      child: Icon(
                                        item.income
                                            ? Icons.south_west
                                            : Icons.north_east,
                                        size: 18,
                                      ),
                                    ),
                                    title: Text(
                                      item.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: item.note.isEmpty
                                        ? null
                                        : Text(
                                            item.note,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                    trailing: Text(
                                      '${item.income ? '+' : '−'}${money(item.cents)}',
                                      style: TextStyle(
                                        color: color,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
