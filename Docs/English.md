# LinkPort for macOS

Copy a Telegram message link, paste it into LinkPort and select **提取并复制**. Paste the resulting URL into a download manager. The UI is in Simplified Chinese.

From the project root, run `bash Scripts/build.sh` on a Mac with Xcode and Go 1.25.8 or a compatible automatic toolchain. Open `.build/LinkPort.app`. The local build is ad hoc signed. Run `bash Scripts/test.sh` for synthetic range, network and persistence tests. Development was on Apple Silicon with Swift 6.4.

- Without authorization, a public page containing one supported video may provide a temporary preview URL. Quality may differ from the original.
- For authorized access, choose **验证码授权**. Enter your phone number, verification code and two-step password if requested. The app maintains its own session.
- By default, an HTTP relay listens on a private LAN interface at port 18787. Anyone on the subnet with a task URL can fetch that file. Use a trusted network or select **仅本机** for loopback before starting. Keep the Mac awake during transfers.
- **停止服务** stops the relay and retains tasks and authorization. **启动服务** restores tasks. With the same IP and mode, compatible clients can resume using the same URL. The external client stores download progress.

All LinkPort modifications to [tdl v0.20.4](https://github.com/iyear/tdl/tree/v0.20.4) are in [Engine](../Engine). The preparation script verifies the upstream archive and assembles the modified source. See [license](../LICENSE), [notices](../NOTICE.md) and [security](../SECURITY.md). Only download media you are permitted to access and save.

## Selecting and deleting tasks (Mac 1.2.1)

Check several rows, then choose **删除所选** to remove them. **全选** selects the whole list. **清空全部** clears the current list, regardless of selection. Confirm the scope and count before continuing. Removed relay URLs stop accepting new requests. Telegram messages, saved downloads and account sessions remain intact. Docker 1.2.0 needs no upgrade. Remote removals run sequentially, so refresh the list after any interruption.

## Docker / NAS mode (v1.2.0)

Use the [Docker Hub image](https://hub.docker.com/r/mymoyi/linkport) for Linux AMD64 and ARM64. Save [compose.yaml](../compose.yaml) in a new directory on your NAS, run `docker compose up -d`, then `docker compose exec linkport /linkport pair`. In the Mac Docker panel enter the NAS host and pairing string. Sign in to Telegram in the container, then copy the generated URL to your NAS downloader. Closing the Mac client leaves the remote relay running. Restrict TCP 18788 (pinned TLS administration) and 18787 (HTTP downloads) to trusted clients with a firewall. The pairing code grants administrative access. [Deployment guide](Docker.md).
