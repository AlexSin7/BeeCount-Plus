# 源码发布及个人测试

公开仓库只存源码。0.1.0 至 0.1.9 的轻量标签按历史功能提交补录，保留原应用身份，校正仓库 URL 并去除本机工具路径。旧构建无不可变构建证明，不宣称可逐字节重建。官方 4.2.0，Flutter 3.27.3。GitHub 自动生成的 Source code 不展开子模块，完整归档请选 `source-提交号.zip`。不同压缩器的 ZIP 校验值可能不同，下载后核对该 Release 的附件摘要与 SOURCE_REVISION.txt。

| 版本 | 公开提交 | 完整源码 |
|---|---|---|
| v0.1.9 | [f06b338ad6](https://github.com/AlexSin7/BeeCount-Plus/tree/f06b338ad622ab974ec228577649fe6be81631df) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.9/source-f06b338ad622ab974ec228577649fe6be81631df.zip) |
| v0.1.8 | [c1addb4956](https://github.com/AlexSin7/BeeCount-Plus/tree/c1addb4956c72e90b3fc7e75f26d3b852d8b0367) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.8/source-c1addb4956c72e90b3fc7e75f26d3b852d8b0367.zip) |
| v0.1.7 | [c0a87fd098](https://github.com/AlexSin7/BeeCount-Plus/tree/c0a87fd098b7c6b380c3d7d4fb1e7b74d06845a5) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.7/source-c0a87fd098b7c6b380c3d7d4fb1e7b74d06845a5.zip) |
| v0.1.6 | [cbae6c184a](https://github.com/AlexSin7/BeeCount-Plus/tree/cbae6c184ae3a1fa64bfa8cab0569687160929bd) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.6/source-cbae6c184ae3a1fa64bfa8cab0569687160929bd.zip) |
| v0.1.5 | [c631173321](https://github.com/AlexSin7/BeeCount-Plus/tree/c631173321118702db1bb629027341d90620ae57) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.5/source-c631173321118702db1bb629027341d90620ae57.zip) |
| v0.1.4 | [d0375a71c8](https://github.com/AlexSin7/BeeCount-Plus/tree/d0375a71c87f6e10faedd09836565df6e2cef9da) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.4/source-d0375a71c87f6e10faedd09836565df6e2cef9da.zip) |
| v0.1.3 | [e681c7a71f](https://github.com/AlexSin7/BeeCount-Plus/tree/e681c7a71f261c689f5a3fbe87a666b7ae820f59) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.3/source-e681c7a71f261c689f5a3fbe87a666b7ae820f59.zip) |
| v0.1.2 | [4a4bae7c28](https://github.com/AlexSin7/BeeCount-Plus/tree/4a4bae7c286d4533dfdad79377fab3915cff1ee1) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.2/source-4a4bae7c286d4533dfdad79377fab3915cff1ee1.zip) |
| v0.1.1 | [333029f0a4](https://github.com/AlexSin7/BeeCount-Plus/tree/333029f0a4d4113d67c651b163cc5fa9c6c85566) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.1/source-333029f0a4d4113d67c651b163cc5fa9c6c85566.zip) |
| v0.1.0 | [413753a073](https://github.com/AlexSin7/BeeCount-Plus/tree/413753a0730a1c7854551389ed2dd268908ec20e) | [ZIP](https://github.com/AlexSin7/BeeCount-Plus/releases/download/v0.1.0/source-413753a0730a1c7854551389ed2dd268908ec20e.zip) |

## 每次版本更新

1. 在隔离副本开发，执行 `scripts/bootstrap.sh`、`scripts/run_tests.sh`、`scripts/check_goldens.sh` 和 `scripts/metrics.sh`。记录失败并与未改动上游逐项比对。禁止忽略新增失败。
2. 执行 `scripts/check_licenses.sh`，检查许可、署名、依赖、隐私及品牌。更新 README、CHANGELOG、TEST_REPORT 和兼容矩阵。检查所有新增文件、截图、历史及提交邮箱，排除个人数据、订阅地址、构建产物及密钥。
3. 从公开主线创建仅包含审核树的提交，使用 GitHub noreply 地址，保留 gitlink。禁止直接推送本地开发历史。先在隔离检出生成并复验快照。获得发布授权后，以非强制原子推送更新公开 main 和轻量标签 vX.Y.Z。不得移动旧标签。
4. 在 Actions 的「发布核验后的源码归档」选择 main 并输入标签。它只处理已在主线的标签。回读源码 ZIP、提交及 SHA-256，登记链接。失败先查询已有草稿，不覆盖附件。
5. 在干净的公开标签递归检出运行以下命令。`v` 指去掉 v 前缀的版本，`b` 为递增构建号。把下载的完整源码 ZIP 放入 artifacts。每个步骤失败立即停止。仅在已有发布授权的本机执行，CI 不持有私人仓库或订阅凭证。

```bash
set -euo pipefail
: "${v:?version}" "${b:?build}" "${notes:?notes}"
python3 scripts/release_check.py "$v" "$b" --phase source
scripts/bootstrap.sh
sidestore/build.sh "$v" "$b"
python3 scripts/release_check.py "$v" "$b" --phase binary
repo=AlexSin7/BeeCount-Plus-Private
test "$(gh api repos/$repo --jq .visibility)" = private
ipa="artifacts/phone-$v-$b/LedgerLab-$v.ipa"
gh release create "v$v" "$ipa" -R "$repo" --title "个人测试 $v ($b)" --notes "https://github.com/AlexSin7/BeeCount-Plus/tree/v$v $(shasum -a 256 "$ipa")"
python3 scripts/release_check.py "$v" "$b"
sidestore/update.sh "$v" "$b" "$notes"
PYTHONPATH=.tools/qr python3 sidestore/feed.py verify
```

订阅发布沿用已核验的本机私有工作区，保留 `.run/feed` 和 Application Support 配置，WRANGLER 指向已安装的 CLI。先检查线上旧版。中断后先回读，已上线仅复验，未上线核对本地历史与远端版本再续传。下载失败不代表上传失败。最终核对标签、包内主程序及扩展版本、私有附件和订阅下载字节，记录真机未验项。
