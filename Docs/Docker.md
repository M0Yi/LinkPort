# Run LinkPort 1.2.0 on a NAS

[简体中文](Docker.zh-CN.md) · [Mac app](https://github.com/M0Yi/LinkPort/releases/download/v1.3.0/LinkPort-1.3.0-macOS-universal.dmg) · [Offline images and checksums](https://github.com/M0Yi/LinkPort/releases/tag/v1.2.0)

The Mac controls the relay. The container retrieves media from Telegram and streams it to your download manager. If the download manager also runs on your NAS, you can shut down the Mac after handing off the URL. A download manager running on the Mac still needs it awake.

## 1. Deploy from Docker Hub

Use an empty directory on your NAS or Linux host with Docker Engine and Compose v2. Docker automatically picks linux/amd64 or linux/arm64. Restrict ports 18788 and 18787 to trusted devices before starting. The Mac controller does not require Docker.

```sh
curl -fsSL https://raw.githubusercontent.com/M0Yi/LinkPort/main/compose.yaml -o compose.yaml
docker compose pull
docker compose up -d
docker compose exec linkport /linkport pair
```

Keep the pairing code private and continue to step 2. [Docker Hub](https://hub.docker.com/r/mymoyi/linkport) offers both `mymoyi/linkport:latest` and `mymoyi/linkport:1.2.0`. Compose pins the version. To fetch the image alone, use `docker pull mymoyi/linkport:1.2.0`.

For an existing offline 1.2.0 deployment, change only the image line in compose.yaml to `image: mymoyi/linkport:1.2.0`. Keep the project directory, volume, ports and proxy settings. Wait for downloads to finish, then run `docker compose pull` followed by `docker compose up -d`. Recreating the container briefly interrupts service. Keep the data volume.

### Offline installation

Check `uname -m` on the Docker host. Download the matching image, [compose.yaml](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/compose.yaml) and [SHA256SUMS](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/SHA256SUMS).

| Host CPU | Image |
| --- | --- |
| x86_64 or amd64 (Intel and AMD) | [AMD64](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/LinkPort-1.2.0-docker-amd64.tar.gz) |
| aarch64 or arm64 (64-bit ARM) | [ARM64](https://github.com/M0Yi/LinkPort/releases/download/v1.2.0/LinkPort-1.2.0-docker-arm64.tar.gz) |

On an internet-connected Linux host, the following script selects the architecture, downloads and checks the files, then starts the relay.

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

For a disconnected host, transfer the verified files together, run `docker load -i image-file.tar.gz` with the actual filename, then `docker compose up -d`. To build locally from the v1.2.0 source tree, run `docker build -t linkport:1.2.0 .` followed by `docker compose up -d` with that version’s Compose file.

## 2. Pair from your Mac

1. Use the complete `LP1:` code from step 1 or run `docker compose exec linkport /linkport pair` in the deployment directory. This code grants admin access. Keep it out of screenshots and chat messages.
2. In LinkPort for Mac, select **Docker**. Enter the NAS hostname or LAN IPv4 address without a scheme, path or port. Paste the pairing code and click **Connect**.
3. Choose **Sign In with Code**. Enter your phone number with country code, Telegram code and two-step password if required. The container signs in separately and receives no local Telegram session. Click **Refresh** to check its status.
4. With the relay running, paste a Telegram message link you have permission to download and choose **Get Link & Copy**. Paste the HTTP URL into a download manager that can reach the NAS. Docker mode uses the signed-in account to fetch the original message. Public web previews are available in local mode.

The Mac remembers the host. Enter the pairing code again after reopening LinkPort. The container stores its Telegram session in the data volume. Sign in again if Telegram expires or revokes the session.

## 3. Manage the service

Mac 1.3.0 works with Docker 1.2.0. The **Language** menu controls both panels, including container status and prompts. Choose **Delete Selected**, **Select All** or **Clear All** to manage tasks. Clearing applies to tasks in the current container when the confirmation opens. Local tasks stay intact. Deletions revoke links for future requests and cannot be undone. Refresh after a network interruption to check remaining tasks.

| Action | Effect |
| --- | --- |
| Disconnect or quit LinkPort | The container and relay keep running. |
| Stop Relay | Transfers stop. The control service, session and tasks remain. Start the relay manually to resume. |
| Start Relay | The relay fetches and checks saved media. Compatible downloaders can resume if the host and path stay the same. |
| Refresh Link | Refreshes the media reference and refuses to resume a changed file. |
| Delete a task | Revokes future requests. Files saved by the download manager remain. |
| Restart Docker | Restores the previous relay state from the volume and attempts to restore tasks if it was running. |

### Network access

TCP 18788 uses TLS 1.3 with certificate pinning for control. TCP 18787 maps to container port 18789 for plain HTTP downloads at random task paths. The engine uses 127.0.0.1:18787 inside the container. Keep the provided bridge network. The default port mappings bind to all host addresses. Use the host firewall to allow only trusted Macs on the control port and trusted downloaders on the file port. Avoid public exposure. Keep download links separate from the admin code.

### Storage and credential rotation

Compose mounts the named volume `linkport-data` at `/data`. The container runs as UID/GID 10001. Back up the volume before upgrades and retain the Compose project and volume names. Removing the volume erases pairing, sessions and tasks.

If the pairing code leaks, stop the container, secure the volume, remove only `control.json` from the offline volume, restart and retrieve a new code. If the Telegram session leaks, also revoke it in Telegram’s Devices settings.

### Troubleshooting

Check `docker compose ps`, `docker compose logs --tail 30` and outbound network access. To configure a proxy, set `LINKPORT_PROXY=socks5://host:port` in the deployment directory’s `.env` and run `docker compose up -d`. Use a host reachable from the container. After a disconnection, refresh, pair again or start the relay from the Mac. Prefer a stable NAS IP. If it changes, reconnect and replace the URL in your download manager.
