# 上游同步

稳定指针是父仓库中的 Git 子模块提交。候选版本用 `.run/<SHA>` 下的独立本地 clone。当前选择由 `.run/current` 指定。正式切换前需人工审查并提交子模块引用。含修改的工作目录不能直接切分支。所有命令从扩展仓库根执行。

```bash
scripts/check_upstream.sh
scripts/sync_upstream.sh 4.2.0
scripts/check_patches.sh
scripts/apply_patches.sh
scripts/bootstrap.sh
scripts/metrics.sh
scripts/run_tests.sh
scripts/build_android.sh
scripts/build_ios.sh
```

也可传完整 SHA。检查状态有 clean、applied、冲突三类。仅 `scripts/apply_patches.sh undo` 撤销桥接。撤销后在隔离副本执行 `flutter pub get` 重新解析锁文件。要回到锁定源，执行 `scripts/sync_upstream.sh "$(git rev-parse HEAD:upstream/BeeCount)"`。不会删除候选目录。`scripts/mark_verified.sh` 要求锁定引用一致、工作区干净并重新执行测试及两端构建。成功后记录当前及前一个可用版本。`scripts/rollback.sh` 用上一对扩展和上游 SHA 新建恢复副本，不覆盖当前源文件，没有历史时拒绝执行。回退代码前独立核查 schema 和备份可读性，绝不降级生产库。

冲突时保留原分支，核对 `patches/bridge.patch` 对应文件和错误上下文，运行 `git -C upstream/BeeCount diff <旧SHA> <新SHA> -- lib/pages lib/providers lib/data/db.dart pubspec.yaml pubspec.lock`。分别检查构造参数、Provider 类型、权限与账户身份语义，优先在适配层修改。用干净候选重新导出限定文件 diff，复验正反向应用。禁止自动解决冲突或带入 Pods、生成文件及构建缓存。

`.github/workflows/upstream.yml` 每周一 UTC 06:26 及手动触发。只读作业核验正式 tag，保存依赖和 schema 差异、测试及 Android 构建日志。失败时不提 PR。另一个作业使用写权限，仅在全部成功后提交候选引用、更新兼容矩阵并创建草稿 PR。不会自动合并。需仓库所有者自行批准启用 Actions 和 PR 权限。本地没有触发或推送。iOS 仍需单独验收。
