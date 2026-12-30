# 青松坞 PineJetty 1.3.1 by TidyDock Lab

- **占用提醒静默记录**。打开右上角的「占用增长日志」，按时间查看应用占用和增长提醒。收到新消息时，入口会显示一个小圆点。
- **最近 100 条记录保存在本机**。短时间内的同类提醒只记录一次，重新打开应用后仍能查看。
- **Mac 快速定位**。点击与应用关联的消息，直接查看对应的监控卡片。

- **Quiet storage alerts.** Open Storage activity in the upper right to see usage and growth alerts by time. A dot indicates unread messages.
- **Local history.** PineJetty keeps the latest 100 messages across restarts and suppresses repeated alerts during a cooldown.
- **Quick navigation on Mac.** Select an app message to open the corresponding monitor.

## 安装与许可 / Installation and license

本版本沿用**源码可见许可 `PJ-1.2`（非 OSI 标准开源许可）**。**仅个人非商用免费**；任何企业内部办公、团队部署、个人接单、客户交付等商用用途，以及一切分发、转售、嵌入与托管服务，未经许可方知情审批与付费授权一律禁止。请前往[商用与转售授权申请页](https://www.tidydocklab.com/register/)提交申请，付款签约后签发 **1 年期** 离线授权码，双端离线验签并校验有效期。旧版 `PJ-1.1-r2` 免费回执不适用于 1.3.1。详见[使用许可](https://github.com/SixthMonkey123/PineJetty/blob/v1.3.1/LICENSE)。

Source-available license **`PJ-1.2`** (NOT an OSI-approved open-source license). **Personal noncommercial use is free only.** All commercial, enterprise, freelance, distribution, resale, embedding, and hosting uses require prior approval, payment, and an official **1-year** `PJ-1.2` license code ([request license](https://www.tidydocklab.com/register/)). Both platforms verify RSA signatures and expiry dates offline. Legacy `PJ-1.1-r2` codes are not accepted on 1.3.1. See [terms](https://github.com/SixthMonkey123/PineJetty/blob/v1.3.1/LICENSE).

此前已授予的许可继续有效。从 AgentSweep 升级前先停用旧版回调并退出旧程序，安装 PineJetty 后重新接入。保留旧设置路径。macOS 15+ arm64 为临时签名，未经公证。Windows 10/11 x64 已通过自动化测试，尚未在 Windows 真机验证安装和界面。

Prior licenses remain unchanged. Disconnect callbacks and quit AgentSweep before installing PineJetty. Reconnect afterwards. The macOS arm64 build is ad hoc signed and not notarized. Windows x64 passed automated tests. The installer and UI have not been tested on Windows hardware.

[官网 / Website](https://www.tidydocklab.com/) · [许可与致谢 / Notices](../NOTICE.md)
