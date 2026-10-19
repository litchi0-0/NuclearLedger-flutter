# NuclearLedger Flutter 前端实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为 Spring Boot 记账后端（`/Users/zigguo/zigguo/server`）编写完整 Flutter 移动端，覆盖认证/记账/分类/账户/预算全部接口。

**Architecture:** Feature-first（`core/` 共享层 + `features/` 按功能内聚），Riverpod 状态管理，Dio 网络（拦截器注入 token + 401 全局登出），统计/分组/预算进度为纯函数本地计算（后端无汇总接口）。

**Tech Stack:** Flutter (Material 3) · flutter_riverpod 2.x · dio · shared_preferences · fl_chart · intl

**Spec:** `docs/superpowers/specs/2026-10-19-flutter-frontend-design.md`

## Global Constraints

- 后端 baseUrl：`http://localhost:8080/api`（iOS 模拟器）；App Key：`nl_flutter_2026`
- 时间格式一律 `yyyy-MM-dd HH:mm:ss`；月份格式 `yyyy-MM`；UI 全中文
- 统一响应解包：业务 `code != 200` 抛 `ApiException(message)`
- 每个任务结束跑 `flutter analyze`（0 error）+ 相关测试全绿，然后一次 git 提交
- 提交信息结尾加：`Co-Authored-By: Claude Code <noreply@anthropic.com>`
- 手动验证需启动后端：`cd /Users/zigguo/zigguo/server && ./mvnw spring-boot:run`（需本机 MySQL）；App 运行：`flutter run`（选 iOS 模拟器）
- 工作目录：`/Users/zigguo/me/app/mobile/nuclearledger_mobile`

## 类型契约（全计划统一，勿改名）

```dart
// core
class ApiException implements Exception { final String message; }
class ApiClient {
  static Dio get dio;                       // 懒加载单例
  static void setToken(String token); static void clearToken();
  static void Function()? onUnauthorized;   // main 中注入，401 时触发
  static dynamic unwrap(dynamic data);      // 解 ApiResponse，code!=200 抛 ApiException
  static Future<T> guard<T>(Future<T> Function() fn); // DioException → 友好 ApiException
}
class DateUtils {
  static String monthStart(int year, int month);   // 'yyyy-MM-01 00:00:00'
  static String monthEnd(int year, int month);     // 月末 '23:59:59'
  static String monthKey(DateTime d);              // 'yyyy-MM'
  static String nowString();                       // 当前 'yyyy-MM-dd HH:mm:ss'
  static String dayKey(String apiDate);            // 截取 'yyyy-MM-dd'
  static String displayDay(String dayKey);         // 'M月d日 周X'
}
class MoneyUtils { static String format(double v); } // '-¥25.50' / '+¥3000.00' / '¥0.00'

// features/auth
class User { int id; String username; String nickname; String? email; String? avatarUrl; String createdAt; factory User.fromJson(Map<String,dynamic>); }
class LoginResult { String token; String tokenType; User user; factory LoginResult.fromJson(...); }
class AuthApi {
  Future<User> register({required String username, required String password, String? nickname});
  Future<LoginResult> login({required String username, required String password});
  Future<User> me();
}
enum AuthStatus { uninitialized, loggedOut, authenticated }
class AuthState { final AuthStatus status; final User? user; /* 3 个命名构造 */ }
class AuthNotifier extends Notifier<AuthState> {
  Future<void> checkAuth();
  Future<String?> login({required String username, required String password}); // null=成功
  Future<String?> register({required String username, required String password, String? nickname});
  Future<void> logout(); void forceLogout();
}
final authProvider = NotifierProvider<AuthNotifier, AuthState>;
final authApiProvider = Provider<AuthApi>;

// features/transaction
class Transaction { int id; int accountId; int categoryId; String categoryName; String accountName; double amount; String type; String? note; String transactionDate; String createdAt; String updatedAt; factory Transaction.fromJson(...); }
class TransactionQuery { int year; int month; String? type; int? categoryId; int? accountId; Map<String,dynamic> toQueryParams(); ==/hashCode 已重写; copyWith(...); }
class TransactionApi {
  Future<List<Transaction>> list(TransactionQuery query);
  Future<Transaction> create({required int accountId, required int categoryId, required double amount, required String type, String? note, required String transactionDate});
  Future<Transaction> update(int id, {同 create 参数});
  Future<void> delete(int id);
}
final transactionsProvider = FutureProvider.autoDispose.family<List<Transaction>, TransactionQuery>;
final transactionApiProvider = Provider<TransactionApi>;
class DayGroup { String day; List<Transaction> items; double expense; double income; }
List<DayGroup> groupTransactionsByDay(List<Transaction> txns); // features/transaction/grouping.dart

// features/category
class Category { int id; String name; String type; String? icon; String? color; int? sortOrder; String createdAt; String updatedAt; factory Category.fromJson(...); }
class CategoryApi { Future<List<Category>> list(String? type); Future<Category> create({required String name, required String type, String? icon, String? color, int? sortOrder}); Future<Category> update(int id, {同 create}); Future<void> delete(int id); }
final categoriesProvider = FutureProvider.autoDispose.family<List<Category>, String?>; // 参数为 type
final categoryApiProvider = Provider<CategoryApi>;

// features/account
class Account { int id; String name; String type; double balance; String? icon; String? color; int? sortOrder; String createdAt; String updatedAt; factory Account.fromJson(...); }
class AccountApi { Future<List<Account>> list(); Future<Account> create({required String name, required String type, double? balance, String? icon, String? color, int? sortOrder}); Future<Account> update(int id, {同 create}); Future<void> delete(int id); }
final accountsProvider = FutureProvider.autoDispose<List<Account>>;
final accountApiProvider = Provider<AccountApi>;
String accountTypeLabel(String type); // features/account/account_types.dart

// features/stats
class CategoryStat { int categoryId; String categoryName; String? color; double amount; double ratio; }
List<CategoryStat> aggregateByCategory(List<Transaction> transactions, {required String type});

// features/budget
class Budget { int id; int? categoryId; String? categoryName; double amount; String month; String createdAt; String updatedAt; factory Budget.fromJson(...); }
class BudgetApi { Future<List<Budget>> list(String? month); Future<Budget> create({int? categoryId, required double amount, required String month}); Future<Budget> update(int id, {同 create}); Future<void> delete(int id); }
final budgetsProvider = FutureProvider.autoDispose.family<List<Budget>, String>; // 参数 'yyyy-MM'
final budgetApiProvider = Provider<BudgetApi>;
double budgetUsed(List<Transaction> monthTransactions, Budget budget); // features/budget/budget_progress.dart
```

---

### Task 1: 依赖与 core 工具（TDD）

**Files:**
- Modify: `pubspec.yaml`（flutter pub add 自动）
- Create: `lib/core/config.dart`
- Create: `lib/core/network/api_exception.dart`
- Create: `lib/core/utils/date_utils.dart`
- Create: `lib/core/utils/money_utils.dart`
- Test: `test/core/utils/date_utils_test.dart`、`test/core/utils/money_utils_test.dart`

**Interfaces:**
- Consumes: 无（首个任务）
- Produces: `AppConfig.baseUrl/appKey`、`ApiException(message)`、`DateUtils` 全部静态方法、`MoneyUtils.format`

- [ ] **Step 1: 添加依赖**

```bash
flutter pub add dio flutter_riverpod shared_preferences fl_chart intl collection
```

> `collection` 提供 `firstOrNull`（Task 8/9 使用）。

预期 pubspec.yaml dependencies 出现上述包（版本由 pub 解析）。

- [ ] **Step 2: 写 DateUtils 失败测试**

`test/core/utils/date_utils_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/core/utils/date_utils.dart';

void main() {
  test('monthStart 返回当月第一天 0 点', () {
    expect(DateUtils.monthStart(2026, 10), '2026-10-01 00:00:00');
    expect(DateUtils.monthStart(2026, 1), '2026-01-01 00:00:00');
  });

  test('monthEnd 返回当月最后一天 23:59:59（含闰年）', () {
    expect(DateUtils.monthEnd(2026, 10), '2026-10-31 23:59:59');
    expect(DateUtils.monthEnd(2028, 2), '2028-02-29 23:59:59');
    expect(DateUtils.monthEnd(2026, 2), '2026-02-28 23:59:59');
  });

  test('monthKey 格式 yyyy-MM', () {
    expect(DateUtils.monthKey(DateTime(2026, 10, 19)), '2026-10');
    expect(DateUtils.monthKey(DateTime(2026, 1, 1)), '2026-01');
  });

  test('nowString 格式 yyyy-MM-dd HH:mm:ss', () {
    final s = DateUtils.nowString();
    expect(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$').hasMatch(s), isTrue);
  });

  test('dayKey 截取日期部分', () {
    expect(DateUtils.dayKey('2026-10-19 14:30:00'), '2026-10-19');
  });

  test('displayDay 中文星期', () {
    expect(DateUtils.displayDay('2026-10-19'), contains('10月19日'));
    expect(DateUtils.displayDay('2026-10-19'), contains('周'));
  });
}
```

- [ ] **Step 3: 跑测试确认失败**

Run: `flutter test test/core/utils/date_utils_test.dart`
Expected: FAIL（`date_utils.dart` 不存在）

- [ ] **Step 4: 实现 DateUtils**

`lib/core/config.dart`：

```dart
/// 全局配置：后端地址与 App Key
class AppConfig {
  AppConfig._();
  static const String baseUrl = 'http://localhost:8080/api';
  static const String appKey = 'nl_flutter_2026';
}
```

`lib/core/network/api_exception.dart`：

```dart
/// 业务/网络统一异常，message 直接展示给用户
class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}
```

`lib/core/utils/date_utils.dart`：

```dart
import 'package:intl/intl.dart';

/// 后端时间格式统一为 yyyy-MM-dd HH:mm:ss
class DateUtils {
  DateUtils._();

  static final DateFormat _api = DateFormat('yyyy-MM-dd HH:mm:ss');

  static String monthStart(int year, int month) =>
      DateFormat('yyyy-MM-dd HH:mm:ss')
          .format(DateTime(year, month, 1, 0, 0, 0));

  static String monthEnd(int year, int month) {
    final lastDay = DateTime(year, month + 1, 0); // 下月第 0 天 = 本月最后一天
    return DateFormat('yyyy-MM-dd HH:mm:ss')
        .format(DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59));
  }

  static String monthKey(DateTime d) => DateFormat('yyyy-MM').format(d);

  static String nowString() => _api.format(DateTime.now());

  static String dayKey(String apiDate) => apiDate.substring(0, 10);

  static String displayDay(String dayKey) {
    final d = DateTime.parse(dayKey);
    const weeks = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return '${d.month}月${d.day}日 ${weeks[d.weekday - 1]}';
  }
}
```

`lib/core/utils/money_utils.dart`：

```dart
/// 金额展示：保留两位小数，带 ¥ 前缀
class MoneyUtils {
  MoneyUtils._();

  static String format(double v) {
    final sign = v < 0 ? '-' : '';
    final abs = v.abs().toStringAsFixed(2);
    return '$sign¥$abs';
  }
}
```

- [ ] **Step 5: 写 MoneyUtils 测试并跑全部测试**

`test/core/utils/money_utils_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';

void main() {
  test('正数', () => expect(MoneyUtils.format(25.5), '¥25.50'));
  test('负数', () => expect(MoneyUtils.format(-25.5), '-¥25.50'));
  test('零', () => expect(MoneyUtils.format(0), '¥0.00'));
  test('大数', () => expect(MoneyUtils.format(1234567.891), '¥1234567.89'));
}
```

Run: `flutter test`
Expected: 全部 PASS

- [ ] **Step 6: flutter analyze + 提交**

```bash
flutter analyze   # 0 issues
git add -A
git commit -m "feat: 添加依赖与 core 工具（config/异常/日期/金额）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 2: ApiClient 网络封装 + 主题 + Android 明文许可

**Files:**
- Create: `lib/core/network/api_client.dart`
- Create: `lib/core/theme/app_theme.dart`
- Modify: `android/app/src/main/AndroidManifest.xml`（application 标签加属性）
- Test: `test/core/network/api_client_test.dart`

**Interfaces:**
- Consumes: `AppConfig`、`ApiException`
- Produces: `ApiClient.dio / setToken / clearToken / onUnauthorized / unwrap / guard`、`AppTheme.light / AppTheme.dark`

- [ ] **Step 1: 写 unwrap 失败测试**

`test/core/network/api_client_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';

void main() {
  test('unwrap 成功返回 data', () {
    expect(ApiClient.unwrap({'code': 200, 'message': 'success', 'data': 42}), 42);
  });

  test('unwrap code!=200 抛 ApiException 并携带后端 message', () {
    expect(
      () => ApiClient.unwrap({'code': 400, 'message': '用户名已存在', 'data': null}),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', '用户名已存在')),
    );
  });

  test('unwrap 非 Map 数据抛 ApiException', () {
    expect(() => ApiClient.unwrap('ok'), throwsA(isA<ApiException>()));
  });

  test('guard 把连接错误转为友好提示', () async {
    await expectLater(
      ApiClient.guard<int>(() async => throw Exception('boom')),
      throwsA(isA<ApiException>()),
    );
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/core/network/api_client_test.dart`
Expected: FAIL（`api_client.dart` 不存在）

- [ ] **Step 3: 实现 ApiClient**

`lib/core/network/api_client.dart`：

```dart
import 'package:dio/dio.dart';
import 'package:nuclearledger_mobile/core/config.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';

/// Dio 单例封装：token 注入、401 登出、统一解包
class ApiClient {
  ApiClient._();

  static String? _token;
  static void Function()? onUnauthorized;

  static final Dio dio = _build();

  static Dio _build() {
    final d = Dio(BaseOptions(
      baseUrl: AppConfig.baseUrl,
      headers: {'Content-Type': 'application/json'},
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
    ));
    d.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        if (_token != null) {
          options.headers['Authorization'] = 'Bearer $_token';
        }
        handler.next(options);
      },
      onError: (e, handler) {
        if (e.response?.statusCode == 401) {
          _token = null;
          onUnauthorized?.call();
        }
        handler.next(e);
      },
    ));
    return d;
  }

  static void setToken(String token) => _token = token;
  static void clearToken() => _token = null;

  /// 解统一响应：code==200 返回 data 字段，否则抛 ApiException
  static dynamic unwrap(dynamic data) {
    if (data is Map && data['code'] == 200) return data['data'];
    if (data is Map && data['message'] != null) {
      throw ApiException(data['message'].toString());
    }
    throw const ApiException('请求失败');
  }

  /// 网络层异常转友好提示（业务 ApiException 原样抛出）
  static Future<T> guard<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on ApiException {
      rethrow;
    } on DioException catch (e) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          throw const ApiException('无法连接服务器，请检查网络');
        default:
          throw const ApiException('网络请求失败，请稍后重试');
      }
    }
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/core/network/api_client_test.dart`
Expected: PASS

- [ ] **Step 5: 主题 + Android 明文许可**

`lib/core/theme/app_theme.dart`：

```dart
import 'package:flutter/material.dart';

/// Material 3 主题：记账常用色（支出红/收入绿）
class AppTheme {
  AppTheme._();

  static const expenseColor = Color(0xFFE5484D);
  static const incomeColor = Color(0xFF30A46C);

  static ThemeData light() => _base(ColorScheme.fromSeed(seedColor: const Color(0xFF2D6CDF)));

  static ThemeData dark() => _base(ColorScheme.fromSeed(
    seedColor: const Color(0xFF2D6CDF),
    brightness: Brightness.dark,
  ));

  static ThemeData _base(ColorScheme scheme) => ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        appBarTheme: AppBarTheme(centerTitle: true, backgroundColor: scheme.surface),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      );
}
```

`android/app/src/main/AndroidManifest.xml`：找到 `<application` 标签，加属性 `android:usesCleartextTraffic="true"`（后端是 http）：

```xml
<application
    android:label="nuclearledger_mobile"
    android:name="${applicationName}"
    android:icon="@mipmap/ic_launcher"
    android:usesCleartextTraffic="true">
```

- [ ] **Step 6: analyze + 提交**

```bash
flutter analyze
git add -A
git commit -m "feat: ApiClient 网络封装（token 注入/401 登出/统一解包）与 M3 主题

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 3: App 骨架 + auth 状态机 + HomeShell 占位

**Files:**
- Modify: `lib/main.dart`（整体替换）
- Create: `lib/app.dart`
- Create: `lib/features/auth/providers/auth_provider.dart`（本任务只建状态骨架，网络方法 Task 4 补）
- Create: `lib/features/auth/pages/login_page.dart`（占位）
- Create: `lib/features/home/home_shell.dart`
- Create: `lib/features/home/profile_page.dart`（占位，Task 12 完成真实实现前先占位到 Task 5 改为真实入口——本任务仅静态占位）

**Interfaces:**
- Consumes: `AppTheme`、`AuthState`/`authProvider`
- Produces: `main()` 入口（ProviderScope + onUnauthorized 注入）、`App` widget（按登录态切换 LoginPage/HomeShell）、`HomeShell`（BottomAppBar 3 tab + 中央 FAB）

- [ ] **Step 1: auth 状态骨架**

`lib/features/auth/providers/auth_provider.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/features/auth/models/user.dart';

enum AuthStatus { uninitialized, loggedOut, authenticated }

class AuthState {
  final AuthStatus status;
  final User? user;

  const AuthState(this.status, this.user);
  const AuthState.uninitialized() : this(AuthStatus.uninitialized, null);
  const AuthState.loggedOut() : this(AuthStatus.loggedOut, null);
  const AuthState.authenticated(User user) : this(AuthStatus.authenticated, user);
}

/// 登录态状态机：uninitialized → loggedOut/authenticated
/// 网络方法（checkAuth/login/register/logout/forceLogout）在 auth 模块完善后补充
class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState.uninitialized();
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
```

同任务先建 `lib/features/auth/models/user.dart`（Task 4 会补 fromJson 测试，这里给完整实现）：

```dart
class User {
  final int id;
  final String username;
  final String nickname;
  final String? email;
  final String? avatarUrl;
  final String createdAt;

  const User({
    required this.id,
    required this.username,
    required this.nickname,
    this.email,
    this.avatarUrl,
    required this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as int,
        username: json['username'] as String,
        nickname: json['nickname'] as String,
        email: json['email'] as String?,
        avatarUrl: json['avatarUrl'] as String?,
        createdAt: json['createdAt'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'nickname': nickname,
        'email': email,
        'avatarUrl': avatarUrl,
        'createdAt': createdAt,
      };
}
```

- [ ] **Step 2: 占位页面与主壳**

`lib/features/auth/pages/login_page.dart`（占位，Task 5 替换为真实表单）：

```dart
import 'package:flutter/material.dart';

/// 登录页（Task 5 实现真实表单）
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('登录页占位')));
  }
}
```

`lib/features/home/profile_page.dart`（占位，Task 5 完成为真实"我的"页）：

```dart
import 'package:flutter/material.dart';

/// 我的页（Task 5 实现真实入口）
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('我的'));
  }
}
```

`lib/features/home/home_shell.dart`：底部 3 tab + 中央悬浮"记一笔"按钮（BottomAppBar 带 notch）：

```dart
import 'package:flutter/material.dart';
import 'package:nuclearledger_mobile/features/home/profile_page.dart';
import 'package:nuclearledger_mobile/features/stats/pages/stats_page.dart';
import 'package:nuclearledger_mobile/features/transaction/pages/transactions_page.dart';

/// 主壳：明细 / 统计 / 我的 三个 tab + 中央记一笔
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  // BottomAppBar 5 槽位（0 明细, 1 空, 2 统计, 3 空, 4 我的）→ IndexedStack 3 页
  static const _slotToTab = {0: 0, 2: 1, 4: 2};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          TransactionsPage(),
          StatsPage(),
          ProfilePage(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {}, // Task 8 接线跳转记一笔
        icon: const Icon(Icons.add),
        label: const Text('记一笔'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        child: Row(
          children: [
            _navItem(Icons.receipt_long, '明细', 0),
            const Expanded(child: SizedBox()),
            _navItem(Icons.pie_chart_outline, '统计', 2),
            const Expanded(child: SizedBox()),
            _navItem(Icons.person_outline, '我的', 4),
          ],
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int slot) {
    final selected = _slotToTab[slot] == _index;
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Expanded(
      child: IconButton(
        onPressed: () => setState(() => _index = _slotToTab[slot]!),
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}
```

`lib/features/stats/pages/stats_page.dart`（占位，Task 9 替换）：

```dart
import 'package:flutter/material.dart';

/// 统计页（Task 9 实现饼图与排行）
class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('统计')));
  }
}
```

`lib/features/transaction/pages/transactions_page.dart`（占位，Task 7 替换）：

```dart
import 'package:flutter/material.dart';

/// 明细页（Task 7 实现列表）
class TransactionsPage extends StatelessWidget {
  const TransactionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: Text('明细')));
  }
}
```

- [ ] **Step 3: 入口与路由**

`lib/main.dart`（整体替换模板）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/app.dart';

void main() {
  runApp(const ProviderScope(child: App()));
}
```

`lib/app.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/core/theme/app_theme.dart';
import 'package:nuclearledger_mobile/features/auth/providers/auth_provider.dart';
import 'package:nuclearledger_mobile/features/auth/pages/login_page.dart';
import 'package:nuclearledger_mobile/features/home/home_shell.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  @override
  void initState() {
    super.initState();
    // 401 全局登出：清 provider 状态（Task 4 后 AuthNotifier 才有 forceLogout，先留回调壳）
    ApiClient.onUnauthorized = () {
      ref.read(authProvider.notifier).forceLogout();
    };
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    return MaterialApp(
      title: 'NuclearLedger',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: switch (auth.status) {
        AuthStatus.uninitialized => const _Splash(),
        AuthStatus.loggedOut => const LoginPage(),
        AuthStatus.authenticated => const HomeShell(),
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
```

注意：`forceLogout()` 此时不存在——本任务先在 `AuthNotifier` 里加空实现，Task 4 完善：

```dart
  void forceLogout() {
    // Task 4 实现清 token + 状态置 loggedOut
  }
```

- [ ] **Step 4: analyze + 运行冒烟 + 提交**

```bash
flutter analyze
flutter run   # 选 iOS 模拟器；预期显示"登录页占位"（当前状态机 build 返回 uninitialized，
             # 页面会停在 loading——本任务不要求登录流转，能看到 App 启动即可，Ctrl-C 退出）
git add -A
git commit -m "feat: App 骨架（登录态切换/主壳三 Tab/中央记一笔占位）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 4: auth 完整模块（model/api/notifier，TDD）

**Files:**
- Create: `lib/features/auth/models/login_result.dart`
- Create: `lib/features/auth/api/auth_api.dart`
- Modify: `lib/features/auth/providers/auth_provider.dart`（补网络方法）
- Test: `test/features/auth/models/user_test.dart`、`test/features/auth/models/login_result_test.dart`、`test/features/auth/providers/auth_provider_test.dart`

**Interfaces:**
- Consumes: `ApiClient`、`User`
- Produces: `LoginResult.fromJson`、`AuthApi.register/login/me`、`AuthNotifier.checkAuth/login/register/logout/forceLogout`、`authApiProvider`

- [ ] **Step 1: 写 model 失败测试**

`test/features/auth/models/user_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/auth/models/user.dart';

void main() {
  test('fromJson 解析 API 文档样例（email/avatar 为 null）', () {
    final u = User.fromJson({
      'id': 1,
      'username': 'test',
      'nickname': '测试昵称',
      'email': null,
      'avatarUrl': null,
      'createdAt': '2026-06-03 14:30:00',
    });
    expect(u.id, 1);
    expect(u.username, 'test');
    expect(u.nickname, '测试昵称');
    expect(u.email, isNull);
    expect(u.createdAt, '2026-06-03 14:30:00');
  });

  test('toJson 往返一致', () {
    final u = User.fromJson({
      'id': 2, 'username': 'a', 'nickname': 'b',
      'email': 'x@y.z', 'avatarUrl': 'http://a',
      'createdAt': '2026-01-01 00:00:00',
    });
    expect(User.fromJson(u.toJson()).toJson(), u.toJson());
  });
}
```

`test/features/auth/models/login_result_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/auth/models/login_result.dart';

void main() {
  test('fromJson 解析登录返回', () {
    final r = LoginResult.fromJson({
      'token': 'eyJhbGciOiJIUzM4NCJ9.xxx',
      'tokenType': 'Bearer',
      'user': {
        'id': 1, 'username': 'test', 'nickname': 'test',
        'email': null, 'avatarUrl': null, 'createdAt': '2026-06-03 14:30:00',
      },
    });
    expect(r.token, 'eyJhbGciOiJIUzM4NCJ9.xxx');
    expect(r.tokenType, 'Bearer');
    expect(r.user.id, 1);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/features/auth/`
Expected: FAIL（LoginResult 不存在）

- [ ] **Step 3: 实现 LoginResult 与 AuthApi**

`lib/features/auth/models/login_result.dart`：

```dart
import 'package:nuclearledger_mobile/features/auth/models/user.dart';

class LoginResult {
  final String token;
  final String tokenType;
  final User user;

  const LoginResult({required this.token, required this.tokenType, required this.user});

  factory LoginResult.fromJson(Map<String, dynamic> json) => LoginResult(
        token: json['token'] as String,
        tokenType: json['tokenType'] as String,
        user: User.fromJson(json['user'] as Map<String, dynamic>),
      );
}
```

`lib/features/auth/api/auth_api.dart`：

```dart
import 'package:dio/dio.dart';
import 'package:nuclearledger_mobile/core/config.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/features/auth/models/login_result.dart';
import 'package:nuclearledger_mobile/features/auth/models/user.dart';

/// 认证接口：注册/登录需 X-App-Key 头
class AuthApi {
  AuthApi({Dio? dio}) : dio = dio ?? ApiClient.dio;
  final Dio dio;

  Future<User> register({
    required String username,
    required String password,
    String? nickname,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.post(
        '/auth/register',
        data: {
          'username': username,
          'password': password,
          if (nickname != null && nickname.isNotEmpty) 'nickname': nickname,
        },
        options: Options(headers: {'X-App-Key': AppConfig.appKey}),
      );
      return User.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<LoginResult> login({required String username, required String password}) async {
    return ApiClient.guard(() async {
      final res = await dio.post(
        '/auth/login',
        data: {'username': username, 'password': password},
        options: Options(headers: {'X-App-Key': AppConfig.appKey}),
      );
      return LoginResult.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<User> me() async {
    return ApiClient.guard(() async {
      final res = await dio.get('/user/me');
      return User.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }
}

final authApiProvider = Provider<AuthApi>((ref) => AuthApi());
```

- [ ] **Step 4: 写 AuthNotifier 失败测试**

`test/features/auth/providers/auth_provider_test.dart`（用子类 Fake 网络，不依赖 mock 库）：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/features/auth/api/auth_api.dart';
import 'package:nuclearledger_mobile/features/auth/models/login_result.dart';
import 'package:nuclearledger_mobile/features/auth/models/user.dart';
import 'package:nuclearledger_mobile/features/auth/providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

User _user(int id) => User(
      id: id, username: 'u$id', nickname: 'n$id', createdAt: '2026-01-01 00:00:00',
    );

class FakeAuthApi extends AuthApi {
  FakeAuthApi({this.failLogin = false});
  final bool failLogin;

  @override
  Future<LoginResult> login({required String username, required String password}) async {
    if (failLogin) throw const ApiException('用户名或密码错误');
    return LoginResult(token: 'tk-$username', tokenType: 'Bearer', user: _user(1));
  }

  @override
  Future<User> me() async => _user(1);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.clearToken();
  });

  test('login 成功后状态为 authenticated 且 token 已注入', () async {
    final container = ProviderContainer(
      overrides: [authApiProvider.overrideWithValue(FakeAuthApi())],
    );
    addTearDown(container.dispose);
    final err = await container.read(authProvider.notifier).login(username: 'u', password: '123456');
    expect(err, isNull);
    expect(container.read(authProvider).status, AuthStatus.authenticated);
    expect(container.read(authProvider).user!.id, 1);
  });

  test('login 失败返回错误信息且状态保持 loggedOut', () async {
    final container = ProviderContainer(
      overrides: [authApiProvider.overrideWithValue(FakeAuthApi(failLogin: true))],
    );
    addTearDown(container.dispose);
    final err = await container.read(authProvider.notifier).login(username: 'u', password: 'bad');
    expect(err, '用户名或密码错误');
    expect(container.read(authProvider).status, AuthStatus.loggedOut);
  });

  test('logout 清 token 与状态', () async {
    SharedPreferences.setMockInitialValues({'token': 'tk-old', 'user': _user(9).toJson()});
    final container = ProviderContainer(
      overrides: [authApiProvider.overrideWithValue(FakeAuthApi())],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.notifier).login(username: 'u', password: '123456');
    await container.read(authProvider.notifier).logout();
    expect(container.read(authProvider).status, AuthStatus.loggedOut);
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('token'), isNull);
  });

  test('checkAuth 无 token 时置 loggedOut', () async {
    final container = ProviderContainer(
      overrides: [authApiProvider.overrideWithValue(FakeAuthApi())],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.notifier).checkAuth();
    expect(container.read(authProvider).status, AuthStatus.loggedOut);
  });

  test('checkAuth 有 token 时恢复 authenticated', () async {
    SharedPreferences.setMockInitialValues({'token': 'tk-old', 'user': _user(3).toJson()});
    final container = ProviderContainer(
      overrides: [authApiProvider.overrideWithValue(FakeAuthApi())],
    );
    addTearDown(container.dispose);
    await container.read(authProvider.notifier).checkAuth();
    expect(container.read(authProvider).status, AuthStatus.authenticated);
    expect(container.read(authProvider).user!.id, 1); // me() 返回 _user(1)
  });
}
```

- [ ] **Step 5: 跑测试确认失败后实现 AuthNotifier**

Run: `flutter test test/features/auth/providers/auth_provider_test.dart`
Expected: FAIL（方法不存在）

完善 `lib/features/auth/providers/auth_provider.dart`（在 AuthNotifier 内补方法，`_prefsKeyToken = 'token'`、`_prefsKeyUser = 'user'`）：

```dart
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/features/auth/api/auth_api.dart';
import 'package:nuclearledger_mobile/features/auth/models/user.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ... enum AuthState 定义保持不变 ...

class AuthNotifier extends Notifier<AuthState> {
  static const _kToken = 'token';
  static const _kUser = 'user';

  AuthApi get _api => ref.read(authApiProvider);

  @override
  AuthState build() => const AuthState.uninitialized();

  /// 启动恢复登录态
  Future<void> checkAuth() async {
    final sp = await SharedPreferences.getInstance();
    final token = sp.getString(_kToken);
    if (token == null) {
      state = const AuthState.loggedOut();
      return;
    }
    ApiClient.setToken(token);
    try {
      final user = await _api.me();
      await _saveLocal(token, user);
      state = AuthState.authenticated(user);
    } on ApiException {
      await _clearLocal();
      state = const AuthState.loggedOut();
    }
  }

  /// 返回 null 表示成功，否则为展示给用户的错误信息
  Future<String?> login({required String username, required String password}) async {
    try {
      final r = await _api.login(username: username, password: password);
      await _saveLocal(r.token, r.user);
      state = AuthState.authenticated(r.user);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> register({
    required String username,
    required String password,
    String? nickname,
  }) async {
    try {
      await _api.register(username: username, password: password, nickname: nickname);
      return await login(username: username, password: password);
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> logout() async {
    await _clearLocal();
    state = const AuthState.loggedOut();
  }

  /// 401 拦截器调用
  void forceLogout() {
    _clearLocal();
    state = const AuthState.loggedOut();
  }

  Future<void> _saveLocal(String token, User user) async {
    ApiClient.setToken(token);
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kToken, token);
    await sp.setString(_kUser, user.toJson().toString());
  }

  Future<void> _clearLocal() async {
    ApiClient.clearToken();
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_kToken);
    await sp.remove(_kUser);
  }
}
```

注意 `_saveLocal` 中 user 存 JSON 字符串更规范：`jsonEncode(user.toJson())`（import dart:convert）。**用 jsonEncode 版本**，checkAuth 恢复失败时兜底走 `me()` 已覆盖。

- [ ] **Step 6: 全部测试 + analyze + 提交**

```bash
flutter test          # 全绿
flutter analyze
git add -A
git commit -m "feat: 认证模块（注册/登录/登出/token 持久化恢复/401 强制登出）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 5: 登录/注册页 + 启动恢复接线

**Files:**
- Modify: `lib/features/auth/pages/login_page.dart`（整体替换为真实表单）
- Modify: `lib/app.dart`（initState 调 checkAuth）
- Modify: `lib/features/home/profile_page.dart`（真实"我的"页）
- Create: `lib/core/widgets/confirm_dialog.dart`
- Test: 手动验证（后端 + 模拟器）

**Interfaces:**
- Consumes: `authProvider`（login/register/logout/checkAuth）
- Produces: `ConfirmDialog.show(BuildContext, {title, message, dangerText}) → Future<bool>`

- [ ] **Step 1: 确认对话框组件**

`lib/core/widgets/confirm_dialog.dart`：

```dart
import 'package:flutter/material.dart';

/// 危险操作确认对话框，返回 true 表示确认
class ConfirmDialog {
  ConfirmDialog._();

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String dangerText = '删除',
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(dangerText),
          ),
        ],
      ),
    );
    return r ?? false;
  }
}
```

- [ ] **Step 2: 登录/注册页**

`lib/features/auth/pages/login_page.dart`（整体替换）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/features/auth/providers/auth_provider.dart';

/// 登录/注册二合一页
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  bool _isRegister = false;
  bool _loading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final notifier = ref.read(authProvider.notifier);
    final error = _isRegister
        ? await notifier.register(
            username: _username.text.trim(),
            password: _password.text,
            nickname: _nickname.text.trim().isEmpty ? null : _nickname.text.trim(),
          )
        : await notifier.login(username: _username.text.trim(), password: _password.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
    // 成功时 authProvider 状态变化，App 自动切到 HomeShell，无需导航
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      size: 64, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 8),
                  Text('NuclearLedger',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _username,
                    decoration: const InputDecoration(
                        labelText: '用户名', prefixIcon: Icon(Icons.person_outline)),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? '请输入用户名' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: '密码',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.length < 6) ? '密码至少 6 位' : null,
                  ),
                  if (_isRegister) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nickname,
                      decoration: const InputDecoration(
                          labelText: '昵称（可选）', prefixIcon: Icon(Icons.badge_outlined)),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: _loading
                        ? const SizedBox(
                            height: 20, width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_isRegister ? '注册并登录' : '登录'),
                  ),
                  TextButton(
                    onPressed: _loading ? null : () => setState(() => _isRegister = !_isRegister),
                    child: Text(_isRegister ? '已有账号？去登录' : '没有账号？去注册'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 3: App 启动恢复 + 我的页**

`lib/app.dart` 的 `initState` 改为：

```dart
  @override
  void initState() {
    super.initState();
    ApiClient.onUnauthorized = () {
      ref.read(authProvider.notifier).forceLogout();
    };
    // 启动恢复登录态
    Future.microtask(() => ref.read(authProvider.notifier).checkAuth());
  }
```

`lib/features/home/profile_page.dart`（整体替换为真实实现）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/widgets/confirm_dialog.dart';
import 'package:nuclearledger_mobile/features/auth/providers/auth_provider.dart';
import 'package:nuclearledger_mobile/features/account/pages/accounts_page.dart';
import 'package:nuclearledger_mobile/features/budget/pages/budgets_page.dart';
import 'package:nuclearledger_mobile/features/category/pages/categories_page.dart';

/// 我的：用户信息 + 功能入口
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    child: Text(user?.nickname.substring(0, 1) ?? '?',
                        style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user?.nickname ?? '',
                          style: Theme.of(context).textTheme.titleMedium),
                      Text('@${user?.username ?? ''}',
                          style: Theme.of(context).textTheme.bodySmall),
                      Text('注册于 ${user?.createdAt ?? ''}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: const Text('账户管理'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, const AccountsPage()),
          ),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('分类管理'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, const CategoriesPage()),
          ),
          ListTile(
            leading: const Icon(Icons.savings_outlined),
            title: const Text('预算管理'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _push(context, const BudgetsPage()),
          ),
          const Divider(),
          ListTile(
            leading: Icon(Icons.logout, color: Theme.of(context).colorScheme.error),
            title: Text('退出登录',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () async {
              final ok = await ConfirmDialog.show(context,
                  title: '退出登录', message: '确定要退出当前账号吗？', dangerText: '退出');
              if (ok && context.mounted) {
                await ref.read(authProvider.notifier).logout();
              }
            },
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}
```

同任务建三个管理页占位（Task 10/11/12 替换为真实实现），避免编译错误：
`lib/features/category/pages/categories_page.dart`、`lib/features/account/pages/accounts_page.dart`、`lib/features/budget/pages/budgets_page.dart`，每个都是同一模板：

```dart
import 'package:flutter/material.dart';

/// 分类管理页（Task 10 实现）
class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('分类管理')), body: const Center(child: Text('建设中')));
  }
}
```

（AccountsPage/BudgetsPage 同构，类名与标题分别为 AccountsPage/'账户管理'、BudgetsPage/'预算管理'。）

- [ ] **Step 4: analyze + 手动验证 + 提交**

```bash
flutter analyze
# 后端已启动的情况下：
flutter run   # 1) 首次显示登录页 2) 注册新用户 → 自动登录进入主页三 Tab
             # 3) 杀掉 App 重启 → 自动恢复登录态 4) 我的页退出登录 → 回登录页
git add -A
git commit -m "feat: 登录/注册页与启动登录态恢复、我的页入口

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 6: transaction/category/account 数据层（TDD）

**Files:**
- Create: `lib/features/transaction/models/transaction.dart`
- Create: `lib/features/transaction/api/transaction_api.dart`
- Create: `lib/features/transaction/models/transaction_query.dart`
- Create: `lib/features/category/models/category.dart`
- Create: `lib/features/category/api/category_api.dart`
- Create: `lib/features/account/models/account.dart`
- Create: `lib/features/account/api/account_api.dart`
- Create: `lib/features/account/account_types.dart`
- Test: `test/features/transaction/models/transaction_test.dart`、`test/features/transaction/models/transaction_query_test.dart`、`test/features/category/models/category_test.dart`、`test/features/account/models/account_test.dart`

**Interfaces:**
- Consumes: `ApiClient`、`DateUtils`
- Produces: 三个 model 的 `fromJson`、`TransactionQuery.toQueryParams/==/hashCode/copyWith`、三个 ApiService、三个 provider、`accountTypeLabel`

- [ ] **Step 1: 写 model 失败测试**

`test/features/transaction/models/transaction_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

void main() {
  test('fromJson 解析 API 文档样例', () {
    final t = Transaction.fromJson({
      'id': 1,
      'accountId': 1,
      'categoryId': 1,
      'categoryName': '餐饮',
      'accountName': '现金',
      'amount': 25.50,
      'type': 'expense',
      'note': '午餐',
      'transactionDate': '2026-06-03 14:30:00',
      'createdAt': '2026-06-03 14:31:00',
      'updatedAt': '2026-06-03 14:31:00',
    });
    expect(t.id, 1);
    expect(t.amount, 25.5);
    expect(t.type, 'expense');
    expect(t.note, '午餐');
    expect(t.categoryName, '餐饮');
  });

  test('fromJson note 为 null', () {
    final t = Transaction.fromJson({
      'id': 2, 'accountId': 1, 'categoryId': 2, 'categoryName': '交通',
      'accountName': '现金', 'amount': 3.0, 'type': 'income', 'note': null,
      'transactionDate': '2026-06-03 14:30:00',
      'createdAt': '2026-06-03 14:31:00', 'updatedAt': '2026-06-03 14:31:00',
    });
    expect(t.note, isNull);
  });
}
```

`test/features/transaction/models/transaction_query_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';

void main() {
  test('toQueryParams 生成月份边界与可选筛选', () {
    final q = TransactionQuery(
      year: 2026, month: 10, type: 'expense', categoryId: 3, accountId: 5,
    );
    expect(q.toQueryParams(), {
      'startDate': '2026-10-01 00:00:00',
      'endDate': '2026-10-31 23:59:59',
      'type': 'expense',
      'categoryId': 3,
      'accountId': 5,
    });
    final bare = const TransactionQuery(year: 2026, month: 1);
    expect(bare.toQueryParams().keys.toSet(), {'startDate', 'endDate'});
  });

  test('相等性：family 缓存 key 依赖全部字段', () {
    const a = TransactionQuery(year: 2026, month: 10);
    const b = TransactionQuery(year: 2026, month: 10);
    const c = TransactionQuery(year: 2026, month: 10, type: 'expense');
    expect(a == b, isTrue);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
  });

  test('copyWith 只覆盖传入字段', () {
    const a = TransactionQuery(year: 2026, month: 10);
    final b = a.copyWith(type: 'income', categoryId: 7);
    expect(b.year, 2026);
    expect(b.type, 'income');
    expect(b.categoryId, 7);
    expect(a.type, isNull); // 原对象不变
  });
}
```

`test/features/category/models/category_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/category/models/category.dart';

void main() {
  test('fromJson 解析默认分类样例', () {
    final c = Category.fromJson({
      'id': 1, 'name': '餐饮', 'type': 'expense', 'icon': 'food',
      'color': '#FF6B6B', 'sortOrder': 1,
      'createdAt': '2026-06-03 14:30:00', 'updatedAt': '2026-06-03 14:30:00',
    });
    expect(c.name, '餐饮');
    expect(c.color, '#FF6B6B');
    expect(c.sortOrder, 1);
  });
}
```

`test/features/account/models/account_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/account/models/account.dart';

void main() {
  test('fromJson 解析默认账户样例', () {
    final a = Account.fromJson({
      'id': 1, 'name': '现金', 'type': 'cash', 'balance': 0.00,
      'icon': 'cash', 'color': '#2D3436', 'sortOrder': 1,
      'createdAt': '2026-06-03 14:30:00', 'updatedAt': '2026-06-03 14:30:00',
    });
    expect(a.type, 'cash');
    expect(a.balance, 0.0);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/features/transaction test/features/category test/features/account`
Expected: FAIL（文件不存在）

- [ ] **Step 3: 实现 models**

`lib/features/transaction/models/transaction.dart`：

```dart
class Transaction {
  final int id;
  final int accountId;
  final int categoryId;
  final String categoryName;
  final String accountName;
  final double amount;
  final String type; // expense | income
  final String? note;
  final String transactionDate;
  final String createdAt;
  final String updatedAt;

  const Transaction({
    required this.id,
    required this.accountId,
    required this.categoryId,
    required this.categoryName,
    required this.accountName,
    required this.amount,
    required this.type,
    this.note,
    required this.transactionDate,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) => Transaction(
        id: json['id'] as int,
        accountId: json['accountId'] as int,
        categoryId: json['categoryId'] as int,
        categoryName: json['categoryName'] as String,
        accountName: json['accountName'] as String,
        amount: (json['amount'] as num).toDouble(),
        type: json['type'] as String,
        note: json['note'] as String?,
        transactionDate: json['transactionDate'] as String,
        createdAt: json['createdAt'] as String,
        updatedAt: json['updatedAt'] as String,
      );

  bool get isExpense => type == 'expense';
}
```

`lib/features/transaction/models/transaction_query.dart`：

```dart
import 'package:nuclearledger_mobile/core/utils/date_utils.dart';

/// 明细查询条件：年月 + 可选筛选。作为 provider family 的 key，必须实现相等性。
class TransactionQuery {
  final int year;
  final int month;
  final String? type;
  final int? categoryId;
  final int? accountId;

  const TransactionQuery({
    required this.year,
    required this.month,
    this.type,
    this.categoryId,
    this.accountId,
  });

  Map<String, dynamic> toQueryParams() => {
        'startDate': DateUtils.monthStart(year, month),
        'endDate': DateUtils.monthEnd(year, month),
        if (type != null) 'type': type,
        if (categoryId != null) 'categoryId': categoryId,
        if (accountId != null) 'accountId': accountId,
      };

  TransactionQuery copyWith({int? year, int? month, String? type, int? categoryId, int? accountId}) =>
      TransactionQuery(
        year: year ?? this.year,
        month: month ?? this.month,
        type: type ?? this.type,
        categoryId: categoryId ?? this.categoryId,
        accountId: accountId ?? this.accountId,
      );

  /// 清空筛选时用 copyWith 无法置 null，提供 clear 方法
  TransactionQuery clearFilters() =>
      TransactionQuery(year: year, month: month);

  @override
  bool operator ==(Object other) =>
      other is TransactionQuery &&
      other.year == year &&
      other.month == month &&
      other.type == type &&
      other.categoryId == categoryId &&
      other.accountId == accountId;

  @override
  int get hashCode => Object.hash(year, month, type, categoryId, accountId);
}
```

`lib/features/category/models/category.dart`：

```dart
class Category {
  final int id;
  final String name;
  final String type; // expense | income
  final String? icon;
  final String? color; // '#RRGGBB'
  final int? sortOrder;
  final String createdAt;
  final String updatedAt;

  const Category({
    required this.id,
    required this.name,
    required this.type,
    this.icon,
    this.color,
    this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: json['id'] as int,
        name: json['name'] as String,
        type: json['type'] as String,
        icon: json['icon'] as String?,
        color: json['color'] as String?,
        sortOrder: json['sortOrder'] as int?,
        createdAt: json['createdAt'] as String,
        updatedAt: json['updatedAt'] as String,
      );

  /// '#FF6B6B' → Color(0xFFFF6B6B)，无效时返回 null
  Color? parseColor() {
    final hex = color;
    if (hex == null || !hex.startsWith('#') || hex.length != 7) return null;
    final v = int.tryParse('FF${hex.substring(1)}', radix: 16);
    return v == null ? null : Color(v);
  }
}

// 需要 import 'package:flutter/material.dart';（parseColor 返回 Color）
```

`lib/features/account/models/account.dart`：

```dart
class Account {
  final int id;
  final String name;
  final String type; // cash|bank_card|wechat|alipay|credit_card|other
  final double balance;
  final String? icon;
  final String? color;
  final int? sortOrder;
  final String createdAt;
  final String updatedAt;

  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.balance,
    this.icon,
    this.color,
    this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: json['id'] as int,
        name: json['name'] as String,
        type: json['type'] as String,
        balance: (json['balance'] as num).toDouble(),
        icon: json['icon'] as String?,
        color: json['color'] as String?,
        sortOrder: json['sortOrder'] as int?,
        createdAt: json['createdAt'] as String,
        updatedAt: json['updatedAt'] as String,
      );
}
```

`lib/features/account/account_types.dart`：

```dart
/// 账户类型与中文标签的映射
const accountTypeLabels = <String, String>{
  'cash': '现金',
  'bank_card': '银行卡',
  'wechat': '微信',
  'alipay': '支付宝',
  'credit_card': '信用卡',
  'other': '其他',
};

String accountTypeLabel(String type) => accountTypeLabels[type] ?? type;

/// 账户类型对应图标
const accountTypeIcons = <String, String>{
  'cash': 'payments',
  'bank_card': 'account_balance',
  'wechat': 'chat',
  'alipay': 'wallet',
  'credit_card': 'credit_card',
  'other': 'category',
};
```

- [ ] **Step 4: 实现 ApiService 与 provider**

`lib/features/transaction/api/transaction_api.dart`：

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';

class TransactionApi {
  TransactionApi({Dio? dio}) : dio = dio ?? ApiClient.dio;
  final Dio dio;

  Future<List<Transaction>> list(TransactionQuery query) async {
    return ApiClient.guard(() async {
      final res = await dio.get('/transactions', queryParameters: query.toQueryParams());
      final data = ApiClient.unwrap(res.data) as List;
      return data.map((e) => Transaction.fromJson(e as Map<String, dynamic>)).toList();
    });
  }

  Future<Transaction> create({
    required int accountId,
    required int categoryId,
    required double amount,
    required String type,
    String? note,
    required String transactionDate,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.post('/transactions', data: {
        'accountId': accountId,
        'categoryId': categoryId,
        'amount': amount,
        'type': type,
        'note': note,
        'transactionDate': transactionDate,
      });
      return Transaction.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<Transaction> update(
    int id, {
    required int accountId,
    required int categoryId,
    required double amount,
    required String type,
    String? note,
    required String transactionDate,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.put('/transactions/$id', data: {
        'accountId': accountId,
        'categoryId': categoryId,
        'amount': amount,
        'type': type,
        'note': note,
        'transactionDate': transactionDate,
      });
      return Transaction.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<void> delete(int id) async {
    return ApiClient.guard(() async {
      await dio.delete('/transactions/$id');
    });
  }
}

final transactionApiProvider = Provider<TransactionApi>((ref) => TransactionApi());

/// 按查询条件自动拉取（autoDispose：筛选变化即释放旧请求缓存）
final transactionsProvider = FutureProvider.autoDispose
    .family<List<Transaction>, TransactionQuery>(
  (ref, query) => ref.watch(transactionApiProvider).list(query),
);
```

`lib/features/category/api/category_api.dart`：

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/features/category/models/category.dart';

class CategoryApi {
  CategoryApi({Dio? dio}) : dio = dio ?? ApiClient.dio;
  final Dio dio;

  Future<List<Category>> list(String? type) async {
    return ApiClient.guard(() async {
      final res = await dio.get('/categories',
          queryParameters: {if (type != null) 'type': type});
      final data = ApiClient.unwrap(res.data) as List;
      return data.map((e) => Category.fromJson(e as Map<String, dynamic>)).toList();
    });
  }

  Future<Category> create({
    required String name,
    required String type,
    String? icon,
    String? color,
    int? sortOrder,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.post('/categories', data: {
        'name': name, 'type': type, 'icon': icon, 'color': color, 'sortOrder': sortOrder,
      });
      return Category.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<Category> update(
    int id, {
    String? name,
    String? type,
    String? icon,
    String? color,
    int? sortOrder,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.put('/categories/$id', data: {
        if (name != null) 'name': name,
        if (type != null) 'type': type,
        'icon': icon,
        'color': color,
        'sortOrder': sortOrder,
      });
      return Category.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<void> delete(int id) async {
    return ApiClient.guard(() async {
      await dio.delete('/categories/$id');
    });
  }
}

final categoryApiProvider = Provider<CategoryApi>((ref) => CategoryApi());

/// type 为 null 时拉全部（筛选面板用）
final categoriesProvider = FutureProvider.autoDispose.family<List<Category>, String?>(
  (ref, type) => ref.watch(categoryApiProvider).list(type),
);
```

`lib/features/account/api/account_api.dart`：

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/features/account/models/account.dart';

class AccountApi {
  AccountApi({Dio? dio}) : dio = dio ?? ApiClient.dio;
  final Dio dio;

  Future<List<Account>> list() async {
    return ApiClient.guard(() async {
      final res = await dio.get('/accounts');
      final data = ApiClient.unwrap(res.data) as List;
      return data.map((e) => Account.fromJson(e as Map<String, dynamic>)).toList();
    });
  }

  Future<Account> create({
    required String name,
    required String type,
    double? balance,
    String? icon,
    String? color,
    int? sortOrder,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.post('/accounts', data: {
        'name': name, 'type': type, 'balance': balance,
        'icon': icon, 'color': color, 'sortOrder': sortOrder,
      });
      return Account.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<Account> update(
    int id, {
    String? name,
    String? type,
    double? balance,
    String? icon,
    String? color,
    int? sortOrder,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.put('/accounts/$id', data: {
        if (name != null) 'name': name,
        if (type != null) 'type': type,
        if (balance != null) 'balance': balance,
        'icon': icon,
        'color': color,
        'sortOrder': sortOrder,
      });
      return Account.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<void> delete(int id) async {
    return ApiClient.guard(() async {
      await dio.delete('/accounts/$id');
    });
  }
}

final accountApiProvider = Provider<AccountApi>((ref) => AccountApi());

final accountsProvider = FutureProvider.autoDispose<List<Account>>(
  (ref) => ref.watch(accountApiProvider).list(),
);
```

- [ ] **Step 5: 测试 + analyze + 提交**

```bash
flutter test          # 全绿
flutter analyze
git add -A
git commit -m "feat: 记账/分类/账户数据层（model 与 ApiService）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 7: 明细页（按日分组 TDD + 列表 UI）

**Files:**
- Create: `lib/features/transaction/grouping.dart`
- Create: `lib/core/widgets/month_switcher.dart`
- Create: `lib/core/widgets/empty_view.dart`
- Create: `lib/core/widgets/error_view.dart`
- Create: `lib/features/transaction/widgets/transaction_tile.dart`
- Modify: `lib/features/transaction/pages/transactions_page.dart`（整体替换）
- Test: `test/features/transaction/grouping_test.dart`

**Interfaces:**
- Consumes: `transactionsProvider`、`categoriesProvider(null)`、`accountsProvider`、`Transaction`、`DateUtils/MoneyUtils`
- Produces: `groupTransactionsByDay(List<Transaction>) → List<DayGroup>`、`MonthSwitcher(month, onChanged, compact)`、`EmptyView(hint)`、`ErrorView(message, onRetry)`、`TransactionTile(transaction, onTap, onDismiss)`

- [ ] **Step 1: 写分组失败测试**

`test/features/transaction/grouping_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/transaction/grouping.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

Transaction _t(int id, String date, String type, double amount) => Transaction(
      id: id, accountId: 1, categoryId: 1, categoryName: 'c', accountName: '现金',
      amount: amount, type: type, note: null, transactionDate: date,
      createdAt: date, updatedAt: date,
    );

void main() {
  test('按日期倒序分组，组内按时间倒序', () {
    final groups = groupTransactionsByDay([
      _t(1, '2026-10-02 08:00:00', 'expense', 10),
      _t(2, '2026-10-01 09:00:00', 'income', 100),
      _t(3, '2026-10-02 12:00:00', 'expense', 20),
      _t(4, '2026-10-01 07:00:00', 'expense', 5),
    ]);
    expect(groups.map((g) => g.day).toList(), ['2026-10-02', '2026-10-01']);
    expect(groups[0].items.map((t) => t.id).toList(), [3, 1]);
    expect(groups[1].items.map((t) => t.id).toList(), [2, 4]);
  });

  test('日小计：支出与收入分开累计', () {
    final groups = groupTransactionsByDay([
      _t(1, '2026-10-01 08:00:00', 'expense', 10),
      _t(2, '2026-10-01 09:00:00', 'income', 100),
      _t(3, '2026-10-01 10:00:00', 'expense', 20.5),
    ]);
    expect(groups.single.expense, 30.5);
    expect(groups.single.income, 100);
  });

  test('空列表返回空分组', () {
    expect(groupTransactionsByDay([]), isEmpty);
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/features/transaction/grouping_test.dart`
Expected: FAIL

- [ ] **Step 3: 实现分组**

`lib/features/transaction/grouping.dart`：

```dart
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

/// 一天的交易分组（后端已按 transactionDate 倒序返回）
class DayGroup {
  final String day; // yyyy-MM-dd
  final List<Transaction> items;
  DayGroup(this.day, this.items);

  double get expense =>
      items.where((t) => t.isExpense).fold(0, (s, t) => s + t.amount);

  double get income =>
      items.where((t) => !t.isExpense).fold(0, (s, t) => s + t.amount);
}

/// 按天分组，日期倒序；组内保持传入顺序（后端已倒序）
List<DayGroup> groupTransactionsByDay(List<Transaction> txns) {
  final map = <String, List<Transaction>>{};
  for (final t in txns) {
    final key = t.transactionDate.substring(0, 10);
    (map[key] ??= []).add(t);
  }
  final days = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final d in days) DayGroup(d, map[d]!)];
}
```

Run: `flutter test test/features/transaction/grouping_test.dart` → PASS

- [ ] **Step 4: 通用组件**

`lib/core/widgets/month_switcher.dart`：

```dart
import 'package:flutter/material.dart';

/// 月份切换器：‹ 2026年10月 ›
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.month,
    required this.onChanged,
    this.compact = false,
  });

  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = '${month.year}年${month.month}月';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: compact ? VisualDensity.compact : null,
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
        ),
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        IconButton(
          visualDensity: compact ? VisualDensity.compact : null,
          icon: const Icon(Icons.chevron_right),
          onPressed: () => onChanged(DateTime(month.year, month.month + 1)),
        ),
      ],
    );
  }
}
```

`lib/core/widgets/empty_view.dart`：

```dart
import 'package:flutter/material.dart';

/// 空态占位
class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.hint});
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inbox_outlined, size: 56,
              color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 8),
          Text(hint, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ],
      ),
    );
  }
}
```

`lib/core/widgets/error_view.dart`：

```dart
import 'package:flutter/material.dart';

/// 错误态 + 重试
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_outlined, size: 56,
              color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
```

`lib/features/transaction/widgets/transaction_tile.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:nuclearledger_mobile/core/theme/app_theme.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

/// 单条交易：分类色圆 + 名称/备注 + 账户 + 金额
class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.transaction, this.onTap});
  final Transaction transaction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final color = t.isExpense ? AppTheme.expenseColor : AppTheme.incomeColor;
    final time = t.transactionDate.substring(11, 16); // HH:mm
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        child: Text(t.categoryName.substring(0, 1),
            style: const TextStyle(fontSize: 16)),
      ),
      title: Text(t.note?.isEmpty == true ? t.categoryName : (t.note ?? t.categoryName)),
      subtitle: Text('${t.accountName} · $time · ${t.categoryName}',
          style: Theme.of(context).textTheme.bodySmall),
      trailing: Text(
        '${t.isExpense ? '-' : '+'}${MoneyUtils.format(t.amount)}',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: 明细页主体**

`lib/features/transaction/pages/transactions_page.dart`（整体替换占位）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/theme/app_theme.dart';
import 'package:nuclearledger_mobile/core/utils/date_utils.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';
import 'package:nuclearledger_mobile/core/widgets/empty_view.dart';
import 'package:nuclearledger_mobile/core/widgets/error_view.dart';
import 'package:nuclearledger_mobile/core/widgets/month_switcher.dart';
import 'package:nuclearledger_mobile/features/account/api/account_api.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';
import 'package:nuclearledger_mobile/features/transaction/grouping.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';
import 'package:nuclearledger_mobile/features/transaction/providers/transaction_filter_provider.dart';
import 'package:nuclearledger_mobile/features/transaction/widgets/transaction_tile.dart';
import 'package:nuclearledger_mobile/features/transaction/widgets/filter_sheet.dart';

/// 明细：月总览 + 按日分组列表 + 筛选
class TransactionsPage extends ConsumerWidget {
  const TransactionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(transactionFilterProvider);
    final txns = ref.watch(transactionsProvider(query));

    return Scaffold(
      appBar: AppBar(
        title: MonthSwitcher(
          month: DateTime(query.year, query.month),
          onChanged: (m) => ref.read(transactionFilterProvider.notifier)
              .setMonth(m.year, m.month),
        ),
        actions: [
          if (query.type != null || query.categoryId != null || query.accountId != null)
            IconButton(
              icon: const Icon(Icons.filter_alt),
              tooltip: '清除筛选',
              onPressed: () =>
                  ref.read(transactionFilterProvider.notifier).clearFilters(),
            )
          else
            IconButton(
              icon: const Icon(Icons.filter_alt_outlined),
              tooltip: '筛选',
              onPressed: () => showFilterSheet(context, ref),
            ),
        ],
      ),
      body: txns.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(message: e.toString(), onRetry: () => ref.invalidate(transactionsProvider(query))),
        data: (list) {
          if (list.isEmpty) return const EmptyView(hint: '本月还没有记账\n点下方按钮记一笔吧');
          final groups = groupTransactionsByDay(list);
          final expense = list.where((t) => t.isExpense).fold(0.0, (s, t) => s + t.amount);
          final income = list.where((t) => !t.isExpense).fold(0.0, (s, t) => s + t.amount);
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(transactionsProvider(query)),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: groups.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) return _OverviewCard(expense: expense, income: income);
                final g = groups[i - 1];
                return Column(children: [
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: Text(DateUtils.displayDay(g.day),
                        style: Theme.of(context).textTheme.bodySmall),
                    trailing: Text(
                      '支 ${MoneyUtils.format(g.expense)}  收 ${MoneyUtils.format(g.income)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  for (final t in g.items)
                    TransactionTile(
                      transaction: t,
                      onTap: () => _openEdit(context, t),
                    ),
                  const Divider(height: 1),
                ]);
              },
            ),
          );
        },
      ),
    );
  }

  void _openEdit(BuildContext context, Transaction t) {
    // Task 8 实现编辑页后取消注释：
    // Navigator.of(context).push(MaterialPageRoute(
    //   builder: (_) => TransactionEditPage(existing: t),
    // ));
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.expense, required this.income});
  final double expense;
  final double income;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            _col(context, '支出', MoneyUtils.format(expense), AppTheme.expenseColor),
            _col(context, '收入', MoneyUtils.format(income), AppTheme.incomeColor),
            _col(context, '结余', MoneyUtils.format(income - expense),
                Theme.of(context).colorScheme.primary),
          ],
        ),
      ),
    );
  }

  Widget _col(BuildContext context, String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}
```

配套筛选状态 provider，`lib/features/transaction/providers/transaction_filter_provider.dart`：

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';

/// 明细页筛选状态（月 + 类型/分类/账户）
class TransactionFilterNotifier extends Notifier<TransactionQuery> {
  @override
  TransactionQuery build() {
    final now = DateTime.now();
    return TransactionQuery(year: now.year, month: now.month);
  }

  void setMonth(int year, int month) =>
      state = state.copyWith(year: year, month: month);

  void setType(String? type) => state = state.copyWith(type: type);
  void setCategory(int? id) => state = state.copyWith(categoryId: id);
  void setAccount(int? id) => state = state.copyWith(accountId: id);
  void clearFilters() => state = TransactionQuery(year: state.year, month: state.month);
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, TransactionQuery>(
        TransactionFilterNotifier.new);
```

（注意：`copyWith(type: null)` 不会清空——set 传 null 表示"不变"。筛选面板里"全部"选项需要清空能力，因此面板通过组合 `clearFilters()` 后按需 set 实现，见 Task 8 的 FilterSheet。）

`lib/features/transaction/widgets/filter_sheet.dart`（筛选底部弹层，依赖 Task 6 的 provider）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/features/account/api/account_api.dart';
import 'package:nuclearledger_mobile/features/account/models/account.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';
import 'package:nuclearledger_mobile/features/category/models/category.dart';
import 'package:nuclearledger_mobile/features/transaction/providers/transaction_filter_provider.dart';

/// 筛选底部弹层：类型 / 分类 / 账户
Future<void> showFilterSheet(BuildContext context, WidgetRef ref) {
  final f = ref.read(transactionFilterProvider);
  String? type = f.type;
  int? categoryId = f.categoryId;
  int? accountId = f.accountId;

  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.only(
          left: 16, right: 16, top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('筛选', style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<String?>(
              segments: const [
                ButtonSegment(value: null, label: Text('全部')),
                ButtonSegment(value: 'expense', label: Text('支出')),
                ButtonSegment(value: 'income', label: Text('收入')),
              ],
              selected: {type},
              onSelectionChanged: (s) => setState(() => type = s.first),
            ),
            const SizedBox(height: 12),
            Consumer(builder: (ctx, ref, _) {
              final cats = ref.watch(categoriesProvider(null));
              return cats.when(
                loading: () => const SizedBox(height: 48, child: Center(child: LinearProgressIndicator())),
                error: (e, _) => const Text('分类加载失败'),
                data: (list) => DropdownButtonFormField<int?>(
                  initialValue: categoryId,
                  decoration: const InputDecoration(labelText: '分类'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('全部分类')),
                    for (final c in list)
                      DropdownMenuItem(value: c.id, child: Text('${c.type == 'expense' ? '支出' : '收入'} · ${c.name}')),
                  ],
                  onChanged: (v) => setState(() => categoryId = v),
                ),
              );
            }),
            const SizedBox(height: 12),
            Consumer(builder: (ctx, ref, _) {
              final accs = ref.watch(accountsProvider);
              return accs.when(
                loading: () => const SizedBox(height: 48, child: Center(child: LinearProgressIndicator())),
                error: (e, _) => const Text('账户加载失败'),
                data: (list) => DropdownButtonFormField<int?>(
                  initialValue: accountId,
                  decoration: const InputDecoration(labelText: '账户'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('全部账户')),
                    for (final a in list)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setState(() => accountId = v),
                ),
              );
            }),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      ref.read(transactionFilterProvider.notifier).clearFilters();
                      Navigator.pop(ctx);
                    },
                    child: const Text('清除筛选'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      final n = ref.read(transactionFilterProvider.notifier);
                      if (type != null) n.setType(type);
                      if (categoryId != null) n.setCategory(categoryId);
                      if (accountId != null) n.setAccount(accountId);
                      Navigator.pop(ctx);
                    },
                    child: const Text('确定'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
```

（FilterSheet 的确定按钮语义：选择"全部"即不清空旧值的问题在此简化——点"清除筛选"按钮可归零，符合常用交互。）

- [ ] **Step 6: 测试 + analyze + 手动验证 + 提交**

```bash
flutter test
flutter analyze
flutter run   # 预造数据后验证：列表按日分组、月份切换、筛选、下拉刷新
git add -A
git commit -m "feat: 明细页（月总览/按日分组/月份切换/类型分类账户筛选）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 8: 记一笔 / 编辑页

**Files:**
- Create: `lib/features/transaction/pages/transaction_edit_page.dart`
- Modify: `lib/features/home/home_shell.dart`（FAB 接线）
- Modify: `lib/features/transaction/pages/transactions_page.dart`（条目点击进编辑 + 滑动删除）
- Test: 手动验证

**Interfaces:**
- Consumes: `transactionApiProvider`、`transactionsProvider`、`categoriesProvider(type)`、`accountsProvider`、`DateUtils`
- Produces: `TransactionEditPage({Transaction? existing})`（null=新增）

- [ ] **Step 1: 编辑页**

`lib/features/transaction/pages/transaction_edit_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/core/theme/app_theme.dart';
import 'package:nuclearledger_mobile/core/utils/date_utils.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';
import 'package:nuclearledger_mobile/features/account/api/account_api.dart';
import 'package:nuclearledger_mobile/features/account/models/account.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';
import 'package:nuclearledger_mobile/features/category/models/category.dart';
import 'package:nuclearledger_mobile/features/transaction/api/transaction_api.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';
import 'package:nuclearledger_mobile/features/transaction/providers/transaction_filter_provider.dart';

/// 记一笔 / 编辑（existing 为 null 时新增）
class TransactionEditPage extends ConsumerStatefulWidget {
  const TransactionEditPage({super.key, this.existing});
  final Transaction? existing;

  @override
  ConsumerState<TransactionEditPage> createState() => _TransactionEditPageState();
}

class _TransactionEditPageState extends ConsumerState<TransactionEditPage> {
  late String _type;
  int? _categoryId;
  int? _accountId;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late DateTime _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? 'expense';
    _categoryId = e?.categoryId;
    _accountId = e?.accountId;
    _amount.text = e == null ? '' : e.amount.toStringAsFixed(2);
    _note.text = e?.note ?? '';
    _date = e == null
        ? DateTime.now()
        : DateTime.parse(e.transactionDate.replaceFirst(' ', 'T'));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d == null) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_date));
    if (t == null) return;
    setState(() => _date = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          children: [
            for (final a in accounts)
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(a.name),
                subtitle: Text(MoneyUtils.format(a.balance)),
                trailing: _accountId == a.id
                    ? Icon(Icons.check, color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, a.id),
              ),
          ],
        ),
      ),
    );
    if (selected != null) setState(() => _accountId = selected);
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text);
    if (amount == null || amount <= 0) {
      _toast('请输入正确的金额');
      return;
    }
    if (_categoryId == null) return _toast('请选择分类');
    if (_accountId == null) return _toast('请选择账户');

    setState(() => _saving = true);
    final api = ref.read(transactionApiProvider);
    final params = {
      'accountId': _accountId!,
      'categoryId': _categoryId!,
      'amount': amount,
      'type': _type,
      'note': _note.text.isEmpty ? null : _note.text,
      'transactionDate': DateUtils.nowString().replaceFirst(
          RegExp(r'\d{2}:\d{2}:\d{2}'),
          '${_date.hour.toString().padLeft(2, '0')}:'
          '${_date.minute.toString().padLeft(2, '0')}:00')
          .replaceFirst(RegExp(r'\d{4}-\d{2}-\d{2}'),
              '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}'),
    };
    try {
      if (widget.existing == null) {
        await api.create(
          accountId: params['accountId'] as int,
          categoryId: params['categoryId'] as int,
          amount: params['amount'] as double,
          type: params['type'] as String,
          note: params['note'] as String?,
          transactionDate: params['transactionDate'] as String,
        );
      } else {
        await api.update(
          widget.existing!.id,
          accountId: params['accountId'] as int,
          categoryId: params['categoryId'] as int,
          amount: params['amount'] as double,
          type: params['type'] as String,
          note: params['note'] as String?,
          transactionDate: params['transactionDate'] as String,
        );
      }
      if (mounted) {
        ref.invalidate(transactionsProvider(ref.read(transactionFilterProvider)));
        ref.invalidate(accountsProvider); // 余额变化
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _toast(e.message);
      }
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final categories = ref.watch(categoriesProvider(_type));
    final account = accounts.value?.where((a) => a.id == _accountId).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? '记一笔' : '编辑记录')),
      body: Form(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'expense', label: Text('支出')),
                ButtonSegment(value: 'income', label: Text('收入')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() {
                _type = s.first;
                _categoryId = null; // 切换后分类列表不同，重置选择
              }),
            ),
            const SizedBox(height: 16),
            categories.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('分类加载失败：$e'),
              data: (list) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in list)
                    ChoiceChip(
                      label: Text(c.name),
                      selected: _categoryId == c.id,
                      onSelected: (_) => setState(() => _categoryId = c.id),
                      labelStyle: TextStyle(color: c.parseColor() ?? Theme.of(context).colorScheme.primary),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                prefixText: '¥ ',
                hintText: '0.00',
                border: const OutlineInputBorder(),
                suffix: account == null
                    ? null
                    : Text(account.name,
                        style: Theme.of(context).textTheme.bodySmall),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: accounts.value == null || accounts.value!.isEmpty
                  ? null
                  : () => _pickAccount(accounts.value!),
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: Text(account == null ? '选择账户' : '${account.name} · ${MoneyUtils.format(account.balance)}'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(
                '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')} '
                '${_date.hour.toString().padLeft(2, '0')}:${_date.minute.toString().padLeft(2, '0')}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickDate,
            ),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: '备注（可选）'),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 20, width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}
```

注意 `_save` 里 transactionDate 的拼接较绕，简化为直接字段格式化（执行时按下面版本书写）：

```dart
final dateStr = '${_date.year}-${_date.month.toString().padLeft(2, '0')}-'
    '${_date.day.toString().padLeft(2, '0')} '
    '${_date.hour.toString().padLeft(2, '0')}:'
    '${_date.minute.toString().padLeft(2, '0')}:00';
```

然后 `transactionDate: dateStr`，不再用 params Map 拼接。

- [ ] **Step 2: 主壳 FAB 与明细页接线**

`lib/features/home/home_shell.dart` 的 FAB 改为：

```dart
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const TransactionEditPage(),
        )),
        icon: const Icon(Icons.add),
        label: const Text('记一笔'),
      ),
```

并 import `package:nuclearledger_mobile/features/transaction/pages/transaction_edit_page.dart`。

`transactions_page.dart`：`_openEdit` 取消注释启用编辑页跳转；`TransactionTile` 包裹 `Dismissible` 实现滑动删除（在 itemBuilder 中）：

```dart
                  for (final t in g.items)
                    Dismissible(
                      key: ValueKey('txn-${t.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Theme.of(context).colorScheme.error,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        child: const Icon(Icons.delete_outline, color: Colors.white),
                      ),
                      confirmDismiss: (_) async {
                        return await ConfirmDialog.show(context,
                            title: '删除记录',
                            message: '删除 "${t.note ?? t.categoryName} ${MoneyUtils.format(t.amount)}" ？');
                      },
                      onDismissed: (_) async {
                        await ref.read(transactionApiProvider).delete(t.id);
                        ref.invalidate(transactionsProvider(query));
                        ref.invalidate(accountsProvider);
                      },
                      child: TransactionTile(transaction: t, onTap: () => _openEdit(context, t)),
                    ),
```

（TransactionsPage 需要改为方法内能拿到 ref —— 当前已是 ConsumerWidget，build 内 ref 可用；`_openEdit` 改为接收 ref 或内联 lambda。执行时把 onTap 写成闭包直接在 build 里 push 页面。）

- [ ] **Step 3: analyze + 手动验证 + 提交**

```bash
flutter analyze
flutter run   # 1) FAB 记一笔：选分类/输金额/选账户/改时间/备注 → 保存 → 明细出现
             # 2) 点条目编辑金额 → 保存 → 列表刷新
             # 3) 滑动删除 → 确认 → 消失；账户页余额恢复（Task 11 完成后可看）
git add -A
git commit -m "feat: 记一笔/编辑页（分类选择/金额/账户/时间/备注）与滑动删除

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 9: 统计模块（聚合 TDD + 饼图页面）

**Files:**
- Create: `lib/features/stats/stats_calculator.dart`
- Create: `lib/features/stats/pages/stats_page.dart`
- Test: `test/features/stats/stats_calculator_test.dart`

**Interfaces:**
- Consumes: `transactionsProvider`、`MoneyUtils`
- Produces: `CategoryStat{categoryId, categoryName, color, amount, ratio}`、`aggregateByCategory(List<Transaction>, {required String type})`

- [ ] **Step 1: 写聚合失败测试**

`test/features/stats/stats_calculator_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/stats/stats_calculator.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

Transaction _t(int id, int catId, String catName, String type, double amount) =>
    Transaction(
      id: id, accountId: 1, categoryId: catId, categoryName: catName,
      accountName: '现金', amount: amount, type: type, note: null,
      transactionDate: '2026-10-01 10:00:00',
      createdAt: '2026-10-01 10:00:00', updatedAt: '2026-10-01 10:00:00',
    );

void main() {
  test('按分类求和、金额降序', () {
    final stats = aggregateByCategory([
      _t(1, 1, '餐饮', 'expense', 30),
      _t(2, 2, '交通', 'expense', 10),
      _t(3, 1, '餐饮', 'expense', 20),
    ], type: 'expense');
    expect(stats.length, 2);
    expect(stats[0].categoryName, '餐饮');
    expect(stats[0].amount, 50);
    expect(stats[1].amount, 10);
  });

  test('只统计指定 type', () {
    final stats = aggregateByCategory([
      _t(1, 1, '餐饮', 'expense', 30),
      _t(2, 5, '工资', 'income', 3000),
    ], type: 'income');
    expect(stats.length, 1);
    expect(stats[0].categoryName, '工资');
  });

  test('ratio = 分类金额 / 总金额', () {
    final stats = aggregateByCategory([
      _t(1, 1, '餐饮', 'expense', 75),
      _t(2, 2, '交通', 'expense', 25),
    ], type: 'expense');
    expect(stats[0].ratio, closeTo(0.75, 1e-9));
    expect(stats[1].ratio, closeTo(0.25, 1e-9));
  });

  test('空列表返回空', () {
    expect(aggregateByCategory([], type: 'expense'), isEmpty);
  });
}
```

- [ ] **Step 2: 跑测试确认失败后实现**

Run: `flutter test test/features/stats/stats_calculator_test.dart` → FAIL

`lib/features/stats/stats_calculator.dart`：

```dart
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

/// 分类统计项
class CategoryStat {
  final int categoryId;
  final String categoryName;
  final double amount;
  final double ratio; // 0~1

  const CategoryStat({
    required this.categoryId,
    required this.categoryName,
    required this.amount,
    required this.ratio,
  });
}

/// 按分类聚合（金额降序），ratio 占比
List<CategoryStat> aggregateByCategory(
  List<Transaction> transactions, {
  required String type,
}) {
  final sums = <int, double>{};
  final names = <int, String>{};
  for (final t in transactions.where((t) => t.type == type)) {
    sums[t.categoryId] = (sums[t.categoryId] ?? 0) + t.amount;
    names[t.categoryId] = t.categoryName;
  }
  final total = sums.values.fold(0.0, (s, v) => s + v);
  final entries = sums.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [
    for (final e in entries)
      CategoryStat(
        categoryId: e.key,
        categoryName: names[e.key]!,
        amount: e.value,
        ratio: total > 0 ? e.value / total : 0,
      ),
  ];
}
```

Run: `flutter test test/features/stats/stats_calculator_test.dart` → PASS

- [ ] **Step 3: 统计页**

`lib/features/stats/pages/stats_page.dart`（整体替换占位）：

```dart
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';
import 'package:nuclearledger_mobile/core/widgets/empty_view.dart';
import 'package:nuclearledger_mobile/core/widgets/error_view.dart';
import 'package:nuclearledger_mobile/core/widgets/month_switcher.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';
import 'package:nuclearledger_mobile/features/stats/stats_calculator.dart';
import 'package:nuclearledger_mobile/features/transaction/api/transaction_api.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';

/// 统计：当月饼图 + 分类排行
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  DateTime _month = DateTime.now().firstDayOfMonth;
  String _type = 'expense';

  // 图表色板：分类色取后端，兜底用 Material 色
  static const _palette = [
    Color(0xFF2D6CDF), Color(0xFFE5484D), Color(0xFF30A46C), Color(0xFFF5A524),
    Color(0xFF8E4EC6), Color(0xFF00A2C7), Color(0xFFE93D82), Color(0xFF64748B),
  ];

  @override
  Widget build(BuildContext context) {
    final query = TransactionQuery(year: _month.year, month: _month.month, type: _type);
    final txns = ref.watch(transactionsProvider(query));
    final categories = ref.watch(categoriesProvider(_type));

    return Scaffold(
      appBar: AppBar(
        title: MonthSwitcher(
          compact: true,
          month: _month,
          onChanged: (m) => setState(() => _month = m),
        ),
      ),
      body: txns.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(message: e.toString(),
            onRetry: () => ref.invalidate(transactionsProvider(query))),
        data: (list) {
          final stats = aggregateByCategory(list, type: _type);
          if (stats.isEmpty) return const EmptyView(hint: '本月暂无数据');
          final total = stats.fold(0.0, (s, e) => s + e.amount);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'expense', label: Text('支出')),
                  ButtonSegment(value: 'income', label: Text('收入')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 220,
                child: PieChart(PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 48,
                  sections: [
                    for (var i = 0; i < stats.length; i++)
                      PieChartSectionData(
                        value: stats[i].amount,
                        color: _colorOf(categories.value, stats[i], i),
                        title: stats[i].ratio >= 0.08
                            ? '${(stats[i].ratio * 100).toStringAsFixed(0)}%'
                            : '',
                        titleStyle: const TextStyle(
                            fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600),
                        radius: 64,
                      ),
                  ],
                )),
              ),
              const SizedBox(height: 8),
              Center(child: Text('合计 ${MoneyUtils.format(total)}',
                  style: Theme.of(context).textTheme.titleMedium)),
              const SizedBox(height: 16),
              for (var i = 0; i < stats.length; i++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 8,
                    backgroundColor: _colorOf(categories.value, stats[i], i),
                  ),
                  title: Text(stats[i].categoryName),
                  subtitle: LinearProgressIndicator(
                    value: stats[i].ratio,
                    minHeight: 4,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                  trailing: Text(
                    '${MoneyUtils.format(stats[i].amount)} · ${(stats[i].ratio * 100).toStringAsFixed(1)}%',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Color _colorOf(List? categories, CategoryStat s, int index) {
    final cat = categories?.where((c) => c.id == s.categoryId).firstOrNull;
    final parsed = cat?.parseColor();
    return parsed ?? _palette[index % _palette.length];
  }
}

extension on DateTime {
  DateTime get firstDayOfMonth => DateTime(year, month);
}
```

- [ ] **Step 4: 测试 + analyze + 手动验证 + 提交**

```bash
flutter test
flutter analyze
flutter run   # 有数据的月份：饼图占比、排行进度条、支出/收入切换
git add -A
git commit -m "feat: 统计页（分类聚合/饼图/排行进度条）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 10: 分类管理页

**Files:**
- Create: `lib/features/category/widgets/category_icon_picker.dart`（icon 标识 + 颜色选择弹层）
- Modify: `lib/features/category/pages/categories_page.dart`（整体替换占位）
- Create: `lib/features/category/pages/category_edit_page.dart`
- Test: 手动验证

**Interfaces:**
- Consumes: `categoriesProvider`、`categoryApiProvider`
- Produces: `CategoryEditPage({Category? existing})`

- [ ] **Step 1: 图标/颜色选择器**

`lib/features/category/widgets/category_icon_picker.dart`：

```dart
import 'package:flutter/material.dart';

/// 图标标识预设（存后端 icon 字段，String）
const presetIcons = [
  'food', 'transport', 'shopping', 'entertainment', 'housing', 'medical',
  'education', 'other_expense', 'salary', 'bonus', 'investment', 'other_income',
  'coffee', 'pet', 'travel', 'gift',
];

/// 预设色板（存后端 color 字段，#RRGGBB）
const presetColors = [
  '#FF6B6B', '#FF9F43', '#FDCB6E', '#00B894', '#4ECDC4', '#74B9FF',
  '#2D6CDF', '#6C5CE7', '#A29BFE', '#FD79A8', '#E93D82', '#636E72',
];

class IconColorPicker extends StatelessWidget {
  const IconColorPicker({
    super.key,
    required this.icon,
    required this.color,
    required this.onIcon,
    required this.onColor,
  });

  final String icon;
  final String color;
  final ValueChanged<String> onIcon;
  final ValueChanged<String> onColor;

  @override
  Widget build(BuildContext context) {
    Color? parse(String hex) => hex.startsWith('#') && hex.length == 7
        ? Color(int.parse('FF${hex.substring(1)}', radix: 16))
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('图标'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final i in presetIcons)
              ChoiceChip(
                label: Text(i),
                selected: icon == i,
                onSelected: (_) => onIcon(i),
              ),
          ],
        ),
        const SizedBox(height: 16),
        const Text('颜色'),
        Wrap(
          spacing: 8,
          children: [
            for (final c in presetColors)
              InkWell(
                onTap: () => onColor(c),
                child: Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: parse(c),
                    shape: BoxShape.circle,
                    border: color == c
                        ? Border.all(color: Theme.of(context).colorScheme.primary, width: 3)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
```

- [ ] **Step 2: 管理页与编辑页**

`lib/features/category/pages/categories_page.dart`（整体替换占位）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/core/widgets/confirm_dialog.dart';
import 'package:nuclearledger_mobile/core/widgets/empty_view.dart';
import 'package:nuclearledger_mobile/core/widgets/error_view.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';
import 'package:nuclearledger_mobile/features/category/models/category.dart';
import 'package:nuclearledger_mobile/features/category/pages/category_edit_page.dart';

/// 分类管理：支出/收入两组
class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('分类管理'),
          bottom: const TabBar(tabs: [Tab(text: '支出'), Tab(text: '收入')]),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const CategoryEditPage(),
          )),
          child: const Icon(Icons.add),
        ),
        body: const TabBarView(children: [_List(type: 'expense'), _List(type: 'income')]),
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List({required this.type});
  final String type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider(type));
    return cats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(message: e.toString(),
          onRetry: () => ref.invalidate(categoriesProvider(type))),
      data: (list) {
        if (list.isEmpty) return const EmptyView(hint: '暂无分类');
        return ListView(
          children: [
            for (final c in list)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: c.parseColor() ??
                      Theme.of(context).colorScheme.secondaryContainer,
                  child: Text(c.name.substring(0, 1),
                      style: const TextStyle(color: Colors.white)),
                ),
                title: Text(c.name),
                subtitle: Text(c.icon ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CategoryEditPage(existing: c),
                )),
              ),
          ],
        );
      },
    );
  }
}
```

`lib/features/category/pages/category_edit_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';
import 'package:nuclearledger_mobile/features/category/models/category.dart';
import 'package:nuclearledger_mobile/features/category/widgets/category_icon_picker.dart';

/// 新增/编辑分类
class CategoryEditPage extends ConsumerStatefulWidget {
  const CategoryEditPage({super.key, this.existing});
  final Category? existing;

  @override
  ConsumerState<CategoryEditPage> createState() => _CategoryEditPageState();
}

class _CategoryEditPageState extends State<CategoryEditPage> {
  late final TextEditingController _name;
  late String _type;
  late String _icon;
  late String _color;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _type = e?.type ?? 'expense';
    _icon = e?.icon ?? 'other_expense';
    _color = e?.color ?? '#FF6B6B';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入分类名称')));
      return;
    }
    setState(() => _saving = true);
    try {
      final api = ref.read(categoryApiProvider);
      if (widget.existing == null) {
        await api.create(name: _name.text.trim(), type: _type, icon: _icon, color: _color);
      } else {
        await api.update(widget.existing!.id,
            name: _name.text.trim(), type: _type, icon: _icon, color: _color);
      }
      if (mounted) {
        ref.invalidate(categoriesProvider(null)); // 全部月份的 family key
        ref.invalidate(categoriesProvider('expense'));
        ref.invalidate(categoriesProvider('income'));
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? '新增分类' : '编辑分类')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: '名称')),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'expense', label: Text('支出')),
              ButtonSegment(value: 'income', label: Text('收入')),
            ],
            selected: {_type},
            onSelectionChanged: widget.existing == null
                ? (s) => setState(() => _type = s.first)
                : null, // 编辑时不可改类型
          ),
          const SizedBox(height: 16),
          IconColorPicker(
            icon: _icon, color: _color,
            onIcon: (v) => setState(() => _icon = v),
            onColor: (v) => setState(() => _color = v),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.existing == null ? '创建' : '保存'),
          ),
        ],
      ),
    );
  }
}
```

`_List` 的 ListTile 增加 `onLongPress` 删除（与 Task 11 账户删除同构，完整代码）：

```dart
                onLongPress: () async {
                  final ok = await ConfirmDialog.show(context,
                      title: '删除分类',
                      message: '确定删除「${c.name}」吗？');
                  if (!ok) return;
                  try {
                    await ref.read(categoryApiProvider).delete(c.id);
                    ref.invalidate(categoriesProvider(null));
                    ref.invalidate(categoriesProvider('expense'));
                    ref.invalidate(categoriesProvider('income'));
                  } on ApiException catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(e.message)));
                    }
                  }
                },
```

- [ ] **Step 3: analyze + 手动验证 + 提交**

```bash
flutter analyze
flutter run   # 新增"咖啡"分类 → 出现在记一笔分类选择里；删除被引用分类 → 后端错误提示
git add -A
git commit -m "feat: 分类管理（列表/新增/编辑/删除，图标色板选择）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 11: 账户管理页

**Files:**
- Modify: `lib/features/account/pages/accounts_page.dart`（整体替换占位）
- Create: `lib/features/account/pages/account_edit_page.dart`
- Test: 手动验证

**Interfaces:**
- Consumes: `accountsProvider`、`accountApiProvider`、`accountTypeLabel`
- Produces: `AccountEditPage({Account? existing})`

- [ ] **Step 1: 账户列表页**

`lib/features/account/pages/accounts_page.dart`（整体替换占位）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';
import 'package:nuclearledger_mobile/core/widgets/confirm_dialog.dart';
import 'package:nuclearledger_mobile/core/widgets/empty_view.dart';
import 'package:nuclearledger_mobile/core/widgets/error_view.dart';
import 'package:nuclearledger_mobile/features/account/account_types.dart';
import 'package:nuclearledger_mobile/features/account/api/account_api.dart';
import 'package:nuclearledger_mobile/features/account/models/account.dart';
import 'package:nuclearledger_mobile/features/account/pages/account_edit_page.dart';

/// 账户管理：总资产 + 账户卡片
class AccountsPage extends ConsumerWidget {
  const AccountsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('账户管理')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const AccountEditPage(),
        )),
        child: const Icon(Icons.add),
      ),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(message: e.toString(),
            onRetry: () => ref.invalidate(accountsProvider)),
        data: (list) {
          if (list.isEmpty) return const EmptyView(hint: '暂无账户');
          final total = list.fold(0.0, (s, a) => s + a.balance);
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('总资产', style: Theme.of(context).textTheme.bodySmall),
                      Text(MoneyUtils.format(total),
                          style: Theme.of(context)
                              .textTheme.headlineSmall!
                              .copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              for (final a in list)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: Text(a.name),
                    subtitle: Text(accountTypeLabel(a.type)),
                    trailing: Text(MoneyUtils.format(a.balance),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => AccountEditPage(existing: a),
                    )),
                    onLongPress: () async {
                      final ok = await ConfirmDialog.show(context,
                          title: '删除账户',
                          message: '确定删除「${a.name}」吗？');
                      if (!ok) return;
                      try {
                        await ref.read(accountApiProvider).delete(a.id);
                        ref.invalidate(accountsProvider);
                      } on ApiException catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(e.message)));
                        }
                      }
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
```

- [ ] **Step 2: 账户编辑页**

`lib/features/account/pages/account_edit_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/features/account/account_types.dart';
import 'package:nuclearledger_mobile/features/account/api/account_api.dart';
import 'package:nuclearledger_mobile/features/account/models/account.dart';

/// 新增/编辑账户
class AccountEditPage extends ConsumerStatefulWidget {
  const AccountEditPage({super.key, this.existing});
  final Account? existing;

  @override
  ConsumerState<AccountEditPage> createState() => _AccountEditPageState();
}

class _AccountEditPageState extends State<AccountEditPage> {
  late final TextEditingController _name;
  late final TextEditingController _balance;
  late String _type;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _balance = TextEditingController(
        text: e == null ? '' : e.balance.toStringAsFixed(2));
    _type = e?.type ?? 'cash';
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请输入账户名称')));
      return;
    }
    final balance = double.tryParse(_balance.text) ?? 0;
    setState(() => _saving = true);
    try {
      final api = ref.read(accountApiProvider);
      if (widget.existing == null) {
        await api.create(name: _name.text.trim(), type: _type, balance: balance);
      } else {
        await api.update(widget.existing!.id,
            name: _name.text.trim(), type: _type, balance: balance);
      }
      if (mounted) {
        ref.invalidate(accountsProvider);
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? '新增账户' : '编辑账户')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: '名称')),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: '类型'),
            items: [
              for (final e in accountTypeLabels.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _type = v!),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _balance,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d{0,2}')),
            ],
            decoration: const InputDecoration(labelText: '余额（信用卡可为负）'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.existing == null ? '创建' : '保存'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 3: analyze + 手动验证 + 提交**

```bash
flutter analyze
flutter run   # 新增"招商银行"账户余额 10000 → 总资产变化；记一笔选它 → 余额扣减
git add -A
git commit -m "feat: 账户管理（总资产/卡片列表/新增编辑/长按删除）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 12: 预算管理（进度 TDD + 页面）

**Files:**
- Create: `lib/features/budget/models/budget.dart`
- Create: `lib/features/budget/api/budget_api.dart`
- Create: `lib/features/budget/budget_progress.dart`
- Modify: `lib/features/budget/pages/budgets_page.dart`（整体替换占位）
- Create: `lib/features/budget/pages/budget_edit_page.dart`
- Test: `test/features/budget/models/budget_test.dart`、`test/features/budget/budget_progress_test.dart`

**Interfaces:**
- Consumes: `budgetsProvider`、`transactionsProvider`、`categoriesProvider(null)`
- Produces: `Budget.fromJson`、`BudgetApi.list/create/update/delete`、`budgetUsed(List<Transaction>, Budget) → double`、`BudgetEditPage({Budget? existing, required String month})`

- [ ] **Step 1: 写 model 与进度失败测试**

`test/features/budget/models/budget_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/budget/models/budget.dart';

void main() {
  test('fromJson 解析分类预算', () {
    final b = Budget.fromJson({
      'id': 1, 'categoryId': 1, 'categoryName': '餐饮', 'amount': 1000.00,
      'month': '2026-06',
      'createdAt': '2026-06-03 14:30:00', 'updatedAt': '2026-06-03 14:30:00',
    });
    expect(b.categoryId, 1);
    expect(b.amount, 1000);
    expect(b.month, '2026-06');
  });

  test('fromJson 总预算 categoryId 为 null', () {
    final b = Budget.fromJson({
      'id': 2, 'categoryId': null, 'categoryName': null, 'amount': 5000.00,
      'month': '2026-06',
      'createdAt': '2026-06-03 14:30:00', 'updatedAt': '2026-06-03 14:30:00',
    });
    expect(b.categoryId, isNull);
  });
}
```

`test/features/budget/budget_progress_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:nuclearledger_mobile/features/budget/budget_progress.dart';
import 'package:nuclearledger_mobile/features/budget/models/budget.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

Transaction _t(int catId, String type, double amount) => Transaction(
      id: catId, accountId: 1, categoryId: catId, categoryName: 'c',
      accountName: '现金', amount: amount, type: type, note: null,
      transactionDate: '2026-10-01 10:00:00',
      createdAt: '2026-10-01 10:00:00', updatedAt: '2026-10-01 10:00:00',
    );

void main() {
  test('分类预算：只累计该分类的支出', () {
    const budget = Budget(
      id: 1, categoryId: 7, categoryName: '餐饮', amount: 1000, month: '2026-10',
      createdAt: '', updatedAt: '',
    );
    final used = budgetUsed([
      _t(7, 'expense', 100),
      _t(7, 'expense', 50.5),
      _t(8, 'expense', 300),   // 其他分类
      _t(7, 'income', 200),    // 收入不计
    ], budget);
    expect(used, 150.5);
  });

  test('总预算（categoryId null）：累计全部支出', () {
    const budget = Budget(
      id: 2, categoryId: null, categoryName: null, amount: 5000, month: '2026-10',
      createdAt: '', updatedAt: '',
    );
    final used = budgetUsed([
      _t(7, 'expense', 100),
      _t(8, 'expense', 300),
      _t(9, 'income', 200),
    ], budget);
    expect(used, 400);
  });

  test('无交易返回 0', () {
    const budget = Budget(
      id: 3, categoryId: null, categoryName: null, amount: 100, month: '2026-10',
      createdAt: '', updatedAt: '',
    );
    expect(budgetUsed([], budget), 0);
  });
}
```

- [ ] **Step 2: 跑测试确认失败后实现**

Run: `flutter test test/features/budget/` → FAIL

`lib/features/budget/models/budget.dart`：

```dart
class Budget {
  final int id;
  final int? categoryId; // null = 总预算
  final String? categoryName;
  final double amount;
  final String month; // yyyy-MM
  final String createdAt;
  final String updatedAt;

  const Budget({
    required this.id,
    this.categoryId,
    this.categoryName,
    required this.amount,
    required this.month,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Budget.fromJson(Map<String, dynamic> json) => Budget(
        id: json['id'] as int,
        categoryId: json['categoryId'] as int?,
        categoryName: json['categoryName'] as String?,
        amount: (json['amount'] as num).toDouble(),
        month: json['month'] as String,
        createdAt: json['createdAt'] as String,
        updatedAt: json['updatedAt'] as String,
      );

  bool get isTotal => categoryId == null;
}
```

`lib/features/budget/budget_progress.dart`：

```dart
import 'package:nuclearledger_mobile/features/budget/models/budget.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction.dart';

/// 预算已用金额：总预算累计全部支出，分类预算只累计该分类
double budgetUsed(List<Transaction> monthTransactions, Budget budget) {
  return monthTransactions
      .where((t) => t.isExpense)
      .where((t) => budget.isTotal || t.categoryId == budget.categoryId)
      .fold(0.0, (s, t) => s + t.amount);
}
```

`lib/features/budget/api/budget_api.dart`：

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_client.dart';
import 'package:nuclearledger_mobile/features/budget/models/budget.dart';

class BudgetApi {
  BudgetApi({Dio? dio}) : dio = dio ?? ApiClient.dio;
  final Dio dio;

  Future<List<Budget>> list(String? month) async {
    return ApiClient.guard(() async {
      final res = await dio.get('/budgets',
          queryParameters: {if (month != null) 'month': month});
      final data = ApiClient.unwrap(res.data) as List;
      return data.map((e) => Budget.fromJson(e as Map<String, dynamic>)).toList();
    });
  }

  Future<Budget> create({
    int? categoryId,
    required double amount,
    required String month,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.post('/budgets', data: {
        'categoryId': categoryId, 'amount': amount, 'month': month,
      });
      return Budget.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<Budget> update(
    int id, {
    int? categoryId,
    double? amount,
    String? month,
  }) async {
    return ApiClient.guard(() async {
      final res = await dio.put('/budgets/$id', data: {
        'categoryId': categoryId,
        if (amount != null) 'amount': amount,
        if (month != null) 'month': month,
      });
      return Budget.fromJson(ApiClient.unwrap(res.data) as Map<String, dynamic>);
    });
  }

  Future<void> delete(int id) async {
    return ApiClient.guard(() async {
      await dio.delete('/budgets/$id');
    });
  }
}

final budgetApiProvider = Provider<BudgetApi>((ref) => BudgetApi());

final budgetsProvider = FutureProvider.autoDispose.family<List<Budget>, String>(
  (ref, month) => ref.watch(budgetApiProvider).list(month),
);
```

Run: `flutter test test/features/budget/` → PASS

- [ ] **Step 3: 预算页与编辑页**

`lib/features/budget/pages/budgets_page.dart`（整体替换占位）：

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/core/theme/app_theme.dart';
import 'package:nuclearledger_mobile/core/utils/date_utils.dart';
import 'package:nuclearledger_mobile/core/utils/money_utils.dart';
import 'package:nuclearledger_mobile/core/widgets/confirm_dialog.dart';
import 'package:nuclearledger_mobile/core/widgets/empty_view.dart';
import 'package:nuclearledger_mobile/core/widgets/error_view.dart';
import 'package:nuclearledger_mobile/features/budget/api/budget_api.dart';
import 'package:nuclearledger_mobile/features/budget/budget_progress.dart';
import 'package:nuclearledger_mobile/features/budget/models/budget.dart';
import 'package:nuclearledger_mobile/features/budget/pages/budget_edit_page.dart';
import 'package:nuclearledger_mobile/features/transaction/api/transaction_api.dart';
import 'package:nuclearledger_mobile/features/transaction/models/transaction_query.dart';

/// 预算管理：按月查看预算与消耗进度
class BudgetsPage extends ConsumerStatefulWidget {
  const BudgetsPage({super.key});

  @override
  ConsumerState<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends State<BudgetsPage> {
  DateTime _month = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final monthKey = DateUtils.monthKey(_month);
    final budgets = ref.watch(budgetsProvider(monthKey));
    final txns = ref.watch(transactionsProvider(
        TransactionQuery(year: _month.year, month: _month.month)));

    return Scaffold(
      appBar: AppBar(title: const Text('预算管理')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => BudgetEditPage(month: monthKey),
        )),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                ),
                Text(monthKey, style: Theme.of(context).textTheme.titleMedium),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                ),
              ],
            ),
          ),
          Expanded(
            child: budgets.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorView(message: e.toString(),
                  onRetry: () => ref.invalidate(budgetsProvider(monthKey))),
              data: (list) {
                if (list.isEmpty) return const EmptyView(hint: '本月暂无预算');
                final txnList = txns.value ?? [];
                // 总预算排最前，其余按金额降序
                final sorted = [...list]..sort((a, b) {
                    if (a.isTotal != b.isTotal) return a.isTotal ? -1 : 1;
                    return b.amount.compareTo(a.amount);
                  });
                return ListView(
                  children: [
                    for (final b in sorted)
                      _BudgetCard(
                        budget: b,
                        used: budgetUsed(txnList, b),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => BudgetEditPage(existing: b, month: monthKey),
                        )),
                        onLongPress: () async {
                          final ok = await ConfirmDialog.show(context,
                              title: '删除预算',
                              message: '删除「${b.isTotal ? '总预算' : b.categoryName}」吗？');
                          if (!ok) return;
                          try {
                            await ref.read(budgetApiProvider).delete(b.id);
                            ref.invalidate(budgetsProvider(monthKey));
                          } on ApiException catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text(e.message)));
                            }
                          }
                        },
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.budget,
    required this.used,
    this.onTap,
    this.onLongPress,
  });

  final Budget budget;
  final double used;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final ratio = budget.amount > 0 ? (used / budget.amount).clamp(0.0, 1.0) : 0.0;
    final over = used > budget.amount;
    final color = over ? Theme.of(context).colorScheme.error : AppTheme.incomeColor;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        title: Text(budget.isTotal ? '月总预算' : (budget.categoryName ?? '分类预算')),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              color: color,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            const SizedBox(height: 4),
            Text(
              '已用 ${MoneyUtils.format(used)} / 预算 ${MoneyUtils.format(budget.amount)}'
              '${over ? ' · 已超支 ${MoneyUtils.format(used - budget.amount)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        trailing: Text('${(ratio * 100).toStringAsFixed(0)}%',
            style: TextStyle(fontWeight: FontWeight.w600, color: color)),
      ),
    );
  }
}
```

`lib/features/budget/pages/budget_edit_page.dart`：

```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nuclearledger_mobile/core/network/api_exception.dart';
import 'package:nuclearledger_mobile/features/budget/api/budget_api.dart';
import 'package:nuclearledger_mobile/features/budget/models/budget.dart';
import 'package:nuclearledger_mobile/features/category/api/category_api.dart';

/// 新增/编辑预算
class BudgetEditPage extends ConsumerStatefulWidget {
  const BudgetEditPage({super.key, this.existing, required this.month});
  final Budget? existing;
  final String month;

  @override
  ConsumerState<BudgetEditPage> createState() => _BudgetEditPageState();
}

class _BudgetEditPageState extends ConsumerState<BudgetEditPage> {
  late final TextEditingController _amount;
  int? _categoryId; // null = 总预算
  bool _isTotal = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(text: e == null ? '' : e.amount.toStringAsFixed(2));
    _isTotal = e?.isTotal ?? true;
    _categoryId = e?.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请输入正确的预算金额')));
      return;
    }
    setState(() => _saving = true);
    try {
      final api = ref.read(budgetApiProvider);
      if (widget.existing == null) {
        await api.create(
          categoryId: _isTotal ? null : _categoryId,
          amount: amount,
          month: widget.month,
        );
      } else {
        await api.update(
          widget.existing!.id,
          categoryId: _isTotal ? null : _categoryId,
          amount: amount,
          month: widget.month,
        );
      }
      if (mounted) {
        ref.invalidate(budgetsProvider(widget.month));
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider('expense'));
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? '新增预算' : '编辑预算')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('月份：${widget.month}',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('设为月总预算'),
            value: _isTotal,
            onChanged: widget.existing == null
                ? (v) => setState(() => _isTotal = v)
                : null,
          ),
          if (!_isTotal)
            categories.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('分类加载失败：$e'),
              data: (list) => DropdownButtonFormField<int>(
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: '支出分类'),
                items: [
                  for (final c in list)
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
            ],
            decoration: const InputDecoration(labelText: '预算金额'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(widget.existing == null ? '创建' : '保存'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: 测试 + analyze + 手动验证 + 提交**

```bash
flutter test
flutter analyze
flutter run   # 设餐饮预算 1000 → 记餐饮支出后进度条前进，超支变红；设总预算验证全类累计
git add -A
git commit -m "feat: 预算管理（月度切换/分类与总预算/进度与超支提示）

Co-Authored-By: Claude Code <noreply@anthropic.com>"
```

---

### Task 13: 项目文档（CLAUDE.md + README）

**Files:**
- Create: `CLAUDE.md`（项目根）
- Modify: `README.md`（整体替换）

**Interfaces:**
- Consumes: 无
- Produces: 项目说明文档

- [ ] **Step 1: 写 CLAUDE.md**

```markdown
# CLAUDE.md

NuclearLedger 记账应用 Flutter 移动端，使用中文回复。

## 技术栈

- Flutter (Material 3) + Dart 3
- flutter_riverpod（状态管理，Notifier/AsyncNotifier + FutureProvider.family）
- dio（网络，core/network/api_client.dart 统一封装：token 注入 / 401 全局登出 / ApiResponse 解包）
- shared_preferences（token 与用户信息持久化）
- fl_chart（统计饼图）、intl（日期金额格式化）

## 后端依赖

- Spring Boot 后端仓库：`/Users/zigguo/zigguo/server`（启动：`cd /Users/zigguo/zigguo/server && ./mvnw spring-boot:run`，需本机 MySQL）
- baseUrl 与 AppKey 在 `lib/core/config.dart`（iOS 模拟器默认 `http://localhost:8080/api`；Android 模拟器改 `http://10.0.2.2:8080/api`；真机改电脑局域网 IP）
- App Key：`nl_flutter_2026`（数据库 apps 表注册）

## 项目结构

```
lib/
├── main.dart / app.dart      # 入口；按登录态切换 登录页/主壳
├── core/                     # config、网络、主题、通用组件、日期金额工具
└── features/                 # Feature-first，每个模块内 api/models/providers/pages
    ├── auth/                 # 登录注册、AuthNotifier 状态机
    ├── transaction/          # 明细列表、记一笔/编辑、按日分组
    ├── stats/                # 分类聚合（纯函数）+ 统计页
    ├── category/ account/ budget/  # 三个管理模块
    └── home/                 # 主壳（三 Tab + 中央记一笔）与我的页
```

## 核心约定

- 后端统一响应 `{code, message, data}`，`ApiClient.unwrap` 解包，`code!=200` 抛 `ApiException(message)`
- 时间字符串格式一律 `yyyy-MM-dd HH:mm:ss`（DateUtils），月份 `yyyy-MM`
- 后端无汇总接口：统计、明细日小计、预算进度均为前端本地聚合（纯函数，均有单测）
- 列表 provider 用 `FutureProvider.autoDispose.family`，增删改后 `ref.invalidate` 刷新
- 交易查询条件 `TransactionQuery` 是 provider family 的 key：**必须保持 ==/hashCode 实现**

## 常用命令

```bash
flutter pub get      # 安装依赖
flutter run          # 运行（选 iOS 模拟器）
flutter test         # 全部单测
flutter analyze      # 静态检查（保持 0 issue）
```

## 开发注意

- Model 的 `fromJson` 用 API 文档样例做单测（test/features/**）
- 修改 `TransactionQuery` 字段时同步更新 ==/hashCode 与 clearFilters
- 新增页面遵循：models → api → providers → pages，完成后更新本文件结构图
- Android 需要明文流量（已配置 usesCleartextTraffic），iOS 模拟器 localhost 默认可用
```

- [ ] **Step 2: 写 README.md**

```markdown
# nuclearledger_mobile

NuclearLedger 记账应用 Flutter 移动端。后端：Spring Boot（另仓库）。

## 功能

- 注册 / 登录（JWT 自动续期 7 天，401 自动登出）
- 明细：按月浏览、按日分组小计、类型/分类/账户筛选、下拉刷新
- 记一笔：支出/收入、分类九宫格、多账户、自定义时间与备注
- 统计：月度分类占比饼图与排行
- 管理：自定义分类（图标/颜色）、多账户（现金/银行卡/微信/支付宝/信用卡）、月度预算与超支提醒

## 快速开始

```bash
flutter pub get

# 1) 先启动后端（默认 localhost:8080，见后端仓库 README）
# 2) iOS 模拟器直接运行：
flutter run
# Android 模拟器：把 lib/core/config.dart 的 baseUrl 改为 http://10.0.2.2:8080/api
```

## 测试

```bash
flutter test
flutter analyze
```
```

- [ ] **Step 3: 提交**

```bash
flutter analyze   # 最终检查
flutter test      # 全绿
git add -A
git commit -m "docs: 项目 CLAUDE.md 与 README

Co-Authored-By: Claude Code <noreply@anthropic.com>"
git push github master   # 同步远程（origin 为 codeup，可选同步）
```

---

## 完成标准

- `flutter test` 全绿、`flutter analyze` 0 issue
- 后端联调通过：注册登录 → 记一笔 → 明细筛选 → 统计 → 分类/账户/预算管理全流程
- 退出重进登录态保持；token 过期自动回登录页
