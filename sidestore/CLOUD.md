# 私有云端发布

仅供已授权的个人测试。公开仓库中 private-release.yml 是模板。核对私有仓库 AlexSin7/BeeCount-Plus-Private 的 main 上 .github/workflows/private-release.yml 和模板完全一致。私有仓库须保持非公开，限制写入者。公开仓库不存部署身份、私有附件、订阅地址或 Cloudflare 凭证。使用私有 GitHub Actions 的 macOS 时间和临时存储前检查配额。

## 一次性配置

在私有仓库创建三个 Environment，部署分支只允许 main。为正式环境设置人工审批。如当前套餐无法提供所需隔离，保持 Mac 本地发布流程。不得把私密配置改放到公开仓库。

| 环境 | Secrets | Variables |
|---|---|---|
| ios-build | LEDGER_IDENTITY | XCODE_VERSION |
| ios-preview | LEDGER_IDENTITY、FEED_DOMAIN、FEED_PATH | 无 |
| ios-release | 同预演，另加 CLOUDFLARE_ACCOUNT_ID、CLOUDFLARE_API_TOKEN | 无 |

1. 在保留原配置的 Mac 上运行 `sidestore/configure-cloud.sh` 做只读预检。确认有授权并核对 gh 账号后，运行 `sidestore/configure-cloud.sh --configure-private` 写入三组原有身份及订阅配置，会替换同名值。不要粘贴到对话。保留本机备份。
2. XCODE_VERSION 填 xcode-27 镜像可用且经审核的版本号（当前 27.2，折叠屏接口要求 iOS SDK 27.1 及以上），对应 Xcode_版本.app。工作流使用 Python 3.12，在临时目录安装并检查 CocoaPods 1.16.2，校验 Flutter 3.27.3 固定提交。发布令牌仅限原 Cloudflare 账户的目标 Worker 所需权限，单独通过私有环境设置。不得使用全局密钥。确认该账户和原订阅域名对应。
3. 正式发布时先完成测试、许可与公开标签审查，按 [发布清单](../docs/RELEASES.md) 发布完整源码 ZIP。publish 和 resume 必须选择包含 cloud.py 的新版本，不能移动旧标签。保护私有 main，审批前复核所选公开提交中的所有构建与发布脚本，工作流会执行它们。

## 操作和恢复

在私有 Actions 的「私人 iOS 构建和订阅」选择 main，填写不含 v 的版本、公开提交完整 SHA、递增构建号和无敏感内容的更新说明。smoke 和 preview 要求当前公开 main 的完整 SHA，独立生成和验证临时快照，不创建标签。publish 和 resume 仍强制核验已发布标签与 ZIP。

- smoke 使用合成身份运行真实 macOS 构建及 IPA 检查。无需订阅配置，不上传产物，不执行订阅作业。
- preview 默认构建并暂存一天，核对原订阅及全部历史附件，生成本地候选清单。不会创建 Release 或部署 Worker。预演和正式运行分别构建，不能保证字节相同。
- publish 获得单独发布授权后选择。构建未签名包、校验主程序和小组件、创建私有 Release、核对远端 SHA-256、部署并检查订阅清单、图标、文件以及未授权路径的 404。成功后仍须使用原 SideStore 账号覆盖升级并真机验收。
- resume 仅用于私有正式附件已存在的情况，复用该附件及原订阅图标。先核对附件与原公开版本的关联。已上线且字节一致即结束，未上线则继续部署。该模式也需要发布授权。若只有草稿、附件不完整或同版不同包，停止并人工核查，不覆盖历史。

发布异常先查私人 Release 和原订阅，禁止盲目重复发布。确需回退时，经授权在 Cloudflare 选择含原静态资源的上一个已验证部署并回读，对已安装应用使用更高版本修复。云端发布后原 Mac 的 .run/feed 可能落后，禁止直接覆盖线上。先备份本机目录并核对远端全部历史。不同端不得同时部署。
