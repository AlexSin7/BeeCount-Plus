# 013 · 0.1.8 多币种银行卡表单

对照 `lib/pages/account/account_edit_page.dart` 的标题、卡片、输入、币种入口和底栏。宿主通过 `BankFormStyle` 提供 `V4PageScaffold`、`BeePageHeader`、`BeePageBody`、`BeeSurface`、`BeeField`、`BeeMenuRow`、`BeeCurrencyPicker`、`BeeButton` 和 `showBeeConfirm`，适配包不依赖宿主包。多币种新建只支持银行卡，因此显示固定的银行卡类型，不提供无效的信用卡等选项。支持的币种仍按插件精度白名单过滤。

在窄屏使用单列滚动，宽屏开启自适应时分列显示基础信息和余额。保存前逐字段校验，确认框取消时继续保留草稿。原生账户创建、独立分组文件和事务逻辑不变。已有分组的关联编辑器不在本次新建表单改动范围。

[折叠模拟](../duo/0.1.8/form-390.png) · [展开模拟](../duo/0.1.8/form-951.png)

合成账本测试覆盖新增与移除 USD、空余额阻断、折叠和展开后保留输入、取消确认不写入、最终创建和回读。四包 26 项及宿主 30 项通过；官方全套 3060 通过、7 跳过、3 项既有失败。未验证 Duo 真机。主补丁较上版增加 35 行，未新增上游文件，未修改数据库。
