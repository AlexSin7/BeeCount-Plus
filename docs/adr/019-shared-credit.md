# 共享授信的边界

BeeCount 4.2.0 的 `lib/utils/credit_card_amounts.dart` 按单卡有符号余额推算额度。`lib/pages/account/overview/widgets/account_sections.dart` 和 `detail/widgets/account_detail_sections.dart` 分别渲染列表及详情。共享时仅替换额度视图。各卡负余额逐卡转正求和，正余额不抵扣，超额时进度截断但百分比不截断。授信不足不阻止记账。官方净资产和 `lib/utils/credit_card_statement.dart` 不变。

共享组仅存本地独立文件，使用 UUID、币种、整数额度及成员 syncId。手动选择同一授信的卡，不推断同名银行。允许空组供新建卡选择。只解析个人原生信用卡，隐藏卡仍占用。账户或统计不完整时禁用估算。旧开关位保持，增加位 4。`lib/data/repositories/local/local_account_repository.dart` 已为新卡生成稳定身份。编辑时保留原始独立授信。账户保存成功再关联，关联失败返回已保存状态，用户从管理页重新加入，无需再建卡。

适配器使用官方账户流和全账户统计，入口复用官方页面、表单及弹层。插件只负责独立计算、校验、文件存储。云端不传输共享组，迁移先恢复原生账户再导入同身份备份。所有验收用合成账户。
