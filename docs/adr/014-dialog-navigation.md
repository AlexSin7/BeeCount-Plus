# 双栏弹框归属

`packages/beecount_adapter/lib/beecount_adapter.dart` 的 SettingsPane 有独立 Navigator。上游 `packages/beecount_ui/lib/src/dialogs.dart` 的 showBeeDialog 默认推到根栈，showBeeConfirm 的两个按钮却弹出调用栈。合成分类取消时复现弹框残留。桥接指定最近导航，沿用 `lib/pages/category/editor/bindings/category_edit_actions.dart` 的交易检查与仓储删除。普通单栈行为不变。其他嵌套页的 BeeDialog 也局限于所属栏，升级时检查上游是否已统一。
