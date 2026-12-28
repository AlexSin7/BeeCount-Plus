# 007 内外屏遮挡处理

0.1.1 的 BeePageHeader 仅给页头做 SafeArea，MinePage 的列表仍可能跨入侧边状态区域。lib/app.dart 根 Scaffold 的 extendBody 允许内容在浮动导航下滚动。0.1.2 在独立 iOS 补丁的 LedgerWindow 上读取当前窗口安全区、状态栏矩形及 iOS 27.1 起的 UIView.reservedRegions(kind: .occlusion)，仅传几何值。Flutter WindowGuard 在窗口变化、恢复前台和原生布局变化时更新，丢弃不同尺寸或过期结果。左右分别避让并移除已消费的 MediaQuery 边距，保留系统上下安全区，导航和弹窗使用可用宽度。当前策略为侧边遮挡保留整列，可能缩窄内容。未处理半折叠的 division 分区。自适应打开时由 Scaffold 分配底栏高度，关闭时保留原浮动滚动效果。系统遮挡保护在 iOS 上独立生效。

验收用 457×678、951×669 的模拟窗口及假设的 76 点侧边预留区，非设备实测参数。通过官方 MinePage 和 LedgerTabBar 检查设置按钮、列表边界和末项点击。真实设备的状态栏、摄像头形态及内外屏连续变化待用户复测。没有修改账目、数据库或官方子模块。参考 https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo 和 https://developer.apple.com/documentation/uikit/uiviewreservedregion 。
