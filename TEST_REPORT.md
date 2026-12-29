# BeeCount Plus 验收报告 · 2026-12-23

**判定为开发预览，未通过生产验收。** 所有账务测试均使用合成数据。未安装、未签名分发、未访问用户账单或生产同步。版本为 BeeCount 4.2.0，SHA `636cc7229b28f808da51fdeb6fe602cc9d1dc9e7`，独立 SDK Flutter 3.27.3 / Dart 3.6.1。Flutter macOS arm64 SDK 归档 SHA-256 `20d1ca79dad65f9f9fcd4c31bdbbbcc2237aa0cd384a83d6dff795d44fe1039a`，与发布清单一致。

## 执行结果

| 检查 | 实测 |
|---|---|
| `flutter test --no-pub -r expanded` 原始副本 | 3,060 通过、7 上游跳过、3 失败 |
| `scripts/run_tests.sh` 集成副本的官方全套 | 3,060 通过、7 上游跳过、3 失败。脚本保留非零状态 |
| 四个包 `flutter analyze` 及测试 | 均无诊断。adapter 4、adaptive 2、core 4、multi_currency 3，共 13 通过 |
| 官方与集成 `lib` 对比 | 各 181 条，其中 6 警告、175 提示、0 错误。忽略行号后诊断清单一致 |
| `scripts/host_tests.sh --dart-define=PLUS_CAPTURE=true` | 16 通过，含四种配置、1 项事务故障、11 项宿主页面模拟及 Golden 比对 |
| 上游维护 | 4.2.0 检查、隔离 clone、重复 bootstrap、补丁应用/撤销/重应用、无效参数及缺少回滚历史时安全退出均实测。Actions YAML 与 run 块语法检查通过，无远端执行 |
| Flutter bundle | 生成 kernel_blob.bin，SHA-256 `ef956430be6491658766c521d9ad3ca42f4ab9c23af19f8eb8b71c4b285e1135` |
| Android | 实际 `flutter build apk --debug --no-pub` 停在 SDK 缺失。系统未找到 Java Runtime，无 APK |

[原版输出摘录](docs/evidence/original.txt) · [集成输出摘录](docs/evidence/release-test.txt) · [诊断哈希](docs/evidence/diagnostics.txt) · [截图回归摘录](docs/evidence/selection.txt) · [阶段记录](docs/PHASES.md)

三个失败是 `test/pages/report/annual_report_v4_test.dart` 取消生成报告，及 `test/widgets/v4_cloud_configuration_test.dart` 公开版本 MockClient 与多设备静默探针。原版年报单独复跑 6 通过、1 失败，出现 SharedPreferences MissingPluginException 和 LoggerService 未清理计时器。云配置两项未完成根因分析。未删除、改写或额外跳过测试。

## 财务和布局证据

A 以 7.20 和 0.92 折算得 CNY 21,800。B 官方内存库支出 USD 100 后得 21,080。C 同库试验端口换汇后为 USD 800、HKD 5,773、CNY 10,000，额外费用折合 4.60，参与统计的记录只有原支出和费用。D 改报价后旧成交 7.78 不变。E/F 验证分组存储、开关和原生记录，未在实际卸载重装环境验证。G 临时目录迁移、改名及错误 ID、汇率缺失、冲突、损坏恢复、重复检查均有覆盖。H 通过 SQLite trigger 使第二笔失败，确认整体回滚，重试成功、重复提交不增加，删除费用后再试被拒绝。未模拟真实进程被杀及云同步中断。

[11 页截图一览](docs/preview.png) 覆盖首页、账单搜索、交易详情、记账、资产、统计、转账、Plus 设置、日历、母账户及换汇。每页 1024×850 捕获，再依次模拟 320、375、390、430、500、600、700、768、820、840、1024、1366、390 宽度及 844×390、390×844。横屏录入溢出修复后回归通过。真实原生编辑器和转账页输入 128 和 draft note 后保留，没有新增交易。换汇试算保留 128.50。独立组件还测了弹窗、键盘、暗色、字体缩放、安全区、前后台切换。以上均为 Flutter Widget 模拟，未验证 Duo 实机或模拟器。

## 侵入指标

1 个桥接补丁，13 个官方文件 +110/-15。四包 lib 共 1,117 行，包含适配层，不含测试。上游子模块无改动。构建副本额外由工具生成 pubspec.lock +28 及 ios/Podfile.lock 26 项校验值替换，合计副本 15 文件 +164/-41。这两份锁变化未纳入桥接。依赖接口有 `allAccountsStreamProvider`、`allAccountStatsProvider`、`effectiveRatesProvider`、`accountFeatureEnabledProvider`、`TransactionEditorPage`、`BeeHomeLayout`、`RecordingFrame`、`BeePageBody` 和两个详情页。组件字段和导航变更维护风险中等，跨币转账和同步语义风险高。官方数据库无迁移改动。

## iOS 构建回读

Xcode 27.3、iOS SDK 27.3、CocoaPods 1.16.2。首次缺 Pods，安装后 Flutter 直接构建报告旧 Pod deployment target。按官方 Runner 的 15.5 参数调用 xcodebuild 成功。一次原目录复建遇到 Finder 文件扩展属性导致 Flutter 内部签名阶段失败，改用独立临时 DerivedData 后执行 `PLUS_OFFLINE=1 scripts/build_ios.sh` 再次成功。生成未签名 arm64 Runner.app，主程序、App.framework、Flutter.framework 均通过 lipo 校验。压缩包 `Runner-unsigned.zip` 已测试可解压，SHA-256 为 `a78a64907d374a7ced7d6d0a3dcc39b172da68ce0f4780e57ac2a873ed27d8f4`。包内仍为官方标识 com.tntlikely.beecount，版本 0.0.1，最低系统 15.5。未制作 IPA，未安装，未做启动验证。Xcode 存在依赖警告，包括 in_app_review 的 PrivacyInfo.xcprivacy 处理规则，分发前需审查。

## 0.1.9 · 2026-12-24

- 在合成内存账本上通过 SettingsPane 打开真实 CategoryManagePage。修复前取消后仍有 BeeDialog，修复后取消保留编辑页及分类，确认后回到管理页，列表与仓储均无目标分类。原生父子分类关联保护及清理测试通过。
- 四包静态检查与 26 项测试通过。首次组合脚本在新分组的异步读回断言处停止。调整测试等待文件落盘并核验 ID 后，分开重跑宿主 31 项及上游全量。隔离固定日期截图套件 31 项通过。分组新增、取消、超长名称、改名、390/951 宽度切换及账户和流水数量均有断言。见 [窄屏](docs/duo/0.1.9/group-390.png) 和 [宽屏](docs/duo/0.1.9/group-951.png)。
- 上游集成副本 3060 通过、7 跳过、3 失败。annual_report_v4_test 的取消与 v4_cloud_configuration_test 的公开版本及多设备探针同原基线。四个变更宿主文件单独 dart analyze 无诊断。桥接补丁累计 25 文件 +434/-120，原有 iOS 补丁 2 文件 +145/-5。独立包 lib 顶层 Dart 文件共 2525 行。无数据表、迁移、同步协议变化。未连接生产账本或验证 Duo 真机。
- iOS 首次构建因 iCloud 移出 Flutter 工具文件而超时。恢复并读回后，在同一隔离副本复用 DerivedData 重跑 Xcode Release 和原打包流程。arm64 检查及 unzip 校验通过。Xcode 提示小组件内部构建号为 1，打包脚本已统一，解压回读主程序和小组件均为 0.1.9 (10)。仍有 in_app_review 隐私清单构建警告，未做商店分发审核。未签名 IPA 的 SHA-256 为 `d0a1d69f9417ed92099816251e341fb35d422eee41eb5c6aab3da2c3c3554de9`。

## 2026-12-28 发布复核

补录 0.1.0 至 0.1.9 的十个公开标签，每个快照经逐文件复验和桥接补丁正向、反向检查。0.1.9 沿用已验证的 Build 10，应用代码与补丁未变，未另造同版本安装包。四包 26 项、宿主测试 31 项复测通过。订阅已下载核对 24816661 字节，摘要与上方 IPA 一致。版本来源说明见[发布清单](docs/RELEASES.md)。

十份公开 ZIP 匿名下载后与本地快照逐文件核对，文件清单、权限、内容和各自发行摘要一致。十份私有 IPA 校验主程序与扩展版本、GitHub 附件大小和 SHA-256。两仓库最新版本均为 v0.1.9。完整上游复测 3060 通过、7 跳过，原有 3 项失败，静态分析双方各 181 项且无新增。首次截图复测 30/31，资产页月度趋势图随当前日期延长，差异 3428 像素。仅在隔离截图副本固定原图日期 2026-12-24，未改基准图或容差，重跑 31/31 通过。历史标签保持原测试脚本，跨日期复测请用主线修正后的脚本。

## 0.1.10 · 银行卡与折叠布局

合成账本，四包 28 项、宿主 31 项、固定日期截图套件 31 项和云端发布脚本 10 项通过。模拟 457 逻辑宽度、80 侧栏时详情宽度由 297 修正到 377。普通卡与母卡各计一行，折叠再展开后选中币种保持。上游全量 3060 通过、7 跳过、3 失败，仍为年度报告取消和两项云配置。静态分析未新增诊断。桥接补丁累计 25 文件 +468/-132，iOS 补丁 2 文件 +145/-5，独立包 lib 顶层 2518 行。没有改动账务、数据库、同步协议或原始子模块。未做 Duo 真机验证。

0.1.10 Build 11 私有工作流 build、feed 均通过。匿名下载公开源码 ZIP 与本地归档一致。Mac 从原订阅回读 11 个版本的清单，最新 IPA 24,804,520 字节，与私人 Release 的 SHA-256 一致，主程序和小组件均为 0.1.10 (11)。未安装到用户设备。

## 0.1.11 · 新建记账选择钱包

在旧版复现一级列表找不到母账户。修复后，合成账本 CNY 新建页可同时看到 CNY、HKD、USD。选择 HKD 支出 100，仅 HKD 从 5000 变为 4900，折算额 92 CNY。另测 CNY 收入 100，仅 CNY 从 10000 变为 10100。保存前解绑阻止写入。覆盖二级返回、窗口切换、隐藏金额和原银行卡结算。四包 31 项、宿主及固定日期套件各 34 项通过。静态检查未新增问题。未读取真实账本，未做真机测试。桥接累计 25 文件 +588/-158，iOS 补丁未变，独立包 lib 顶层 2565 行。

0.1.11 Build 12 私有云端构建及部署通过。Mac 从原订阅回读 12 个版本，最新 IPA 24,810,995 字节，SHA-256 与私有附件一致，主程序和小组件版本已核对。公开源码包经匿名下载比对。上游 3060 通过、7 跳过、3 项原有失败（年度报告取消及两项云配置），发布脚本测试 10 项通过。
