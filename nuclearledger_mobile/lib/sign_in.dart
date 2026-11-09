import 'package:flutter/material.dart';

import 'backend.dart';

class SignIn extends StatefulWidget {
  const SignIn({super.key, this.createBackend = LedgerBackend.configured});

  final LedgerBackend Function() createBackend;

  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final username = TextEditingController();
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool submitting = false;
  bool register = false;
  String? error;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (submitting || !form.currentState!.validate()) return;
    setState(() {
      submitting = true;
      error = null;
    });
    LedgerBackend? api;
    try {
      api = widget.createBackend();
      await api.login(username.text.trim(), password.text, register: register);
      if (!mounted) return;
      Navigator.pop(context, api);
      api = null; // The account page now owns the connection.
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = '登录失败，请检查后端地址');
    } finally {
      api?.close();
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(register ? '创建账户' : '账号登录')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text('使用账号登录，即可选择把本机账单上传到服务器。'),
              const SizedBox(height: 18),
              TextFormField(
                controller: username,
                enabled: !submitting,
                autocorrect: false,
                decoration: const InputDecoration(labelText: '用户名'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? '请输入用户名' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: password,
                enabled: !submitting,
                obscureText: true,
                decoration: const InputDecoration(labelText: '密码'),
                onFieldSubmitted: (_) => submit(),
                validator: (v) => v == null || v.isEmpty
                    ? '请输入密码'
                    : register && v.length < 6
                    ? '密码至少 6 位'
                    : null,
              ),
              const SizedBox(height: 16),
              if (error case final message?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: Text(
                  submitting
                      ? '正在连接…'
                      : register
                      ? '注册并登录'
                      : '登录',
                ),
              ),
              TextButton(
                onPressed: submitting
                    ? null
                    : () => setState(() {
                        register = !register;
                        error = null;
                      }),
                child: Text(register ? '已有账户，返回登录' : '没有账户？注册'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
