# 新建收支按母账户选择钱包

`lib/pages/shared/selectors/account_selector.dart` 先取原生账户并保留账本访问过滤。普通账户仍按记账币种筛选，完整母账户从币种过滤之前的可见、可交易账户中解析。`packages/beecount_adapter/lib/wallet_picker.dart` 逐一核对稳定标识和币种。缺失、冲突、隐藏或损坏的分组回退原生候选，不自动选择同名账户。只有本地个人非共享账本的新建收支使用二级菜单，历史编辑、转账和旧式横排入口保持原行为。

`lib/pages/transaction/recording/bindings/amount_editor_sheet.dart` 选择普通子账户会保留输入数字并切换其计价币种，清除旧币种汇率。只有明确选择带结算标记的项才沿用原币种和实扣确认。提交前重读分组、账户身份、可见性和账本。缺汇率由原生保存逻辑阻断。`recording_save.dart` 只接收原生子账户 ID。未更改数据库、迁移或同步协议。

测试用临时目录和内存账本。分组文件写入需要在 Flutter 测试的 runAsync 内执行，缺失桌面小组件插件的提示与选账回归无关。
