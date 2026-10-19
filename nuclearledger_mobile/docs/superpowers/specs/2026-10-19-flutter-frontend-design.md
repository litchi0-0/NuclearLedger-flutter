# NuclearLedger Flutter 前端设计

> 日期：2026-10-19
> 后端参考：`/Users/zigguo/zigguo/server`（Spring Boot，API 文档见其 `API_DOC.md`）

## 一、目标与范围

为 NuclearLedger 记账后端编写 Flutter 移动端，覆盖后端全部接口：

- 认证：注册 / 登录 / 获取当前用户（JWT，7 天有效）
- 记账记录：增删改查 + 按类型/分类/账户/时间筛选
- 分类管理：CRUD（后端注册时自动创建 12 个默认分类）
- 账户管理：CRUD（6 种账户类型，后端自动维护余额）
- 预算管理：按月设置分类预算或总预算，CRUD

不在本期范围：多 App 切换、离线缓存、推送、国际化（仅中文）。

## 二、技术选型

| 项 | 选择 | 理由 |
|----|------|------|
| 状态管理 | flutter_riverpod | 编译时安全，AsyncNotifier 天然匹配 API 调用 |
| 网络 | dio | 后端文档推荐，拦截器体系成熟 |
| 持久化 | shared_preferences | 仅需存 token + 用户信息 |
| 图表 | fl_chart | 统计页饼图 |
| 格式化 | intl | 日期（yyyy-MM-dd HH:mm:ss）与金额 |
| Model | 手写 fromJson/toJson | 不引入代码生成，保持依赖简单 |

后端地址：iOS 模拟器场景默认 `http://localhost:8080/api`，App Key `nl_flutter_2026`，集中定义在 `core/config.dart`。

## 三、架构：Feature-first

```
lib/
├── main.dart
├── core/                     # 共享层
│   ├── config.dart           # baseUrl / appKey 常量
│   ├── network/
│   │   ├── api_client.dart   # Dio 单例 + 拦截器（token 注入、401 处理、ApiResponse 解包）
│   │   └── api_exception.dart
│   ├── theme/                # Material 3 主题（浅色/深色）
│   ├── widgets/              # 通用组件（金额展示、空态、错误态、确认删除对话框）
│   └── utils/                # 日期格式化、金额格式化（¥，两位小数）
└── features/
    ├── auth/                 # 登录注册页 + User/LoginResult model + AuthNotifier
    ├── transaction/          # 明细页 + 记一笔/编辑页 + Transaction model + 筛选
    ├── stats/                # 统计页（饼图 + 分类排行）+ 本地聚合逻辑
    ├── category/             # 分类管理页 + Category model
    ├── account/              # 账户管理页 + Account model
    └── budget/               # 预算管理页 + Budget model + 进度计算
```

每个 feature 内部结构：`models/` + `api/`（ApiService，方法返回解析后的 model）+ `providers/`（AsyncNotifier）+ `pages/`（+ 局部 widgets）。

## 四、页面结构

### 导航骨架

- `SplashPage`：启动时从 SharedPreferences 恢复 token，已登录 → 主页，未登录 → 登录页
- `HomePage`：底部 3 Tab（明细 / 统计 / 我的）+ Scaffold 中央悬浮 ➕ 按钮进记一笔

### 明细页（Tab 1）

- 顶部月份切换（`‹ 2026年10月 ›`）+ 筛选按钮（弹出底部面板：类型/分类/账户）
- 月度总览卡：本月支出 / 收入 / 结余
- 交易列表：按日分组（日期分隔行含当日收支小计），条目显示分类图标（颜色圆 + icon 字符）、备注/分类名、账户、金额（支出红 −，收入绿 +）
- 点击条目 → 编辑页；滑动删除（确认对话框）
- 下拉刷新

### 记一笔 / 编辑页（复用）

- 支出/收入 `SegmentedButton` 切换（切换时分类网格同步切换）
- 分类九宫格（icon + 名称，选中高亮，颜色取分类 color）
- 金额输入框（数字键盘，>0 校验）
- 账户选择（底部弹层，列表单选，显示账户名 + 余额）
- 日期时间选择（默认当前时间）
- 备注文本框（可选）
- 提交校验：金额>0、必选分类/账户；提交按钮 loading 防重复

### 统计页（Tab 2）

- 月份切换（同明细页）
- 支出/收入切换
- 饼图：分类占比（fl_chart PieChart，分类色取后端 color）
- 分类排行列表：分类名 + 金额 + 占比 + 进度条
- 数据来源：`GET /api/transactions?startDate=…&endDate=…` 全量拉取后本地按分类聚合

### 我的页（Tab 3）

- 用户信息卡（昵称、用户名、注册时间）
- 入口列表：账户管理 / 分类管理 / 预算管理 / 退出登录（确认后清 token 回登录页）

### 分类管理页

- 支出/收入 Tab 分组列表（色块 + icon + 名称）
- 新增/编辑：名称必填，icon 标识（预设列表选择），颜色（预设色板选择）
- 删除：后端有账单引用时返回错误，SnackBar 展示

### 账户管理页

- 顶部资产总计（各账户余额求和）
- 账户卡片：图标、名称、类型文案（现金/银行卡/微信/支付宝/信用卡/其他）、余额
- 新增/编辑：名称、类型（6 选 1）、初始余额、图标、颜色
- 删除：有账单引用时后端拒绝，前端提示

### 预算管理页

- 月份切换（`‹ 2026-10 ›`）
- 预算列表：总预算（categoryId=null）+ 各分类预算
- 每项显示：分类名 / 预算金额 / 本月已用（实时拉当月交易计算）/ 进度条，超支红色
- 新增/编辑：月份 + 分类（可选"总预算"）+ 金额；同月同分类唯一由后端约束，错误直接展示

## 五、数据流与状态

```
UI (ConsumerWidget) ──watch──> Provider/AsyncNotifier ──> Feature ApiService ──> Dio
      ↑                        │    增删改后 invalidate 自身                拦截器：
      └── state 变化自动 rebuild └── AsyncValue(loading/error/data)          · 注入 Bearer token
                                                                          · 401 → 清 token →
                                                                            广播跳转登录页
```

核心 Provider：

- `authProvider`（`AuthNotifier`，Riverpod 2 `Notifier`）：状态 `AuthState.uninitialized / loggedOut / authenticated(user, token)`；`checkAuth()` 启动恢复、`login()`、`register()`、`logout()`
- `transactionsProvider`（family：月份 + 筛选条件）：`AsyncNotifierProvider.family`
- `categoriesProvider`（family：type）、`accountsProvider`、`budgetsProvider`（family：month）
- `statsProvider`：依赖当月交易列表做聚合，输出 `List<CategoryStat>{分类, 金额, 占比}`

## 六、错误处理

- `ApiClient` 统一解包：HTTP 非 200 或业务 `code != 200` → 抛 `ApiException(message)`
- Dio 网络异常（连接超时/无路由）→ 转为 `ApiException("无法连接服务器，请检查网络")`
- 401 → 清除本地 token，发出全局事件回登录页（登录页路由替换，清栈）
- UI：`AsyncValue.guard` + `when`；错误态展示错误文案 + 重试按钮；操作失败 SnackBar 展示后端 message

## 七、测试

- Model 单测：各 feature model 的 `fromJson`（用 API 文档中的真实返回样例）
- 统计聚合单测：多笔交易按分类求和、排序、百分比、空列表
- `AuthNotifier` 单测：登录成功态流转、logout 清理（SharedPreferences 用 mock）

## 八、实施顺序（每步一次 git 提交）

1. 项目基础：依赖 + core（config/ApiClient/异常/主题/工具）+ Splash + 路由骨架
2. 认证模块：登录/注册页 + token 持久化 + 401 拦截
3. 记账模块：明细列表（月切换/筛选/按日分组）+ 记一笔 + 编辑/删除
4. 统计模块：聚合逻辑 + 饼图 + 排行
5. 分类管理
6. 账户管理
7. 预算管理
8. 完善项目 CLAUDE.md（结构说明、运行方式、后端地址说明）+ README

## 九、风险与备注

- 后端无分页接口，明细页一次拉整月数据；记账 App 单月数据量小，可接受
- `transactionDate` 筛选格式须为 `yyyy-MM-dd HH:mm:ss`（含空格），需 URL 编码，Dio queryParameters 自动处理
- 余额展示以后端 `balance` 为准；新增/编辑交易后端自动调整余额，前端只需刷新账户列表
