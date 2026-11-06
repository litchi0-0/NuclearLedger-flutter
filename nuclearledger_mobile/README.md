# 核记账 · NuclearLedger

Flutter 记账本，支持本地账本和 NuclearLedger 服务器账本。两种模式使用相同的明细和统计界面。

- **明细**：按月查看收入、支出和结余；点击「记一笔」新增，点击已有账单编辑或删除。
- **统计**：底部打开「统计」，查看所选月份及其前五个月的收支柱状图，点柱子看金额。下方可切换收入、支出，查看当月分类占比和排行。
- **服务器账本**：在本地账本右上角点云朵图标，登录或注册。登录后账单读写走 Spring Boot，统计根据同一批服务器账单计算。可从右上角菜单刷新或退出。重新打开应用需要重新登录。

**悬浮桌宠「核桃」**：核桃悬浮在明细和统计页上方，待机时会轻浮、摇叶和眨眼。拖动可贴到任一侧，轻点互动并各加 1 点好感和成长，长按直接记账。每成功新增一笔也加 1 点成长，达到 5 / 20 / 60 点解锁展叶、花苞和开花。成长和显示设置在右上角账本菜单。进度保存在当前设备，在本地和服务器账本之间共享。[桌宠设计与 AI 手记规划](docs/悬浮宠物设计.md)。

Android 可在账本菜单开启「跨 App 悬浮」。首次需在系统设置授权；切到桌面或其他 App 后可轻点核桃互动，长按返回并记账。iOS 支持 App 内悬浮。

规划中：[核桃果园：五阶段成长、种树与重复领种](docs/核桃果园设计.md)。

## 运行

需要 Flutter 3.47 / Dart 3.13。先用 `flutter devices` 查看可用设备。

```sh
flutter pub get
flutter run -d chrome
flutter run -d macos
```

服务器模式需启动 NuclearLedger 后端。本机后端目录为 `/Users/zigguo/zigguo/server`，按该项目文档启动 MySQL 和 Spring Boot。默认地址是 `http://localhost:8080/api`，Android 模拟器使用 `http://10.0.2.2:8080/api`。真机或其他部署可指定地址：

```sh
flutter run -d <设备ID> --dart-define=LEDGER_API_URL=https://你的服务域名/api
```

默认 App Key 为 `nl_flutter_2026`；如需更换，可使用 `--dart-define=LEDGER_APP_KEY=...`。账号按 App Key 隔离；如果原账本属于 Web 应用，请用 `--dart-define=LEDGER_APP_KEY=nl_web_2026` 连接同一套账本。公开部署请使用 HTTPS；Android 的本地 HTTP 设置仅用于 Debug 构建。

### 远程连接排查

- **SSH 登录失败**：用 `ssh -v 登录用户名@服务器IP` 重试。若提示 `Permission denied`，连接已到认证阶段，核对登录用户名和私钥；若提示连接超时，检查来源网络、云安全组和 SSH 端口。
- **网页打不开**：用 `curl -v --connect-timeout 5 https://部署域名/` 检查。若 443 拒绝连接，先检查 HTTPS 入口是否监听 443，再检查防火墙和云安全组规则。HTTP 首页能打开，只能说明该网页入口有响应，还需用实际部署的域名和 API 地址单独验证后端。

`www.cshyt.com` 的 Nginx 站点配置在服务器的 `/etc/nginx/conf.d/tech-portfolio.conf`，同时监听 80 和 443。Let's Encrypt 证书由 `certbot.timer` 自动续期，续期成功后会检查配置并重载 Nginx。维护时可执行 `sudo certbot renew --cert-name www.cshyt.com --dry-run` 验证续期，再从外网访问 HTTPS 首页。

## 导入账单

在当前账本右上角点「导入账单」，可直接选择鲨鱼记账明细。支持 UTF-8（可带 BOM）及带 BOM 的 UTF-16，支持逗号或 Tab 分隔。需要 `日期`、`收支类型`、`类别`、`金额` 四列，`备注` 可选。日期示例：`2026年01月01日` 或 `2026-01-01`；类型填「收入」或「支出」；金额填正数，最多两位小数。

- **本地账本**：校验整份文件后写入设备或浏览器。
- **服务器账本**：先选择目标账户，再按收支类型和名称匹配分类，缺少的分类会自动创建。后端逐笔写入并更新目标账户余额；中途失败时，已成功的账单会保留，可重新选同一个文件和账户继续。
- **导入旧版的本地账本**：登录后，从右上角菜单选择「导入本地账本」。这会复制账单到所选服务器账户，本地账单仍保留。

去重按日期、类型、类别、金额、备注及出现次数比较，服务器模式只比较目标账户。同一份文件导入同一个账户不会增加笔数；编辑或删除过的原始账单，再导入时可能重新加入。当前接口没有服务端批量事务或幂等键，请避免在多台设备同时导入同一文件。后端当前也未串行化同一账户的并发余额更新，批量导入时请避免其他设备同时写入该账户。

## 验证

```sh
flutter analyze
flutter test
# 仅使用隔离测试服务：测试会注册临时账号并创建、修改、删除合成账单
LEDGER_TEST_API_URL=http://127.0.0.1:18080/api flutter test test/backend_integration_test.dart
```

如需核对真实导出文件，设置 `SHARK_LEDGER_FILE` 为附件路径、`SHARK_LEDGER_TOTALS` 为「总笔数,收入总分,支出总分」，再运行 `flutter test test/attachment_test.dart`。原始账单和对账基准均不入库。
