# 青松坞 PineJetty 1.3.2 by TidyDock Lab

- **Windows 深度清理优化**。移动文件前先保存恢复清单。若回收失败且原位置已有同名文件，保留两份文件并提示暂存目录。

- **Windows recovery improvements.** Deep review saves the restore manifest before moving files. If recycling fails and the original name is taken, both copies are kept and the staging folder is shown.

## 安装与许可 / Installation and license

本版本沿用**源码可见许可 `PJ-1.2`（非 OSI 标准开源许可）**。**仅个人非商用免费**；任何企业内部办公、团队部署、个人接单、客户交付等商用用途，以及一切分发、转售、嵌入与托管服务，未经许可方知情审批与付费授权一律禁止。请前往[商用与转售授权申请页](https://www.tidydocklab.com/register/)提交申请，付款签约后签发 **1 年期** 离线授权码，双端离线验签并校验有效期。旧版 `PJ-1.1-r2` 免费回执不适用于 1.3.2。详见[使用许可](https://github.com/SixthMonkey123/PineJetty/blob/v1.3.2/LICENSE)。

Source-available license **`PJ-1.2`** (NOT an OSI-approved open-source license). **Personal noncommercial use is free only.** All commercial, enterprise, freelance, distribution, resale, embedding, and hosting uses require prior approval, payment, and an official **1-year** `PJ-1.2` license code ([request license](https://www.tidydocklab.com/register/)). Both platforms verify RSA signatures and expiry dates offline. Legacy `PJ-1.1-r2` codes are not accepted on 1.3.2. See [terms](https://github.com/SixthMonkey123/PineJetty/blob/v1.3.2/LICENSE).

此前已授予的许可继续有效。从 AgentSweep 升级前先停用旧版回调并退出旧程序，安装 PineJetty 后重新接入。保留旧设置路径。macOS 15+ arm64 为临时签名，未经公证。Windows 10/11 x64 已通过自动化测试，尚未在 Windows 真机验证安装和界面。

Prior licenses remain unchanged. Disconnect callbacks and quit AgentSweep before installing PineJetty. Reconnect afterwards. The macOS arm64 build is ad hoc signed and not notarized. Windows x64 passed automated tests. The installer and UI have not been tested on Windows hardware.

[官网 / Website](https://www.tidydocklab.com/) · [许可与致谢 / Notices](../NOTICE.md)
