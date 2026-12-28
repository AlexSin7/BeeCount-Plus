# 006 iOS 27 启动兼容性

0.1.0 链接 SDK 27.3，缺少场景清单。两次 iOS 27.2 崩溃的主线程顶部均为 UIKitCore 的 UIApplicationEvaluateRuntimeIssueForNoSceneLifecycleAdoption。系统原始报告留在本机，禁止提交。Apple 文档见 https://developer.apple.com/documentation/uikit/transitioning-to-the-uikit-scene-based-life-cycle 。

保持 Flutter 3.27.3，在隔离副本通过 patches/ios-scene.patch 接入单窗口代理，初始化原始 Flutter 主控制器后注册插件，保留通知、快捷操作和 URL 转发。应用身份、主数据库和同步协议保持原样。0.1.1 (2) 发布前要求 IPA 中具备场景声明和代理类，0.1.0 应被拒绝。真机回归应测试冷启动、返回前台、内外屏切换和深链。若上游已迁移场景生命周期，应先审核再移除此补丁。
