import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_session.dart';
import 'backend.dart';
import 'entry_editor.dart';
import 'forest_island_page.dart';
import 'category_icon.dart';
import 'ledger.dart';
import 'ledger_theme.dart';
import 'profile_page.dart';
import 'recurring_ledger.dart';
import 'recurring_page.dart';
import 'stats.dart';
import 'stardew_ui.dart';
import 'walnut_pet.dart';
import 'walnut_home_banner.dart';
import 'walnut_chat.dart';
import 'walnut_orchard_page.dart';
import 'walnut_live_activity.dart';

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
    theme: walnutLedgerTheme(),
    home: const LedgerHome(),
  );
}

class LedgerHome extends StatefulWidget {
  const LedgerHome({super.key});

  @override
  State<LedgerHome> createState() => _LedgerHomeState();
}

class _LedgerHomeState extends State<LedgerHome> with WidgetsBindingObserver {
  final prefs = SharedPreferencesAsync();
  late final walnut = WalnutProgress(prefs);
  bool editorOpen = false;
  bool openingChat = false;
  bool profile = false;
  static const systemOverlay = MethodChannel('nuclearledger/walnut_overlay');
  bool get supportsSystemOverlay =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  (int, bool)? syncedSystemPet;
  int lastQuickEntry = 0;
  bool readingSystemPet = false;
  final liveActivity = WalnutLiveActivity();
  bool get supportsLiveActivity =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  bool readingLiveEntry = false;
  bool changingLiveActivity = false;
  late final localLedger = LocalLedger(prefs);
  List<Entry> entries = [];
  DateTime month = DateTime.now();
  String? loadError;
  bool loading = true,
      loadFailed = false,
      busy = false,
      stats = false,
      annualStats = false,
      income = false;

  @override
  void initState() {
    super.initState();
    lastQuickEntry = walnut.quickEntryRequests;
    walnut.addListener(updateWalnut);
    WidgetsBinding.instance.addObserver(this);
    if (supportsLiveActivity) {
      WalnutLiveActivity.channel.setMethodCallHandler((call) async {
        if (call.method == 'quickEntry') await readLiveQuickEntry();
      });
    }
    updateWalnutSettings(() async {
      if (supportsSystemOverlay) await readSystemPet();
      if (mounted) await walnut.load();
    });
    load();
  }

  void updateWalnut() {
    setState(() {});
    if (supportsLiveActivity && walnut.ready) syncLiveActivity();
    if (lastQuickEntry != walnut.quickEntryRequests) {
      lastQuickEntry = walnut.quickEntryRequests;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) edit();
      });
    }
    if (supportsSystemOverlay &&
        walnut.ready &&
        syncedSystemPet != (walnut.nativeBaseGrowth, walnut.orchard.active)) {
      syncedSystemPet = (walnut.nativeBaseGrowth, walnut.orchard.active);
      syncSystemPetStage();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) resumeLedger();
  }

  Future<void> resumeLedger() async {
    if (!busy && !loading && !editorOpen) await load(keepMonth: true);
    if (mounted && supportsSystemOverlay) await readSystemPet();
    if (mounted && supportsLiveActivity) {
      await syncLiveActivity();
      await readLiveQuickEntry();
    }
  }

  Future<void> syncLiveActivity() async {
    if (!walnut.ready) return;
    try {
      await liveActivity.sync(
        active: walnut.orchard.active,
        stage: walnut.stage,
        growth: walnut.growth,
        count: walnut.count,
      );
    } on PlatformException {
      if (mounted) notify('核桃实时活动暂未更新，回到 App 后会重试');
    } on MissingPluginException {
      return;
    }
  }

  Future<void> readLiveQuickEntry() async {
    if (!mounted || loading || busy || loadFailed || readingLiveEntry) return;
    readingLiveEntry = true;
    try {
      if (!await liveActivity.takeQuickEntry() || !mounted || editorOpen) {
        return;
      }
      Navigator.of(context).popUntil((route) => route.isFirst);
      await edit();
    } on PlatformException {
      if (mounted) notify('快捷记账暂不可用，请点击「记一笔」');
    } on MissingPluginException {
      return;
    } finally {
      readingLiveEntry = false;
    }
  }

  Future<void> showLiveActivitySettings() async {
    if (changingLiveActivity) return;
    changingLiveActivity = true;
    try {
      final status = await liveActivity.status();
      if (!mounted) return;
      if (!status.supported) {
        notify('核桃实时活动需要 iOS 16.2 或更新版本');
        return;
      }
      if (!status.enabled && !status.active) {
        notify('请在系统设置的核记账页面中允许「实时活动」');
        return;
      }
      if (!status.active && !walnut.orchard.active) {
        notify('请先到核桃果园领取一只核桃');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('灵动岛与锁屏核桃'),
          content: Text(
            status.active ? '本次记账活动正在进行。结束后会从灵动岛和锁屏移除核桃。' : '开始本次记账活动，在灵动岛与锁屏显示核桃、成长和本次记账笔数。点击可进入记账。\n\n单次最长 8 小时；没有灵动岛的设备在锁屏显示。结束后不会自动重开。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(status.active ? '结束活动' : '开始记账活动'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      if (status.active) {
        await liveActivity.end();
        notify('已结束核桃实时活动');
      } else if (walnut.orchard.active) {
        await liveActivity.start(
          stage: walnut.stage,
          growth: walnut.growth,
          count: walnut.count,
        );
        notify('核桃实时活动已开启');
      }
    } on PlatformException catch (error) {
      notify(error.code == 'disabled' ? '请在系统设置中允许实时活动' : '无法开启或结束实时活动，请稍后重试');
    } on MissingPluginException {
      notify('当前安装包未包含实时活动，请重新安装新版 iOS App');
    } finally {
      changingLiveActivity = false;
    }
  }

  Future<void> readSystemPet() async {
    if (readingSystemPet) return;
    readingSystemPet = true;
    try {
      final result = await systemOverlay.invokeMapMethod<String, Object?>(
        'snapshot',
      );
      if (!mounted || result == null) return;
      final quickEntry = result['quickEntry'] == true;
      if (quickEntry) {
        Navigator.of(context).popUntil(
          (route) =>
              route is! PopupRoute &&
              route.settings.name != WalnutOrchardPage.routeName,
        );
      }
      walnut.updateSystem(
        result['interactions'] as int? ?? 0,
        quickEntry: quickEntry,
      );
    } on MissingPluginException {
      // No Android window is registered.
    } on PlatformException {
      // The next resume can retry the snapshot.
    } finally {
      readingSystemPet = false;
    }
  }

  Future<void> syncSystemPetStage() async {
    try {
      await systemOverlay.invokeMethod<void>('setBaseGrowth', {
        'growth': syncedSystemPet?.$1,
        'active': syncedSystemPet?.$2,
      });
    } on MissingPluginException {
      // The app-level pet still works without the native Android window.
    } on PlatformException {
      syncedSystemPet = null;
    }
  }

  Future<void> showSystemPetSettings() async {
    try {
      final enabled = await systemOverlay.invokeMethod<bool>('status') ?? false;
      if (!mounted) return;
      final action = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('跨 App 悬浮'),
          content: Text(
            enabled
                ? '已开启。切到桌面或其他 App 后显示核桃，轻点互动，长按直接记账。'
                : '开启后，切到桌面或其他 App 时也能看到核桃。首次开启需要在系统设置里允许「显示在其他应用上层」。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, !enabled),
              child: Text(enabled ? '关闭悬浮' : '开启悬浮'),
            ),
          ],
        ),
      );
      if (!mounted || action == null) return;
      if (!action) {
        await systemOverlay.invokeMethod<void>('disable');
        notify('已关闭跨 App 悬浮');
        return;
      }
      final result = await systemOverlay.invokeMethod<String>('enable');
      if (result == 'enabled') {
        notify('已开启跨 App 悬浮');
      } else if (result != 'permission') {
        notify('这台设备暂时无法开启跨 App 悬浮');
      }
    } on PlatformException {
      notify('无法更改跨 App 悬浮设置');
    } on MissingPluginException {
      notify('这台设备暂时无法开启跨 App 悬浮');
    }
  }

  @override
  void dispose() {
    if (supportsLiveActivity) {
      WalnutLiveActivity.channel.setMethodCallHandler(null);
    }
    WidgetsBinding.instance.removeObserver(this);
    walnut.removeListener(updateWalnut);
    walnut.dispose();
    super.dispose();
  }

  Future<List<Entry>> readLocal() async => (await localLedger.read()).entries;

  Future<void> openRecurring() async {
    if (busy || loading) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => RecurringPage(ledger: localLedger)),
    );
    if (mounted && !busy && !loading) await load(keepMonth: true);
  }

  Future<void> load({bool keepMonth = false}) async {
    setState(() => loading = true);
    try {
      final loaded = (await localLedger.applyDue(DateTime.now())).entries;
      if (!mounted) return;
      setState(() {
        entries = sorted(loaded);
        if (!keepMonth && entries.isNotEmpty) month = entries.first.date;
        loading = false;
        loadFailed = false;
      });
      if (supportsLiveActivity) await readLiveQuickEntry();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadFailed = true;
        loadError = '无法读取本地账本';
      });
    }
  }

  List<Entry> sorted(List<Entry> rows) =>
      rows..sort((a, b) => b.date.compareTo(a.date));

  Future<void> save(List<Entry> next, {DateTime? jumpTo}) async {
    await localLedger.writeEntries(next);
    if (!mounted) return;
    setState(() {
      entries = sorted(next);
      if (jumpTo != null) month = jumpTo;
    });
  }

  Future<int> mergeServerBills(List<Entry> incoming) async {
    if (busy || loading || editorOpen) {
      throw const ApiError('本机账本正在处理其他操作，请稍后重试。');
    }
    setState(() => busy = true);
    try {
      final result = await localLedger.mergeEntries(incoming);
      if (mounted) {
        setState(() {
          entries = sorted(result.entries);
          if (result.added > 0 && entries.isNotEmpty) {
            month = entries.first.date;
          }
        });
      }
      return result.added;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> importFile() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv', 'tsv', 'txt'],
      );
      if (file == null || !mounted) return;
      final parsed = parseLedger(await file.readAsBytes());
      if (!mounted) return;
      final added = mergeImport(entries, parsed);
      if (added.isNotEmpty) {
        await save([...entries, ...added], jumpTo: sorted(added).first.date);
      }
      notify('导入 ${added.length} 笔，跳过 ${parsed.length - added.length} 笔重复账单');
    } on FormatException catch (error) {
      notify('导入失败：${error.message}');
    } catch (_) {
      notify('导入未完成，请核对账本后重试');
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (supportsLiveActivity) await readLiveQuickEntry();
      }
    }
  }

  Future<void> openWalnutChat() async {
    if (openingChat) return;
    openingChat = true;
    final api = LedgerBackend.configured();
    try {
      api.session = await const SecureAccountSessionStore().read(
        api.sessionScope,
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => WalnutChat(
            stage: walnut.stage,
            backend: api.session == null ? null : api,
            readEntries: readLocal,
            onReviewDraft: (draft) => editDraft(draft: draft),
          ),
        ),
      );
    } catch (_) {
      if (mounted) notify('无法读取账号，请在「我的」中重新登录');
    } finally {
      api.close();
      openingChat = false;
    }
  }

  Future<void> edit([Entry? entry]) async {
    await editDraft(entry: entry);
  }

  Future<bool> editDraft({Entry? entry, Entry? draft}) async {
    if (busy || loading || loadFailed || editorOpen) return false;
    editorOpen = true;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final EditResult? response;
    try {
      response = await Navigator.of(context).push<EditResult>(
        MaterialPageRoute(
          builder: (_) =>
              EntryEditor(entry: entry, draft: draft, knownCategories: entries),
        ),
      );
    } finally {
      editorOpen = false;
    }
    final result = response;
    if (!mounted || result == null) return false;
    setState(() => busy = true);
    try {
      final next = [...entries];
      if (entry != null) next.remove(entry);
      if (result.entry case final updated?) next.add(updated);
      await save(next, jumpTo: result.entry?.date);
      if (entry == null && result.entry != null) {
        try {
          await walnut.record();
        } catch (_) {
          notify('账单已保存，但核桃成长进度暂未保存到本机');
          return true;
        }
      }
      notify(result.entry == null ? '已删除账单' : '已保存账单');
      return true;
    } catch (_) {
      notify('操作未完成，请刷新账本后重试');
      return false;
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (supportsLiveActivity) await readLiveQuickEntry();
      }
    }
  }

  Future<void> updateWalnutSettings(Future<void> Function() update) async {
    try {
      await update();
    } catch (_) {
      notify('无法保存或读取核桃设置');
    }
  }

  void openWalnutOrchard() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: WalnutOrchardPage.routeName),
        builder: (_) => WalnutOrchardPage(pet: walnut),
      ),
    );
  }

  Future<void> showWalnutGrowth() => showDialog<void>(
    context: context,
    builder: (dialog) {
      final stage = walnut.stage;
      final next = stage.next;
      return AlertDialog(
        title: Text('核桃 · ${stage.label}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(dimension: 96, child: WalnutArt(stage: stage)),
            const SizedBox(height: 12),
            Text('累计记账 ${walnut.count} 笔'),
            Text('好感度 ${walnut.affection} · 成长值 ${walnut.growth}'),
            const SizedBox(height: 8),
            if (next != null) ...[
              LinearProgressIndicator(
                value: walnut.growth / next.threshold,
                semanticsLabel: '成长进度',
              ),
              const SizedBox(height: 8),
              Text('还差 ${next.threshold - walnut.growth} 点就能${next.label}'),
            ] else
              const Text('已经长成大树，可以去果园种下'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('关闭'),
          ),
        ],
      );
    },
  );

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
            profile
                ? '我的'
                : stats
                ? '统计'
                : '核记账',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            if (!profile)
              TextButton.icon(
                onPressed: enabled ? importFile : null,
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('导入账单'),
              ),
            PopupMenuButton<String>(
              tooltip: '账本菜单',
              enabled: !busy && !loading && walnut.ready,
              onSelected: (value) {
                if (value == 'island') {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const ForestIslandPage()),
                  );
                }
                if (value == 'growth') showWalnutGrowth();
                if (value == 'orchard') openWalnutOrchard();
                if (value == 'system-pet') showSystemPetSettings();
                if (value == 'live-pet') showLiveActivitySettings();
                if (value == 'pet') {
                  updateWalnutSettings(
                    () => walnut.setVisible(!walnut.visible),
                  );
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'island', child: Text('森林小岛')),
                if (supportsLiveActivity)
                  const PopupMenuItem(
                    value: 'live-pet',
                    child: Text('灵动岛与锁屏核桃'),
                  ),
                if (supportsSystemOverlay)
                  const PopupMenuItem(
                    value: 'system-pet',
                    child: Text('跨 App 悬浮'),
                  ),
                if (walnut.ready)
                  const PopupMenuItem(value: 'orchard', child: Text('核桃果园')),
                if (walnut.ready && walnut.orchard.active) ...[
                  const PopupMenuItem(value: 'growth', child: Text('核桃成长')),
                  PopupMenuItem(
                    value: 'pet',
                    child: Text(walnut.visible ? '隐藏核桃' : '显示核桃'),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 8),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: profile
              ? 2
              : stats
              ? 1
              : 0,
          onDestinationSelected: (value) => setState(() {
            profile = value == 2;
            if (!profile) stats = value == 1;
          }),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              label: '明细',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded),
              label: '统计',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              label: '我的',
            ),
          ],
        ),
        floatingActionButton: !profile && !stats && enabled
            ? FloatingActionButton.extended(
                heroTag: null,
                onPressed: edit,
                icon: const Icon(Icons.add),
                label: const Text('记一笔'),
              )
            : null,
        body: IndexedStack(
          index: profile ? 1 : 0,
          children: [
            WalnutOverlay(
              progress: walnut,
              active:
                  !profile &&
                  enabled &&
                  (ModalRoute.isCurrentOf(context) ?? true),
              onTap: () => updateWalnutSettings(walnut.interact),
              onQuickEntry: edit,
              onDock: (left, fraction) =>
                  updateWalnutSettings(() => walnut.dock(left, fraction)),
              child: StardewPaperBackground(
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : loadFailed
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(loadError ?? '无法读取账本'),
                            TextButton(
                              onPressed: load,
                              child: const Text('重试'),
                            ),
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
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  4,
                                  16,
                                  12,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: Column(
                                    children: [
                                      if (busy) const LinearProgressIndicator(),
                                      if (!stats && walnut.ready) ...[
                                        WalnutHomeBanner(
                                          pet: walnut,
                                          onOpenOrchard: openWalnutOrchard,
                                          onOpenChat: enabled
                                              ? openWalnutChat
                                              : null,
                                        ),
                                        const SizedBox(height: 8),
                                      ],
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          IconButton(
                                            tooltip: '上个月',
                                            onPressed: () => changeMonth(-1),
                                            icon: const Icon(
                                              Icons.chevron_left,
                                            ),
                                          ),
                                          Flexible(
                                            child: TextButton.icon(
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
                                          ),
                                          IconButton(
                                            tooltip: '下个月',
                                            onPressed: () => changeMonth(1),
                                            icon: const Icon(
                                              Icons.chevron_right,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (stats) ...[
                                        const SizedBox(height: 12),
                                        PeriodSummary(
                                          rows: statisticsPeriodRows(
                                            entries,
                                            month,
                                            annual: annualStats,
                                          ),
                                          label: annualStats
                                              ? '${month.year} 年结余'
                                              : '本月结余',
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              if (stats)
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    24,
                                  ),
                                  sliver: SliverToBoxAdapter(
                                    child: StatsContent(
                                      all: entries,
                                      month: month,
                                      income: income,
                                      annual: annualStats,
                                      onPeriodChanged: (value) => setState(() {
                                        annualStats = value;
                                        income = false;
                                      }),
                                      onIncome: (v) =>
                                          setState(() => income = v),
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
                                          entries.isEmpty
                                              ? '开始记录第一笔账单'
                                              : '这个月还没有账单',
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
                                            onPressed: enabled
                                                ? importFile
                                                : null,
                                            child: const Text('从文件导入'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    96,
                                  ),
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (showDate)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    6,
                                                    14,
                                                    6,
                                                    6,
                                                  ),
                                              child: Text(
                                                dayLabel(item.date),
                                                style: const TextStyle(
                                                  color: ledgerMuted,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          const SizedBox(height: 4),
                                          StardewPanel(
                                            padding: EdgeInsets.zero,
                                            onTap: enabled
                                                ? () => edit(item)
                                                : null,
                                            child: ListTile(
                                              leading: CircleAvatar(
                                                backgroundColor: color
                                                    .withValues(alpha: .09),
                                                foregroundColor: color,
                                                child: Icon(
                                                  categoryIcon(
                                                    item.category,
                                                    income: item.income,
                                                  ),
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
                                                        if (item
                                                            .note
                                                            .isNotEmpty)
                                                          item.note,
                                                      ].join(' · '),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                              trailing: Text(
                                                '${item.income ? '+' : '-'}${money(item.cents)}',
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
            ),
            ProfilePage(
              readLocal: readLocal,
              mergeServerBills: mergeServerBills,
              onRecurring: openRecurring,
            ),
          ],
        ),
      ),
    );
  }
}
