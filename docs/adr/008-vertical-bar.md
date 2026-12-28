# 008 · 右侧标签栏与顶部安全区

0.1.2 在导航栈外侧扣除侧边，再由 BeePageHeader 的 SafeArea 保留顶部。系统遮挡位于右上角时可能同时浪费顶部和右边。截图只能确认现象，无法反推出真机各项 inset。

0.1.3 在 iOS 27.1 及以上读取 `verticalBarEdge` 和 `layoutGuide(for: .bar(onEdge:extent:))`。系统提供右侧矩形、可用高至少 270、内容宽至少 320 且开启自适应时，由 `TabShell` 将原生宿主 `LedgerTabBar` 的五个操作纵排。保留原点击、长按、双击和皮肤入口。右上角和侧栏单独避让。主标签内容区只有在侧栏启用时才收窄顶部的保留高度，保留可识别的非侧边遮挡，其他页面继续执行保护。系统建议左侧、底部或剩余空间不足时使用底栏。普通手机不强制竖排。宽屏我的在未选详情时显示扩展开关。

测试采用合成的 iOS 窗口、状态区和导航指南。验证 457×678、951×669、返回折叠和普通手机回退；测试还覆盖高度不足、禁用、输入保留、五个入口与长按、滚动至末项。实际 Duo 的矩形和点击范围仍需装机回读。参考 Apple 的 Preparing your app for iPhone Duo 及 Adjusting bar behavior on iPhone Duo。

0.1.3 验收记录：四包 16 项、宿主 17 项通过。全套 3059 通过、7 跳过、4 失败，含原有 3 项及一次 OrphanCleanupPage 查找滚动元素失败，单独重跑维护文件 48 项全部通过，仍需关注。截图见 [折叠](../duo/fold.png) 与 [展开](../duo/open.png)。SideStore 更新已远程回读，IPA SHA-256 `ecc4bf9c78b3c7465dc7a76cd7d3b81675c8d54cd20fe29749f96ba80279d27e`。
