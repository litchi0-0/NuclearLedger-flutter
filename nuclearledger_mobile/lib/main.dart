import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'entry_editor.dart';
import 'ledger.dart';
import 'sign_in.dart';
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
  const LedgerHome({super.key, this.backend});

  final LedgerBackend? backend;

  @override
  State<LedgerHome> createState() => _LedgerHomeState();
}

class _LedgerHomeState extends State<LedgerHome> {
  final prefs = SharedPreferencesAsync();
  static const storageKey = 'ledger.entries.v1';
  List<Entry> entries = [];
  DateTime month = DateTime.now();
  String? progress;
  String? loadError;
  LedgerBackend? get backend => widget.backend;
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

  @override
  void dispose() {
    backend?.close();
    super.dispose();
  }

  Future<List<Entry>> readLocal() async {
    final raw = await prefs.getString(storageKey);
    return raw == null
        ? []
        : (jsonDecode(raw) as List)
              .map((r) => Entry.fromJson(r as List))
              .toList();
  }

  Future<void> load({bool keepMonth = false}) async {
    setState(() => loading = true);
    try {
      final loaded = await (backend?.entries() ?? readLocal());
      if (!mounted) return;
      setState(() {
        entries = sorted(loaded);
        if (!keepMonth && entries.isNotEmpty) month = entries.first.date;
        loading = false;
        loadFailed = false;
      });
    } catch (e) {
      if (!mounted || handleExpired(e)) return;
      setState(() {
        loading = false;
        loadFailed = true;
        loadError = e is ApiError
            ? e.message
            : backend == null
            ? '无法读取本地账本'
            : '无法读取服务器账本';
      });
    }
  }

  bool handleExpired(Object e) {
    if (!mounted || e is! ApiError || !e.expired) return false;
    notify(e.message);
    Navigator.of(context).pop();
    return true;
  }

  Future<void> openServerLedger() async {
    final api = await Navigator.of(context)
        .push<LedgerBackend>(MaterialPageRoute(builder: (_) => const SignIn()));
    if (api == null) return;
    if (!mounted) {
      api.close();
      return;
    }
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => LedgerHome(backend: api)));
  }

  Future<LedgerAccount?> chooseAccount(LedgerBackend api, String title) async {
    final accounts = await api.accounts();
    if (!mounted) return null;
    if (accounts.isEmpty) {
      throw const ApiError('没有可用账户，请先在服务器账本中创建账户');
    }
    return showDialog<LedgerAccount>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final account in accounts)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, account),
              child: Text(account.name),
            ),
        ],
      ),
    );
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

  Future<void> importFile({bool fromLocal = false}) async {
    setState(() => busy = true);
    try {
      final List<Entry> parsed;
      if (fromLocal) {
        parsed = await readLocal();
        if (parsed.isEmpty) {
          notify('本地账本没有可导入的账单');
          return;
        }
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['csv', 'tsv', 'txt'],
        );
        if (file == null || !mounted) return;
        parsed = parseLedger(await file.readAsBytes());
      }
      if (!mounted) return;
      if (backend case final api?) {
        final account = await chooseAccount(
          api,
          '选择账户 · 导入 ${parsed.length} 笔',
        );
        if (account == null || !mounted) return;
        final result = await api.importEntries(
          parsed,
          account.id,
          onProgress: (saved, pending) {
            if (mounted) setState(() => progress = '正在导入：$saved / $pending 笔');
          },
        );
        if (!mounted) return;
        setState(() {
          entries = sorted(result.entries);
          if (result.newest case final date?) month = date;
        });
        if (result.error case final error?) {
          if (handleExpired(error)) return;
          notify('已导入 ${result.saved} 笔，随后停止：${error.message}。可重新选择同一文件继续。');
        } else {
          notify('导入 ${result.saved} 笔，跳过 ${result.skipped} 笔重复账单');
        }
      } else {
        final added = mergeImport(entries, parsed);
        if (added.isNotEmpty) {
          await save([...entries, ...added], jumpTo: sorted(added).first.date);
        }
        notify('导入 ${added.length} 笔，跳过 ${parsed.length - added.length} 笔重复账单');
      }
    } on FormatException catch (e) {
      notify('导入失败：${e.message}');
    } on ApiError catch (e) {
      if (!handleExpired(e)) notify('导入失败：${e.message}');
    } catch (_) {
      notify('导入未完成，请刷新账本核对后重试');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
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
      if (backend case final api?) {
        if (result.entry case final updated?) {
          final accountId =
              entry?.accountId ?? (await chooseAccount(api, '选择记账账户'))?.id;
          if (accountId == null || !mounted) return;
          next.add(await api.writeEntry(updated, accountId, existing: entry));
        } else {
          await api.deleteEntry(entry!.id!);
        }
        if (!mounted) return;
        setState(() {
          entries = sorted(next);
          if (result.entry case final updated?) month = updated.date;
        });
      } else {
        if (result.entry case final updated?) next.add(updated);
        await save(next, jumpTo: result.entry?.date);
      }
      notify(result.entry == null ? '已删除账单' : '已保存账单');
    } on ApiError catch (e) {
      if (!handleExpired(e)) notify('操作未完成：${e.message}');
    } catch (_) {
      notify('操作未完成，请刷新账本后重试');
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
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            stats
                ? '统计'
                : backend == null
                ? '核记账'
                : '服务器账本',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            TextButton.icon(
              onPressed: enabled ? importFile : null,
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('导入账单'),
            ),
            if (backend == null)
              IconButton(
                tooltip: '登录服务器账本',
                onPressed: busy || loading ? null : openServerLedger,
                icon: const Icon(Icons.cloud_outlined),
              )
            else
              PopupMenuButton<String>(
                enabled: !busy && !loading,
                onSelected: (value) {
                  if (value == 'local') importFile(fromLocal: true);
                  if (value == 'refresh') load(keepMonth: true);
                  if (value == 'logout') Navigator.of(context).pop();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'refresh', child: Text('刷新服务器账本')),
                  if (!loadFailed)
                    const PopupMenuItem(value: 'local', child: Text('导入本地账本')),
                  const PopupMenuItem(value: 'logout', child: Text('退出登录')),
                ],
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
                    Text(loadError ?? '无法读取账本'),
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
                              if (progress case final message?) Text(message),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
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
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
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
                                      subtitle:
                                          item.note.isEmpty &&
                                              item.accountName == null
                                          ? null
                                          : Text(
                                              [
                                                ?item.accountName,
                                                if (item.note.isNotEmpty)
                                                  item.note,
                                              ].join(' · '),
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
      ),
    );
  }
}
