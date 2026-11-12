import 'package:flutter/material.dart';

import 'account_session.dart';
import 'backend.dart';
import 'ledger.dart';
import 'ledger_theme.dart';
import 'monthly_budget.dart';
import 'sign_in.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.readLocal,
    this.onRecurring,
    this.budgetCents,
    this.onBudgetChanged,
    this.mergeServerBills,
    this.sessionStore = const SecureAccountSessionStore(),
    this.createBackend = LedgerBackend.configured,
  });

  final Future<List<Entry>> Function() readLocal;
  final VoidCallback? onRecurring;
  final int? budgetCents; // null = 未设置
  final ValueChanged<int>? onBudgetChanged; // 0 = 清除
  final Future<int> Function(List<Entry>)? mergeServerBills;
  final AccountSessionStore sessionStore;
  final LedgerBackend Function() createBackend;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  LedgerBackend? api;
  bool loading = true;
  bool busy = false;
  String? status;

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    final candidate = widget.createBackend();
    try {
      candidate.session = await widget.sessionStore.read(
        candidate.sessionScope,
      );
      if (mounted && candidate.session != null) api = candidate;
    } catch (_) {
      if (mounted) status = '无法读取上次登录，请重新登录。';
    } finally {
      if (api != candidate) candidate.close();
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    api?.close();
    super.dispose();
  }

  Future<void> signIn() async {
    final signedIn = await Navigator.of(context).push<LedgerBackend>(
      MaterialPageRoute(
        builder: (_) => SignIn(createBackend: widget.createBackend),
      ),
    );
    if (signedIn == null) return;
    if (!mounted) {
      signedIn.close();
      return;
    }
    final session = signedIn.session;
    if (session == null) {
      signedIn.close();
      return;
    }
    setState(() {
      api = signedIn;
      busy = true;
      status = null;
    });
    try {
      await widget.sessionStore.write(signedIn.sessionScope, session);
    } catch (_) {
      if (mounted) setState(() => status = '本次已登录，但设备未能保存登录状态。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted) await upload(afterLogin: true);
  }

  Future<void> signOut() async {
    final current = api;
    if (current == null || busy) return;
    setState(() => busy = true);
    try {
      await widget.sessionStore.clear(current.sessionScope);
      current.close();
      if (mounted) {
        setState(() {
          api = null;
          status = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => status = '无法清除登录状态，请重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> syncBills() async {
    final current = api;
    final merge = widget.mergeServerBills;
    if (current == null || current.session == null || merge == null || busy) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('从服务器同步账单？'),
        content: const Text('将当前账号的账单合并到这台设备，重复记录会跳过。本机原有账单会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('开始同步'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy || api != current) return;
    setState(() {
      busy = true;
      status = '正在读取服务器账单…';
    });
    try {
      final rows = await current.entries();
      if (!mounted) return;
      final added = await merge(rows);
      if (mounted) {
        setState(() {
          status = rows.isEmpty
              ? '服务器没有可同步的账单。'
              : '已同步 $added 笔到本机，跳过 ${rows.length - added} 笔重复账单。';
        });
      }
    } on ApiError catch (error) {
      if (error.expired) {
        current.close();
        if (mounted) {
          setState(() {
            api = null;
            status = '登录已失效，请重新登录。本地账单仍可使用。';
          });
        }
        try {
          await widget.sessionStore.clear(current.sessionScope);
        } catch (_) {
          // A later sign-in can replace the rejected token.
        }
      } else if (mounted) {
        setState(() => status = '同步未完成：${error.message}');
      }
    } catch (_) {
      if (mounted) setState(() => status = '同步未完成，请稍后重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> upload({bool afterLogin = false}) async {
    final current = api;
    if (current?.session == null || busy) return;
    setState(() => busy = true);
    try {
      final rows = await widget.readLocal();
      if (!mounted) return;
      if (rows.isEmpty) {
        if (!afterLogin) setState(() => status = '本地还没有可上传的账单。');
        return;
      }
      if (afterLogin) {
        if (ModalRoute.of(context)?.isCurrent != true) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('上传本地账单？'),
            content: Text('这台设备有 ${rows.length} 笔账单。你可以现在上传，也可以继续只保存在本机。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('暂不上传'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('选择账户'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      final accounts = await current!.accounts();
      if (!mounted) return;
      if (accounts.isEmpty) throw const ApiError('服务器账号下没有可保存账单的账户。');
      final account = await showDialog<LedgerAccount>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: Text('选择保存账户 · ${rows.length} 笔'),
          children: [
            for (final account in accounts)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, account),
                child: Text(account.name),
              ),
          ],
        ),
      );
      if (!mounted || account == null) return;
      final result = await current.importEntries(
        rows,
        account.id,
        dedupeAcrossAccounts: true,
        onProgress: (saved, pending) {
          if (mounted) setState(() => status = '正在上传 $saved / $pending 笔');
        },
      );
      if (result.error case final error?) {
        if (error.expired) throw error;
        if (mounted) {
          setState(
            () => status = '已保存 ${result.saved} 笔，上传中断：${error.message}。可重试。',
          );
        }
      } else if (mounted) {
        setState(
          () => status = '已保存 ${result.saved} 笔，跳过 ${result.skipped} 笔重复记录。',
        );
      }
    } on ApiError catch (error) {
      if (error.expired && current != null) {
        current.close();
        if (mounted) {
          setState(() {
            api = null;
            status = '登录已失效，请重新登录。本地账单仍可使用。';
          });
        }
        try {
          await widget.sessionStore.clear(current.sessionScope);
        } catch (_) {
          // A later sign-in can replace the rejected token.
        }
      } else if (mounted) {
        setState(() => status = '上传未完成：${error.message}');
      }
    } catch (_) {
      if (mounted) setState(() => status = '上传未完成，请稍后重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = api?.session?.username;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              color: ledgerSheet,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      username ?? '我的账号',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      loading
                          ? '正在读取登录状态…'
                          : username == null
                          ? '登录后可把本地账单保存到服务器。'
                          : '已登录 · 账单仍以本机为准。',
                    ),
                    if (!loading && username == null) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: busy ? null : signIn,
                        child: const Text('登录或注册'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.onRecurring case final open?) ...[
              const SizedBox(height: 12),
              Card(
                color: ledgerSheet,
                child: ListTile(
                  onTap: open,
                  leading: const Icon(
                    Icons.event_repeat_rounded,
                    color: ledgerGreen,
                  ),
                  title: const Text('周期账单'),
                  subtitle: const Text('每月固定收入和支出'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              color: ledgerSheet,
              child: ListTile(
                onTap: () async {
                  final result = await showMonthlyBudgetDialog(
                    context,
                    currentCents: widget.budgetCents,
                  );
                  if (result != null) widget.onBudgetChanged?.call(result);
                },
                leading: const Icon(
                  Icons.savings_outlined,
                  color: ledgerGreen,
                ),
                title: const Text('月预算'),
                subtitle: Text(
                  widget.budgetCents == null
                      ? '未设置'
                      : '每月 ${money(widget.budgetCents!)}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            if (username != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy ? null : upload,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('上传本地账单'),
              ),
              if (widget.mergeServerBills != null)
                OutlinedButton.icon(
                  onPressed: busy ? null : syncBills,
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('同步账单'),
                ),
              TextButton(
                onPressed: busy ? null : signOut,
                child: const Text('退出登录'),
              ),
            ],
            if (status case final text?) ...[
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(text)),
            ],
          ],
        ),
      ),
    );
  }
}
