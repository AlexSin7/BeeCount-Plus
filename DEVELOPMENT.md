# 开发、签名和安装

## 目录与命令

- `packages/plugin_core` 提供开关及只读账户、汇率类型。`plugin_multi_currency` 处理金额和元数据。`plugin_adaptive_layout` 处理约束与主从导航。`beecount_adapter` 组合宿主回调、UI、本机文件和试验性事务协调器。
- `scripts/bootstrap.sh` 初始化锁定子模块和隔离副本并解析依赖。SDK 需 Flutter 3.27.3、Dart 3.6.1。项目内 `.tools/` 和 `.run/` 不提交。SDK 安装包校验值见测试报告。
- `scripts/verify_integration.sh` 对比原版与候选静态诊断，编译错误或新增诊断失败。`scripts/run_tests.sh` 执行四包、宿主和上游全套测试，遇到错误停止。`scripts/host_tests.sh --dart-define=PLUS_CAPTURE=true` 启用像素比对，基准是 macOS arm64、英文、1024×850、Flutter 内置 Roboto。宿主日历和日期默认依赖运行日，跨日或平台渲染差异需要人工复核。不得为消除失败直接覆盖 Golden。

## iOS

使用 Xcode、可用的 iOS SDK 和 CocoaPods 1.16.2。运行 `scripts/build_ios.sh` 请求未签名 Release。仅当命令成功且核实 Runner.app 后才能继续。当前工作区的本地 gem 隔离在 `.tools/gems` 内。项目采用 `ios/Podfile` 的最低 15.5 和官方 Runner、Widget 工程。Flutter bundle 不能直接安装。

在隔离副本打开 `ios/Runner.xcworkspace`，选 Runner 和 Widget Extension，在 Signing & Capabilities 设置自己的 Team、独立 Bundle ID、对应的 App Groups 和授权配置。核对 iCloud、Keychain、URL Scheme 等依赖，不得使用官方身份或生产容器。构建后用 `plutil -extract CFBundleIdentifier raw <Runner.app/Info.plist>` 确认实际 ID 与现有应用完全不同。仅对隔离测试设备用 Xcode Run 或 Devices and Simulators 安装。正式归档用 Product → Archive，在 Organizer 按获准的签名方式导出。证书、描述文件、导出配置和密钥不入库。没有独立 ID 或合法授权时停止安装，不能覆盖已有应用。禁止对用户安装包运行 Flutter 设备集成测试。

## Android

按原项目配置 JDK 17、Android SDK 36、NDK 27.0.12077973 和 Gradle。`scripts/build_android.sh` 请求 debug APK。仅在独立测试包名核验后才能安装，不能直接覆盖商店版本。签名发布不在本次范围。

当前 `scripts/build_ios.sh` 先执行 `flutter build ios --config-only` 与 `pod install`，再以临时 DerivedData 运行无签名 Xcode Release。命令行最低系统沿用 Runner 的 15.5，避免修改生成的 Pods 工程。输出 `artifacts/ios.*/Runner.app` 与 `Runner-unsigned.zip`，仅用于结构与架构检查。**禁止用官方包名覆盖设备上的正式应用。**
