# BeeCount Plus · 开发预览

针对 BeeCount 正式版 4.2.0 的编译时扩展。两项功能默认关闭。当前可验证原生账户分组、独立元数据、估值、换汇试算及响应式页面。**暂不用于真实财务数据。** 换汇事务仅在内存数据库中测试，产品入口不写入。本仓库提供源码，未发布可安装应用。

## 项目来源及版权声明

本项目是基于 [BeeCount（蜜蜂记账）](https://github.com/TNT-Likely/BeeCount) 开发的**非官方社区扩展**。原始项目由 sunxiao（GitHub: TNT-Likely）开发和维护，版权及相关权益归原作者及相应权利人所有。BeeCount、蜜蜂记账及相关名称、图标和商标归相应权利人所有。

本项目由第三方独立维护，与官方团队无隶属关系，未获官方认证或背书。BeeCount Plus 为开发代号。扩展提供单账户多币种管理、资产汇总与换汇试算、折叠屏及大屏响应式布局，以及插件管理和版本兼容机制。

本项目面向个人非商业使用、学习研究及社区技术交流。使用和分发须遵守 [原始许可](LICENSE) 与 [第三方声明](THIRD-PARTY-NOTICES.md)。原许可要求修改版公开源码。商业用途须事先取得原作者及其他相关权利人的必要授权，详见 [商业授权说明](COMMERCIAL_LICENSE.md)。

**[方案 A 公开源码仓库](https://github.com/AlexSin7/BeeCount-Plus)** 包含全部四个包、桥接补丁、构建脚本、依赖锁文件、测试和技术文档。使用子模块锁定 [BeeCount 4.2.0](https://github.com/TNT-Likely/BeeCount/tree/636cc7229b28f808da51fdeb6fe602cc9d1dc9e7)，并随版本提供可重建的源码快照。独立代码许可、商标及公开范围仍待确认。公开源码不会包含个人账单、密钥或签名材料。

本项目不保证账务准确性、数据完整性或适用性。请先完成隔离测试并核验备份，详见 [免责声明](DISCLAIMER.md)。

[版权与修改说明](NOTICE.md) · [来源署名](ATTRIBUTION.md) · [许可核对表](docs/LICENSE_COMPLIANCE.md) · [源码公开规则](docs/SOURCE_CODE_POLICY.md) · [分发规则](docs/DISTRIBUTION_POLICY.md) · [品牌](docs/TRADEMARK_POLICY.md) · [许可历史](docs/LICENSE_HISTORY.md) · [隐私](PRIVACY.md) · [安全](SECURITY.md) · [贡献](CONTRIBUTING.md)

## 获取完整源码

本机和云电脑请先阅读[双端协作说明](docs/DUAL_DEV.md)。两端共用 `origin/main`，用独立功能分支交接。

[源码与历史版本索引](docs/RELEASES.md) · [公开发行页](https://github.com/AlexSin7/BeeCount-Plus/releases/tag/v0.1.11)。仅公开源码，个人安装包单独保存。

0.1.11 完整源码 ZIP 的 SHA-256 为 `3288d7e530ba60d7f687d8ced5cbfb444cc69bbc179a9bf97678b85cc7208f8b`。校验对象为 Release 中的 `source-bfab6440d1942a234129fc7d80e0c188838c950b.zip`。

```bash
git clone --recurse-submodules https://github.com/AlexSin7/BeeCount-Plus.git
cd BeeCount-Plus
```

GitHub 默认下载的 ZIP 不含子模块内容。请使用上述命令或按 [源码快照说明](docs/SOURCE_CODE_POLICY.md) 重建。公开分支采用去除私人邮箱的独立提交，历史报告中的开发提交编号仅用于本地追溯。

## 本地运行

需要 Git、Bash、Python 3、Flutter 3.27.3。当前工作区有项目内 SDK，其他克隆需自行配置同版本。运行如下命令。

```bash
scripts/bootstrap.sh
scripts/host_tests.sh
scripts/run_tests.sh
```

集成副本位于 `.run/$(cat .run/current)`。不要在 upstream 内运行生成或打包命令。缓存完备时可设置 `PLUS_OFFLINE=1`。上游现有失败仍会令全套检查返回非零。[测试报告](TEST_REPORT.md) 区分原版和新增检查。

## 使用

1. 在「我的」顶部点击图层按钮 BeeCount Plus。分别切换多币种和自适应布局，设置持久化在本机。
2. 开启多币种后，资产页「＋」提供单币种账户、新建多币种银行卡、关联已有账户。已有账户选「关联已有账户」，不要再录入初始余额。点钱包管理分组，展开卡片可编辑或解散，右上角「⋯」可刷新汇率、备份或合并恢复。新银行卡可在本人非共享账本、账户功能启用且金额可见时选择「新建多币种银行卡」，填写至少两个币种及余额，无余额填 0。确认后创建对应的原生银行卡。母账户按默认记账子账户类型并入原生分组，长按进入管理。点开后可切换币种，标题下显示折算合计，详情卡片显示所选币种余额。编辑时可置顶排序、解除关联。个人账本新建收支时，先点母账户再选子账户。直接选钱包会切换币种，数字保持原值，请在保存前核对。带「结算」标记的选项用于保留原交易币种。异常中断请查看 [恢复说明](docs/adr/012-bank-workspace.md)。
3. 展开分组，点币种查看原生流水，菜单进入原生收入、支出或同币转账。「＋」进入默认币种支出。请核对编辑器显示的原生账户。本版不在自动入口猜测币种。汇率来自官方本机缓存，原始报价以官方主币种为基准。手动刷新沿用官方服务。换汇界面实际到账优先，再用手动价或缓存交叉价，明确是否已扣费。
4. 「备份」只导出分组关系和偏好，文件未加密，保存到受保护位置。先使用官方备份迁移官方数据，再在新设备「合并恢复」。相同分组重复导入不追加，身份、币种或已有绑定冲突会阻断整批。原生账户在导入后获得新 UUID 时需人工重新关联。无自动元数据云同步。
5. 关闭插件不会清除关联。解散分组不删原生账户和流水。卸载整个 App 可能丢失本地文件，须提前做两份备份。撤销桥接见 [上游维护](UPSTREAM_SYNC.md)。

[架构审计](ARCHITECTURE.md) · [数据边界](DATA_COMPATIBILITY.md) · [开发与构建](DEVELOPMENT.md) · [已知限制](KNOWN_ISSUES.md) · [版本矩阵](docs/compatibility.md) · [截图](docs/preview.png)
