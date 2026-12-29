# BeeCount Plus 设计审计 · 2026-12-23

依据均相对 upstream/BeeCount。克隆 main 9cfb8092164ba095a61ae6f9750af6c512cf5bb5，GitHub latest 与本地 tag 4.2.0 一致，锁定 636cc7229b28f808da51fdeb6fe602cc9d1dc9e7。pubspec.yaml 保留 0.0.1，由 .github/workflows/release.yml 注入发布版本。Dart ^3.6.0，CI Flutter 3.27.3。pubspec.lock 固定解析，直接使用 flutter_riverpod ^2.5.1、drift ^2.20.2、sqlite3_flutter_libs、shared_preferences、uuid。packages/ 下 beecount_ui、beecount_business_ui 提供组件，agentcore、flutter_ai_kit 系列及 flutter_cloud_sync 系列为路径依赖。没有发现可直接装载两项扩展的运行时协议。

|范围|代码依据与设计结论|
|---|---|
|启动与路由|lib/main.dart 的 ProviderScope、globalNavigatorKey，lib/app.dart 的根 Navigator 和深链分发。保留导航栈，在页面中注入组合器。|
|本地数据|lib/data/db.dart 的 BeeDatabase schemaVersion 38、onUpgrade、Accounts、Transactions、RecurringTransactions。lib/providers/database_providers.dart 注入 LocalRepository 和可选 ChangeTracker，禁止另开主库或跳过跟踪。|
|账户|lib/data/repositories/local/local_account_repository.dart 创建时补 UUID，syncId 可空，余额由 initialBalance 和原币 amount 增减，排除共享账本，估值账户另算。lib/pages/account/account_edit_page.dart 继续负责初始金额。隐藏账户仍计净值，不能用 hidden 实现分组。|
|交易|lib/data/repositories/local/local_transaction_repository.dart 和 lib/pages/transaction/transaction_editor_page.dart 管理原生记录。currencyCode 是交易币种，nativeAmount 是本位币快照。lib/pages/transaction/recording/bindings/transfer_inline_accounts.dart 拒绝新异币转账，两端余额都使用 amount。见 ADR 001。|
|资产与汇率|lib/pages/account/overview/bindings/account_overview.dart 使用 allAccountStatsProvider 和 netWorthBreakdownByCurrencyProvider。lib/providers/statistics_providers.dart 通过刷新信号读取聚合。lib/providers/currency_providers.dart、lib/services/currency/{exchange_rate_service,rate_math}.dart 中 1 quote = rate base，手动优先。仅对同一批余额进行只读分组，缺价拒报总额。|
|备份与同步|lib/cloud/sync/sync_engine.dart 的 downloadAndRestoreToCurrentLedger，sync_engine_{serialization,apply,outbox}.dart，lib/services/export/full_data_export_service.dart 及 lib/services/data_import_service.dart。官方导入可能重建身份，恢复需重新核验，独立元数据不得假定随备份转移。共享编辑者有 syncIdOverride，不能按本地 id 猜测。|
|入口|lib/services/data/recurring_transaction_service.dart 负责周期生成，lib/services/platform/{quick_actions_service,app_link_service}.dart 处理快捷操作，lib/services/billing/bill_creation_service.dart 包含名称及默认账户匹配，lib/agent/tools/local_agent_tools.dart 为 Agent 工具。收入、支出、退款、转账、编辑、删除、导入和自动入口维持原生，未验证前不得将母账户传入这些路径。|
|视觉|lib/theme.dart、lib/styles/tokens.dart、lib/pages/shared/scaffold/widgets/page_scaffold.dart 保留皮肤。lib/pages/main/home_page.dart 注入 header、reminders、journal，packages/beecount_business_ui/lib/src/app_profile/home_layout.dart 已按高度 620 分支。lib/pages/main/analytics/widgets/analytics_content.dart 已使用 LayoutBuilder。复用组件和原控制器，布局不执行写入。|
|平台与测试|ios/Podfile 最低 15.5，ios/Runner/Info.plist 手机支持竖屏和左右横屏，iPad 另支持倒置。test/、integration_test/、.github/workflows/{release,cloud-sync-baseline,ai-eval}.yml 分层。依 AGENTS.md 不向已安装应用运行集成测试。|

## 设备证据

[Apple 规格](https://www.apple.com/iphone-duo/specs/) 列出内屏 1878×2670、外屏 1398×2034 物理像素，短长比约 0.703 和 0.687。不能从物理尺寸推定当前逻辑窗口。[HIG](https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo)、[UIKit 指南](https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo)、[Apple 技术讲座](https://developer.apple.com/videos/play/tech-talks/111461/) 指出折叠可在运行中改变窗口，内屏可分屏，Safe Area 可不对称，预留区包含相机与折痕。不能只在激活或启动时测量。[Flutter 建议](https://docs.flutter.dev/ui/adaptive-responsive/best-practices) 对实际约束响应。采用 600/840 初始阈值，按高度、字体和安全区降级。Xcode 27.3 有 Duo 设备类型，仅安装 iOS 26.5 runtime，未见可用 Duo。逻辑尺寸、安全区具体值、前后台行为、Flutter 3.27.3 对新预留区的映射与真机均未验证。

## 许可

LICENSE 第 1.0 版附商业付费、修改版源码公开、版权和标识保留及商标条件。未获发布授权，不推送。公开义务与私有使用的适用范围需向权利人确认。THIRD-PARTY-NOTICES.md 记录 51 项直接依赖检查，Flutter BSD-3-Clause，含 MIT 等，不能替代分发前逐项复核传递依赖。COMMERCIAL_LICENSE.md 另列商业许可。

## 共享额度扩展

`plugin_shared_credit` 独立计算和存储，由 `beecount_adapter` 管理交互，宿主补丁通过 Riverpod 订阅官方账户与统计。功能位 4，旧值 0 至 3 不变。详见 [ADR 019](docs/adr/019-shared-credit.md)。
