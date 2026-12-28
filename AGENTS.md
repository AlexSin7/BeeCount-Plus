# BeeCount Plus 维护约定

始终以中文说明范围和验收。先核对 `git status --short`、`git submodule status` 和 `docs/compatibility.md`。阅读 `upstream/BeeCount/AGENTS.md`。每阶段独立中文 Conventional Commit，报告 SHA、文件、测试、风险和后续。未经授权禁止推送、发布或改用户账目。

- 上游只作可更新的只读来源。任何页面适配在 `.run/<SHA>` 验证后限定到 `patches/bridge.patch`。不能改官方 schema、迁移、生成代码、付费限制和同步协议。不得把全部宿主源码复制进扩展包。
- 禁止名称、顺序或本地 ID 跨设备绑定。新增币种需提供精度及舍入测试。缺值与零分开，缺价时不发布完整总额。严禁把试验性换汇端口接入用户数据，直至原生修改、同步失败、崩溃重试和历史快照验收完毕。重大决策写入 `docs/adr/`。
- 使用本地合成数据，Drift `NativeDatabase.memory()`、模拟偏好与独立临时目录。不得在用户已安装的包名下跑设备测试。禁止接生产服务、复用签名、记录密钥和清空用户目录。
- 执行 `scripts/bootstrap.sh`、`scripts/run_tests.sh` 和 `scripts/metrics.sh`，独立核对基线失败。页面变化还须运行 `scripts/host_tests.sh --dart-define=PLUS_CAPTURE=true` 并抽查图片。不得删除失败用例、静默覆盖截图或伪报真机结果。保留上游原皮肤和控制器生命周期，闭包中不重复保存。新增文本维护简体、繁体及英文。

## 本机与云电脑协作

- 先读 [双端协作说明](docs/DUAL_DEV.md)。唯一基准为 `origin/main`。每次开始开发执行 `scripts/dev_sync.sh status`。工作区干净时从 main 用 start 新建功能分支，跨设备接续用 resume。已有工作先核对，不自动丢弃、合并、变基或切换未提交改动。
- 每个阶段检查所有待公开提交及邮箱，运行相应测试、许可和快照检查。获得同步授权后执行 `scripts/dev_sync.sh push` 并回读 SHA。未推送或验证失败要明确说明，不能报告同步完成。交接记录分支、SHA、测试与未完成项。合入 main 后两端分别 pull 并重建变更的隔离工程。
- `archive/local-history` 仅作本地历史保留，禁止推送、合并至公开分支或使用 `--all`、`--mirror`、强推。GitHub 代码同步不含发布应用、更新订阅或接触私人账本的授权。

每次版本更新执行 [发布清单](docs/RELEASES.md)，分开核验公开源码、私有安装包和订阅回读。公开目标为 AlexSin7/BeeCount-Plus，禁止直接推送本地 main。未经本次授权不对外写入。

## 公开隐私检查

提交和合并均使用 GitHub 公开登录名及 noreply 邮箱。网页或 CLI 不能确认合并身份时不可回退到默认邮箱。完成 PR 审核后可使用已验证的 noreply 提交快进合入，禁止强制改写。公开文件和日志不得包含私人身份配置、真实邮箱、订阅凭证或账单，保留上游规定的原始署名。历史清理须另行确认。
