# 在 NAS 上运行 LinkPort 1.2.0

[English](Docker.md) · [中文首页](../README.zh-CN.md) · [Mac 通用版](https://github.com/M0Yi/LinkPort/releases/download/v1.3.0/LinkPort-1.3.0-macOS-universal.dmg) · [容器附件与校验值](https://github.com/M0Yi/LinkPort/releases/tag/v1.2.0)

Mac 负责控制，容器负责访问 Telegram 和提供文件流，下载器负责把文件保存到磁盘。Mac 可以在任务交给 NAS 上的下载器后退出或关机。如果下载器本身运行在 Mac 上，关机后该下载器也会停。

## 1. 从 Docker Hub 部署

在运行 Docker Engine 和 Compose v2 的 NAS 或 Linux 主机上选择一个空目录，执行以下命令。无需手动判断 CPU。支持 linux/amd64 和 linux/arm64。

```sh
curl -fsSL https://raw.githubusercontent.com/M0Yi/LinkPort/main/compose.yaml -o compose.yaml
docker compose pull
docker compose up -d
docker compose exec linkport /linkport pair
```

将最后一条命令输出的配对码保密，直接前往第 2 步。[Docker Hub](https://hub.docker.com/r/mymoyi/linkport) 同时提供 `mymoyi/linkport:latest` 和 `mymoyi/linkport:1.2.0`。配置文件固定使用版本标签。若只需拉取镜像，使用 `docker pull mymoyi/linkport:1.2.0`。

已有 v1.2.0 离线部署时，只需将原 compose.yaml 的 image 一行改为 `image: mymoyi/linkport:1.2.0`。保留原项目目录、卷名、端口和代理配置，等下载完成后执行 `docker compose pull` 和 `docker compose up -d`。容器重建时会短暂中断中转。不要删除原数据卷。

### 备选方式：离线加载 v1.2.0

在运行 Docker 的 **NAS 或 Linux 主机** 上查看 `uname -m`，按下表下载一个镜像和 [compose.yaml](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/compose.yaml)。不需要在 Mac 上安装 Docker。

| 主机输出 | 下载 |
| --- | --- |
| x86_64 / amd64（Intel、AMD） | [Docker AMD64](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/LinkPort-1.2.0-docker-amd64.tar.gz) |
| aarch64 / arm64（64 位 ARM） | [Docker ARM64](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/LinkPort-1.2.0-docker-arm64.tar.gz) |

使用 Docker Engine 和 Compose v2。在一个空目录中执行以下命令可自动选择架构、下载和核对文件。默认只需要在可信局域网中使用，不要转发公网端口。

```sh
(
  set -eu
  case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo "Unsupported CPU"; exit 1 ;;
  esac
  base=https://github.com/M0Yi/LinkPort/releases/download/v1.2.0
  image="LinkPort-1.2.0-docker-$arch.tar.gz"
  for f in "$image" compose.yaml SHA256SUMS; do
    curl -fL "$base/$f" -o "$f"
  done
  for f in "$image" compose.yaml; do
    grep -F "  $f" SHA256SUMS | sha256sum -c -
  done
  docker load -i "$image"
  docker compose up -d
  docker compose exec -T linkport /linkport pair
)
```

离线部署时，把文件复制到同一目录，执行 `docker load -i 镜像文件名.tar.gz`，然后执行 `docker compose up -d`。若偏好源码构建，可在 v1.2.0 源码根目录运行 `docker build -t linkport:1.2.0 .` 和 `docker compose up -d`。

## 2. 在 Mac 上配对

1. 在 NAS 的部署目录运行 `docker compose exec linkport /linkport pair`。如果上一段命令已返回以 `LP1:` 开头的字符串，直接使用即可。配对码包含管理权限，避免截图或发到聊天中。
2. 打开 Mac 上的 LinkPort 1.3，选择 **Docker**。输入 NAS 局域网 IPv4 地址或主机名，不带协议、路径或端口。粘贴完整配对码，点击「连接容器」。
3. 首次使用选择「验证码授权」，依次输入带区号的手机号、Telegram 验证码及需要时的两步验证密码。容器与 Mac 的本机模式分别授权，不上传本机 Telegram 会话。可用「刷新」查看当前状态。
4. 容器中转启动后，粘贴有权下载的 Telegram 消息链接并点击「提取并复制」。将生成的 HTTP 地址粘贴到能访问该 NAS 地址的下载器中。容器模式使用授权账号读取原消息，不使用网页预览。

Mac 只保存主机地址。再次打开 Mac 客户端时需要重新输入配对码，Telegram 授权保存在容器数据卷内。只有在 Telegram 会话过期或被撤销时才需再次授权。

## 3. 服务与数据

Mac 客户端 1.3.0 可以批量管理现有 Docker 1.2.0 容器的任务。勾选多项后点「删除所选」，或点「全选」「清空全部」。清空只处理当前容器在确认框打开时列出的任务，不影响本机列表。删除会撤销后续下载请求使用的链接，已完成的删除无法回滚。网络中断时请先刷新，再处理剩余任务。

| 操作 | 结果 |
| --- | --- |
| 断开连接、退出 Mac 客户端 | 容器和中转继续运行 |
| 停止中转 | 中断传输，保留控制服务、授权与任务，不会自动启动中转 |
| 启动中转 | 重新解析并核对保存的媒体，原主机地址和任务路径不变时可在下载器里继续 |
| 重新解析 | 刷新媒体引用，文件身份变更会拒绝续传 |
| 移除任务 | 撤销后续请求，不删除下载器里的文件 |
| Docker 重启 | 从数据卷恢复上次的启停状态，原先运行时会尝试恢复任务 |

**网络与权限**　管理接口为 TCP 18788，使用 TLS 1.3 和证书指纹校验。下载端口为 TCP 18787（映射至容器 18789），按随机任务路径提供明文 HTTP。容器内部的 127.0.0.1:18787 仅服务于内部引擎。请使用提供的桥接配置，勿使用 host 网络。默认端口映射绑定主机所有地址，请用主机防火墙将管理端口限制到可信 Mac，将下载端口限制到可信下载器。不要在公网直接发布。下载链接和管理配对码请分别保管。

**数据卷**　Compose 使用命名卷 linkport-data 挂载 /data，容器进程 UID/GID 为 10001。保留相同的 Compose 项目名与数据卷，更新前备份。删除卷会清除配对、会话和任务。配对码泄露时，先停止容器，保护数据卷，在离线状态下仅移除卷中的 control.json，再启动并获取新码。若会话泄露，请同时在 Telegram 设备管理中撤销它。

**故障排查**　先检查 `docker compose ps`、`docker compose logs --tail 30` 和 NAS 出站网络。若需要代理，在部署目录的 .env 设置 `LINKPORT_PROXY=socks5://代理主机:端口` 后重新运行 `docker compose up -d`。代理主机必须能从容器访问。连接中断后可在 Mac 上刷新、重新配对或启动中转。建议固定 NAS 局域网 IP；若发生变化，使用新地址连接并在下载器中替换链接。
