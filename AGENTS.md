# BeeCount Plus 维护约定

始终以中文说明范围和验收。先核对 `git status --short`、`git submodule status` 和 `docs/compatibility.md`。阅读 `upstream/BeeCount/AGENTS.md`。每阶段独立中文 Conventional Commit，报告 SHA、文件、测试、风险和后续。未经授权禁止推送、发布或改用户账目。

- 上游只作可更新的只读来源。任何页面适配在 `.run/<SHA>` 验证后限定到 `patches/bridge.patch`。不能改官方 schema、迁移、生成代码、付费限制和同步协议。不得把全部宿主源码复制进扩展包。
- 禁止名称、顺序或本地 ID 跨设备绑定。新增币种需提供精度及舍入测试。缺值与零分开，缺价时不发布完整总额。严禁把试验性换汇端口接入用户数据，直至原生修改、同步失败、崩溃重试和历史快照验收完毕。重大决策写入 `docs/adr/`。
- 使用本地合成数据，Drift `NativeDatabase.memory()`、模拟偏好与独立临时目录。不得在用户已安装的包名下跑设备测试。禁止接生产服务、复用签名、记录密钥和清空用户目录。
- 执行 `scripts/bootstrap.sh`、`scripts/run_tests.sh` 和 `scripts/metrics.sh`，独立核对基线失败。页面变化还须运行 `scripts/host_tests.sh --dart-define=PLUS_CAPTURE=true` 并抽查图片。不得删除失败用例、静默覆盖截图或伪报真机结果。保留上游原皮肤和控制器生命周期，闭包中不重复保存。新增文本维护简体、繁体及英文。

每次版本更新执行 [发布清单](docs/RELEASES.md)，分开核验公开源码、私有安装包和订阅回读。公开目标为 AlexSin7/BeeCount-Plus，禁止直接推送本地 main。未经本次授权不对外写入。
