## [Download LinkPort 1.3.0 for Mac · Universal DMG](https://github.com/M0Yi/LinkPort/releases/download/v1.3.0/LinkPort-1.3.0-macOS-universal.dmg)

[简体中文](README.zh-CN.md) · [Release notes and SHA-256](https://github.com/M0Yi/LinkPort/releases/tag/v1.3.0) · [Docker Hub](https://hub.docker.com/r/mymoyi/linkport) · [NAS setup](Docs/Docker.md) · [Compose](compose.yaml) · [Offline images](https://github.com/M0Yi/LinkPort/releases/tag/v1.2.0)

Requires macOS 13 or later on Apple silicon or Intel. Open the DMG and drag LinkPort to Applications. The app is ad hoc signed and has not been notarized by Apple. macOS may show a warning on first launch.

<img src="Docs/Icon.png" width="88" alt="LinkPort">

# LinkPort for macOS

Copy a Telegram video message link, paste it into LinkPort and choose **Get Link & Copy**. Paste the resulting URL into a download manager on your Mac or NAS. LinkPort fetches the media. Your download manager saves the file and tracks progress.

[Security and privacy](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [License overview](Docs/License.md)

## Screenshots

**This Mac** — Paste a Telegram message link and choose **Get Link & Copy**. You can copy a saved URL again or select multiple tasks to delete.

![LinkPort in light mode with the local relay running and two of four sample video tasks selected](Docs/Screenshots/LinkPort-Mac-EN.png)

**Docker** — Control the relay on your NAS from your Mac. Once the NAS download manager starts the transfer, you can shut down your Mac.

![LinkPort in dark mode connected to a Docker relay on a NAS, with controls to copy URLs and refresh media links](Docs/Screenshots/LinkPort-Docker-EN.png)

## Interface language

The **Language** menu at the top right starts on **Follow System**. If Chinese is the first preferred language on macOS, LinkPort uses Simplified Chinese. English is the default for all other languages and when the preference is unavailable.

Choose **English** or **简体中文** to override the system. Both the Mac and Docker panels update immediately. LinkPort remembers the setting across launches. Switching languages keeps the relay, sign-in and tasks intact. macOS controls the language of system permission dialogs.

## Get a download link

Paste one message link at a time, for example `https://t.me/telegram/193`. Only download media you have permission to access and save.

| Goal | What to do | Result |
| --- | --- | --- |
| Preview a public video | Paste a public message with one supported video while signed out | Temporary HTTPS preview URL. Quality may differ from the original. |
| Fetch an accessible video or file | Choose **Sign In with Code**, then paste the link | HTTP URL served by your Mac |
| Keep downloads on this Mac | Enable **This Mac only** before starting the relay | Loopback URL |
| Download on a NAS or another computer | Keep the default LAN mode | Private IPv4 address of the Mac on port 18787 |

Enter your phone number with its country code, the Telegram code and your two-step password if prompted. LinkPort creates a separate session without using another Telegram app’s login data. The gear menu sets a proxy for sign-in and relay traffic on the next connection. Public previews use the system network.

## Manage tasks

- Check rows and choose **Delete Selected**. **Deselect** resets your selection.
- **Select All** includes rows outside the visible area. **Deselect All** clears the selection.
- **Clear All** applies to the current list regardless of selection. Check the Mac or Docker host and count before confirming. Tasks added after the confirmation opened are kept.

Deleting a task revokes its relay URL for future requests and may interrupt segmented downloads or resuming. Saved files, Telegram messages and sign-in details are kept. Local and Docker lists are separate. Other clients connected to the same container see its changes. Docker deletions run one at a time. Refresh after an interruption before retrying.

## Run the relay on a NAS

The Mac client works with the existing Docker 1.2.0 image. Docker chooses the AMD64 or ARM64 build for your NAS. In an empty directory on the NAS, run

```sh
docker pull mymoyi/linkport:1.2.0
curl -fsSL https://raw.githubusercontent.com/M0Yi/LinkPort/main/compose.yaml -o compose.yaml
docker compose up -d
docker compose exec linkport /linkport pair
```

On the Mac, open **Docker**, enter the host and pairing code, then sign in to Telegram in the container. Once a NAS download manager has the link, you can shut down the Mac. The container keeps its own session and tasks. **Disconnect** closes the control connection. **Stop Relay** interrupts downloads.

Restrict TCP 18788 (TLS control) and 18787 (HTTP downloads) to trusted devices. Keep both off the public internet. See the [Docker setup guide](Docs/Docker.md).

## Resume a local download

1. Keep your Mac awake with LinkPort running. **Stop Relay** interrupts transfers and keeps your sign-in and tasks.
2. Reopen the app and click **Start Relay**. LinkPort checks the original media ID and size before restoring each task. It rejects a changed file.
3. With the same Mac IP and access mode, the port and task path stay the same. Resume the original task in a download manager that supports HTTP Range. Update the URL there if the IP changes. Resuming also depends on the saved progress and server response.
4. Use **Refresh Preview** for expired preview links. Avoid resuming a preview with an original file because their contents may differ.

## Troubleshoot local access

- LAN mode selects the first usable private IPv4 address on an `en` interface and accepts private clients on that subnet. Check multiple interfaces, guest Wi-Fi isolation, firewalls and proxies. If no interface is available, use **This Mac only**.
- **Anyone on the subnet with a task URL can fetch the file.** Task paths use random UUIDs. Use HTTP only on trusted networks and avoid port forwarding.
- Check for another running instance if the port is busy. Stop the relay before changing access mode.
- Restoration requires access to the original message and a valid session. Telegram network and account restrictions still apply.

## Build and test

Use a Mac with Xcode and SwiftUI, Go 1.25.8 or automatic Go toolchain downloads, and access to a Go module proxy. Development and testing used Apple silicon and Swift 6.4.

```sh
git clone https://github.com/M0Yi/LinkPort.git
cd LinkPort
bash Scripts/build.sh
open .build/LinkPort.app
```

The script signs the app locally. Run one copy at a time because copies share the session database and relay port. Use `bash Scripts/package-universal.sh` to build a universal DMG.

| Directory | Contents |
| --- | --- |
| [Container](Container) | Docker control service, pairing, restoration and file relay |
| [Sources](Sources) | SwiftUI, languages, process communication, previews and persistence |
| [Engine](Engine) | Added and modified tdl files, including HTTP, sign-in and tests |
| [Scripts](Scripts) | Source verification, assembly, builds, signing and icon generation |
| [Resources](Resources) | App metadata, permission translations and icon |
| [Tests](Tests) | Isolated task and Docker client checks |

`bash Scripts/prepare.sh` verifies [tdl v0.20.4](https://github.com/iyear/tdl/tree/v0.20.4) and overlays complete files from Engine into `.build/upstream/github.com/iyear/tdl@v0.20.4`. Upstream go.mod and go.sum specify dependencies. Edit Engine directly. All LinkPort changes are in this repository.

Run `bash Scripts/test.sh` for language selection, fallback, LAN and loopback listeners, Range GET/HEAD, restart, persistence and restoration failure checks. Tests use temporary ports, simulated media and a private IPv4 interface. They require no Telegram account. Live sign-in, cross-device transfers and individual download managers need separate testing.

On macOS, `bash Tests/integration.sh` checks pairing, control and restoration against a simulated engine. Keep local ports 18788 and 18789 free. The two Linux Docker architectures use separate build jobs.

## License

LinkPort uses the [GNU AGPL version 3 only](LICENSE). See [notices and upstream changes](NOTICE.md). LinkPort is independent of Telegram. The project license does not cover downloaded media.
