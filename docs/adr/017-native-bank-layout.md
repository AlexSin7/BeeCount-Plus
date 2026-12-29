# 多币种账户列表与详情布局

`packages/beecount_adapter/lib/asset_hub.dart` 继续负责稳定 ID 解析、去重、金额折算和币种选择。`lib/pages/account/overview/bindings/account_overview.dart` 根据默认记账子账户的类型加入原生分组，未知类型归其他。全部子账户通过身份及币种校验才合并，否则原生账户仍可分别查看。类型筛选未覆盖全部子账户时也按原生账户展示。混合类型分组在全部账户中按默认记账账户归类。分组内母账户排在普通账户前，长按进入多币种管理。列表遵循账户类型图标，用户选择的分组图标仍在管理页保留。

`lib/pages/account/overview/widgets/account_sections.dart` 把母账户加入 BeeAssetTypeGroup 和 BeeCompactAccountRow。每组只算一行，行金额使用展示币种，字符串千分位处理不将整数转成浮点。`lib/pages/account/accounts_page.dart` 注入 BeeSegmented，`lib/pages/account/account_detail_page.dart` 复用详情标题、金额、操作与列表。标题下的折算合计与卡片上的当前币种余额口径不同。未变更官方表、统计、交易、同步及用户偏好。

`packages/plugin_adaptive_layout/lib/window_guard.dart` 标记已消费侧栏空间的子树。弹出的详情使用一个原生页面，原有 TabShell 和嵌套 RouteGuard 共享标记。独立新路由仍按当前窗口扣除安全距离。测试窗口为合成约束，不代表设备规格。
