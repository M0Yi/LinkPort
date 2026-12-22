## [⬇️ 下载 LinkPort 1.3.0 for Mac（通用版 DMG）](https://github.com/M0Yi/LinkPort/releases/download/v1.3.0/LinkPort-1.3.0-macOS-universal.dmg)

[English](README.md) · **Docker / NAS**　[Docker Hub](https://hub.docker.com/r/mymoyi/linkport) · [部署与配对](Docs/Docker.zh-CN.md) · [Compose 配置](compose.yaml) · [离线镜像](https://github.com/M0Yi/LinkPort/releases/tag/v1.2.0)

```sh
docker pull mymoyi/linkport:1.2.0
```

适用于 macOS 13 及以上，支持 Apple 芯片和 Intel。打开 DMG，将 LinkPort 拖入「应用程序」即可安装。

本版未经 Apple 公证，首次打开可能遇到安全提示。[查看安装说明与 SHA-256 校验值](https://github.com/M0Yi/LinkPort/releases/tag/v1.3.0)

---

<img src="Docs/Icon.png" width="88" alt="LinkPort">

# LinkPort · macOS 上的 Telegram 媒体中转工具

[许可说明](Docs/License.zh-CN.md) · [安全与隐私](SECURITY.md) · [参与贡献](CONTRIBUTING.md)

在 Telegram 里复制视频消息链接，在 LinkPort 点「提取并复制」，再到 Mac 下载器或同一子网的 NAS 上粘贴地址。LinkPort 负责获取媒体，文件和下载进度由下载器管理。

## 界面截图

**本机中转**（This Mac）　粘贴 Telegram 消息链接，点击「提取并复制」。也可以再次复制已保存的地址，或多选任务批量删除。

![LinkPort 英文浅色界面，本机中转正在运行，四个示例视频任务中已选中两个](Docs/Screenshots/LinkPort-Mac-EN.png)

**Docker 中转**　从 Mac 控制 NAS 上的中转服务。NAS 上的下载器开始下载后，就可以关闭 Mac。

![LinkPort 英文深色界面，已连接 NAS 上的 Docker 中转，可复制下载地址或重新解析媒体链接](Docs/Screenshots/LinkPort-Docker-EN.png)

## 界面语言

窗口右上角的「语言」默认选择「跟随系统」。macOS 首选语言为中文时显示简体中文，英文、其他语言或无法识别时显示英文。可随时切换为 **English** 或 **简体中文**，重启后仍会保留你的选择。本机和 Docker 面板共用这一设置，切换语言不会重启服务或退出账号。系统权限提示由 macOS 决定语言。

## 批量管理任务

Mac 客户端 1.3.0 的本机和 Docker 列表都支持多选。Docker 1.2.0 可继续使用，无需升级容器。

- 勾选任务左侧的复选框，点「删除所选」。点「取消选择」可撤销勾选。
- 「全选」包含当前列表中未滚动到的任务，再点「取消全选」即可清除选择。
- 「清空全部」作用于当前列表，确认框会列出本机或容器地址及任务数量。即使只勾选了部分任务，清空仍会移除该列表的全部任务。确认时新加入、未在清单中的任务会保留。

删除会撤销对应的中转地址，可能影响后续分段请求和续传。操作不删除 Telegram 消息、下载器里的文件或登录信息。本机和容器列表分开管理，删除容器任务会同步到其他连接该容器的客户端。Docker 模式逐项执行，中途断开时请先刷新再重试。

## 让 NAS 接管中转

在 NAS 的空目录中执行以下命令，Docker 自动选择 AMD64 或 ARM64 镜像。

```sh
curl -fsSL https://raw.githubusercontent.com/M0Yi/LinkPort/main/compose.yaml -o compose.yaml
docker compose up -d
docker compose exec linkport /linkport pair
```

打开 Mac 的 **Docker** 面板，输入主机地址和容器配对码，首次连接按提示授权 Telegram。将下载地址交给 NAS 下载器后，可以关闭 Mac。容器会保存自己的授权和任务。**断开连接**只结束控制会话，**停止中转**会中断下载。

默认 Docker 管理端口为 18788（TLS），文件端口为 18787（HTTP）。请用防火墙限制到可信局域网，不要向公网开放。参见 [Docker 部署与安全说明](Docs/Docker.zh-CN.md)。

以下构建及局域网说明针对 Mac 的本机模式。

## 从源码构建

需要 Mac、含 SwiftUI 的 Xcode 工具链、Go 1.25.8 或支持自动下载该工具链的 Go，以及可访问 Go 模块代理的网络。开发和测试环境为 Apple Silicon、Swift 6.4。其他硬件和系统版本尚未验证。

```bash
git clone https://github.com/M0Yi/LinkPort.git
cd LinkPort
bash Scripts/build.sh
open .build/LinkPort.app
```

成功后可将 `.build/LinkPort.app` 拖到「应用程序」。脚本使用本地临时签名，未经过 Apple 公证。请勿同时运行两个副本，它们会共用会话数据库和中转端口。

## 选择获取方式

| 场景 | 操作 | 得到的地址 |
| --- | --- | --- |
| 未授权，消息网页中只有一个可解析的视频 | 直接粘贴公开消息链接 | Telegram 的临时 HTTPS 预览地址，可能不是原画 |
| 已授权，可访问的视频或文件 | 粘贴消息链接并提取 | 由 Mac 提供的 HTTP 中转地址 |
| 仅在 Mac 上下载 | 启动服务前勾选「仅本机」 | 回环地址，其他设备不可访问 |
| NAS 或另一台电脑下载 | 保持默认局域网模式 | 当前 Mac 的私有 IPv4 地址，端口 18787 |

验证码授权会在 LinkPort 中建立单独的 Telegram 会话。输入带国家区号的手机号，按提示输入验证码和两步验证密码。它不会读取其他 Telegram 客户端的登录数据。只处理你有权访问和保存的内容。

每次粘贴一条消息链接，例如 `https://t.me/telegram/193`。解析后可查看任务、再次复制、刷新预览或移除。公开预览使用系统网络。齿轮里的代理设置用于授权和中转，下次连接生效。

## 中断后如何继续

1. 下载期间保持 Mac 唤醒并运行 LinkPort。停止服务会中断中转连接，账号授权和任务清单保留。
2. 再次打开应用后点击「启动中转」。LinkPort 重新读取消息，检查媒体编号和文件大小。原件变更时会拒绝复用旧任务。
3. 同一台 Mac 的 IP 和访问模式不变时，端口与任务路径保持不变。在支持 HTTP Range 的下载器里继续原任务。IP 改变后请在原任务中更新地址。续传是否成功也取决于下载器保存的进度及服务器响应。
4. 预览链接可能过期，可点「刷新预览」。预览和原件可能不同，请勿混合续传。

## 连接排查

- 局域网默认选择第一个可用的 en 系列网卡私有 IPv4 地址，只接受同子网私有地址。多网卡、访客 Wi-Fi 隔离、防火墙或代理可能阻止访问。没有合适网卡时可切换为「仅本机」。
- 每个任务使用随机 UUID 路径。**同一子网内获得链接的人可以读取对应文件。** HTTP 中转没有加密，请在可信网络使用。不要将端口映射到公网。
- 固定端口被占用时，先检查是否已有实例运行。切换访问模式前请停止服务。
- 恢复依赖原消息仍可访问。已删除的消息和失效的授权需要单独处理。工具不会解除 Telegram 的网络或账号限制。

## 源码与验证

| 路径 | 内容 |
| --- | --- |
| [Container](Container) | Docker 控制服务、配对、任务恢复及文件中转 |
| [Sources](Sources) | SwiftUI 界面、子进程通信、网页预览、任务持久化 |
| [Engine](Engine) | 对 tdl 的所有新增和修改文件，含 HTTP 中转、授权与测试 |
| [Scripts](Scripts) | 固定版本源码校验、组装、编译、签名、图标绘制 |
| [Resources](Resources) | 应用配置及图标 |
| [Tests](Tests) | 使用临时目录和独立剪贴板的任务测试 |

`bash Scripts/prepare.sh` 会校验 [tdl v0.20.4](https://github.com/iyear/tdl/tree/v0.20.4) 的源码包并将 Engine 里的完整文件覆盖到 `.build/upstream/github.com/iyear/tdl@v0.20.4`。依赖版本由上游 go.mod 和 go.sum 指定。所有 LinkPort 修改都在本仓库中。请直接编辑 Engine，构建目录可重新生成。

运行 `bash Scripts/test.sh` 验证语言选择与回退、局域网和回环监听、Range GET/HEAD、重启后拼合文件、任务保存及恢复失败处理。测试使用临时端口、模拟媒体和本机网络，需要可用的私有 IPv4 网卡，无需 Telegram 账号。未覆盖真实账号授权、跨设备传输和所有第三方下载器。

运行 `bash Tests/integration.sh` 可在 macOS 测试客户端和模拟中转引擎的配对、控制与恢复流程（需本机 18788、18789 空闲）。Docker 镜像使用两种架构的独立 Linux 构建任务。Mac 通用 DMG 可运行 `bash Scripts/package-universal.sh` 生成。

## 许可

LinkPort 采用 [GNU AGPL 第 3 版](LICENSE)（AGPL-3.0-only）。[修改说明和上游署名](NOTICE.md) 记录了引擎来源及具体变更。LinkPort 为独立项目，与 Telegram 官方无隶属关系。下载的媒体不属于本项目的许可范围。
