# 资产页入口与分组编辑

`lib/pages/account/accounts_page.dart` 用 `_bankStyle` 注入官方标题、卡片、菜单、字段、开关、币种选择与确认弹框。`overview/bindings/account_overview.dart` 空态复用加号，`assets_card_actions.dart` 只在多币种开启时隐藏重复添加项。关闭后保留官方创建流程。

`packages/beecount_adapter/lib/groups.dart` 将分组管理和编辑分开。钱包只管理，右上角更多容纳刷新、备份和合并恢复。新增及编辑共用 GroupEditor。表单保留控制器与临时关联，只有保存才按原稳定 ID 重新核验并交给 GroupStore。原生账户批量创建仍走原有事务。单栏和双栏共用状态，720 逻辑像素、320 高度与字体条件只用于内容排版。

更新上游时检查 BankFormStyle、BeeMenuRow、BeeCurrencyPicker、BeeDialog 及资产页入口。不要自动将被隐藏或无法核验的账户改绑到同名账户。
