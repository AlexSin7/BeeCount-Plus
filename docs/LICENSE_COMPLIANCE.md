# 许可核对表

基于 [BeeCount 4.2.0 许可](../LICENSE)。以下将上游条款、工程防护和待确认事项分别记录。没有通过自动检查替代作者授权的机制。

| 项目 | 措施与证据 | 状态 |
|---|---|---|
| 保留原始版权、许可与作者身份 | [NOTICE](../NOTICE.md)、[署名](../ATTRIBUTION.md)、根目录中英文原文及 licenses 副本，逐字节比对 | 文件已核验，发行包内展示待审查 |
| 修改版本源码公开 | [方案 A](SOURCE_CODE_POLICY.md) 保留四包、脚本、测试、补丁、锁定上游和集成所需源码 | [已公开源码](https://github.com/xianhengye/BeeCount-Plus)，许可范围待确认 |
| 品牌 | [商标处理](TRADEMARK_POLICY.md) | 开发代号，名称、图标与发行身份待确认 |
| 商业用途 | [原作者商业说明](../COMMERCIAL_LICENSE.md) | 未取得商业授权，不作商业用途承诺 |
| 第三方权利 | [声明](../licenses/THIRD-PARTY-NOTICES.md)、[清单](../licenses/sbom.json) | 只核对源文件，仍需逐组件复核，特别是 Android 传递依赖、字体、资源和原生组件 |
| 扩展对外许可及贡献 | [贡献规则](../CONTRIBUTING.md) | 未自行授予宽松许可，提交上游前另行确认 |

执行 `scripts/check_licenses.sh` 检查当前基线。`scripts/check_upstream_license.sh 4.2.0` 可检查已获取的候选 tag 或完整 SHA，许可、README、贡献条件及所列依赖文件有变即阻断。`scripts/generate_notices.sh` 仅补齐缺失副本，发现已有文件不一致时停止。`scripts/generate_sbom.sh` 根据锁文件重新生成项目自定义 JSON 清单，先检查已有改动再运行。检查后复核 Git 差异，未经审核不要替换历史记录。
