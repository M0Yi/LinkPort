# Security and privacy

- LinkPort stores the local Telegram session in `~/Library/Application Support/LinkPort/.tdl`. The nearby `Tasks.json` contains source links, filenames and download URLs. Keep both out of bug reports.
- Codes and two-step verification passwords pass to the local engine through a pipe. Never send them to anyone, including maintainers. Stopping the relay keeps you signed in. Revoke exposed sessions from Telegram’s Devices settings.
- Proxy settings are stored in macOS preferences and can appear in process arguments. Omit passwords. Consider sync and clipboard history when copying URLs.
- The local HTTP relay checks the subnet, host and task path. Treat URLs as access credentials. Keep ports private. Delete and recreate a task to revoke a leaked URL. Stop the relay to interrupt active connections.
- Use GitHub’s private vulnerability reporting option under Security if available. Otherwise open an issue requesting a private contact channel and omit vulnerability details. Redact accounts, filenames, URLs, IPs, tokens and proxy information in public reports.

## Docker control service

The pairing code includes a certificate fingerprint and a long-lived admin token. The Mac client holds the token in memory for the control session. Download managers only need the task URL. Restrict published ports with a firewall and keep the data volume, pairing output and URLs private. See [pairing and credential rotation](Docs/Docker.md).

# 安全与隐私

- LinkPort 授权会话存放在 `~/Library/Application Support/LinkPort/.tdl`。任务记录 `Tasks.json` 包含原始消息、文件名及下载地址。它们只供本机使用，勿上传或附在问题报告里。
- 验证码与两步验证密码经本地进程管道交给授权引擎。不要向项目维护者或其他人发送这些信息。若会话泄露，在 Telegram 的设备管理页面撤销该会话。停止服务会保留登录。
- 代理配置写入 macOS 用户偏好，可能出现在进程参数中。避免在地址中嵌入密码。提取成功会写入系统剪贴板，请留意剪贴板同步和历史记录。
- 局域网模式使用明文 HTTP，并检查来源子网、Host 和任务路径。任务链接是一种访问凭证。不要公开分享或配置公网端口转发。泄露后可移除任务并重新提取；若需立即断开现有连接，请停止服务。
- 私密问题请优先使用 GitHub 仓库 Security 页的私密报告入口（如可用）。若入口未开放，请在 Issue 仅请求安全联系渠道，勿公开敏感细节。普通问题请先遮盖账号、文件名、真实消息链接、IP、任务令牌及代理信息。

## Docker 控制服务

配对码同时包含服务端证书指纹和长期管理令牌。Mac 在本次连接期间使用该令牌，不将其写入用户偏好。下载器只需独立的任务链接。默认 Compose 端口发布适用于可信网络，务必用防火墙限制来源。不要分享容器数据卷、配对输出或真实链接。详见 [配对与密钥轮换](Docs/Docker.zh-CN.md)。
