# 账本实验室 · SideStore 个人测试

固定源由独立 Cloudflare Worker 托管。私密路径保存在本机 Application Support 的 LedgerLabFeed 目录，二维码和地址在 `artifacts/SideStore`。持链接即可下载，不要提交、公开或转发。服务端按路径摘要校验，不启用访问日志。可选[私有云端发布](CLOUD.md)，无需向 CI 提供个人证书或设备配对。

先按[发布清单](../docs/RELEASES.md)检查公开标签、源码和私有 IPA。`update.sh` 仅部署已通过核验的安装包。需要 Python Pillow、qrcode 和已登录的 Wrangler 4，设置 `WRANGLER` 指向本机 CLI。更新失败时先检查部署状态。若新版本已上线，只需重跑 `PYTHONPATH=.tools/qr python3 sidestore/feed.py verify`。若尚未上线，先核对 `.run/feed/assets` 和远端历史，勿自动重发或丢弃原版本。超过 25 MiB 的单文件会停止发布。保留 `.run/feed` 及本机私密配置以便维护。

构建、验包和部署前，在仓库之外的 `~/Library/Application Support/LedgerLabFeed/identity.json` 保存本机身份，例如 `{"bundle":"org.example.ledgerlab","worker":"example-feed"}`。文件权限设为 600。已有应用必须沿用原 Bundle ID 和服务名，禁止照抄示例覆盖已有配置。公共源码开发无需此文件。快捷指令使用 `ledgerlabplus://`。保留 Widget，SideStore 需要重新签名。iCloud、App Groups 和 Widget 能力受签名权限影响。仅用合成数据，不要连接生产同步。未完成授权及分发审核，不进行公开二进制发布。
