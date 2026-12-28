# 账本实验室 · SideStore 个人测试

固定源由独立 Cloudflare Worker 托管。私密路径保存在本机 Application Support 的 LedgerLabFeed 目录，二维码和地址在 `artifacts/SideStore`。持链接即可下载，不要提交、公开或转发。服务端按路径摘要校验，不启用访问日志。未配置自动发布、个人证书或设备配对。

仅在本机明确需要发布新测试版时运行 `PLUS_OFFLINE=1 sidestore/update.sh 0.1.1 2 '更新说明'`，版本号和构建号均需递增。依赖 Flutter 3.27.3、Xcode、CocoaPods、Python Pillow 和 qrcode，以及已登录目标账号的 Wrangler 4。先验证原订阅，再从隔离目录构建和核验元数据，部署后回读。更新失败时先检查部署状态。若新版本已上线，只需重跑 `PYTHONPATH=.tools/qr python3 sidestore/feed.py verify`。若尚未上线，先核对 `.run/feed/assets` 和远端历史，勿自动重发或丢弃原版本。超过 25 MiB 的单文件会停止发布。保留 `.run/feed` 及本机私密配置以便维护。

部署前在仓库外的 `~/Library/Application Support/LedgerLabFeed/identity.json` 配置 bundle 和 worker，沿用原安装身份。快捷指令使用 `ledgerlabplus://`。保留 Widget，SideStore 需要重新签名。iCloud、App Groups 和 Widget 能力受签名权限影响。仅用合成数据，不要连接生产同步。未完成授权及分发审核，不进行公开二进制发布。
