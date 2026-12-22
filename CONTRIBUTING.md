# Contributing to LinkPort

1. Branch from main. Include reproduction steps, the macOS version and expected behavior. Use synthetic examples.
2. Edit SwiftUI in [Sources](Sources). Provide English and Simplified Chinese for new interface text. Test both overrides and the system default. For engine changes, edit full Go files in [Engine](Engine), preserve upstream notices and date your changes. The build regenerates `.build`.
3. Run `bash Scripts/test.sh` and `bash Scripts/build.sh`. For relay changes, check loopback and LAN transfers, stopping, restoring and resuming. Run `bash Tests/integration.sh` for Docker control changes.
4. Keep each pull request focused. Describe what you tested and confirm you can contribute under [AGPL-3.0-only](LICENSE).
5. Exclude preferences, sessions, task lists, live URLs, media and build artifacts. See [Security](SECURITY.md) for private reports.

# 参与 LinkPort

1. 从 main 创建分支。说明问题、复现步骤、macOS 版本和预期结果，使用模拟数据。
2. 修改 SwiftUI 时编辑 Sources。调整中转功能时编辑 Engine 中的完整 Go 文件，保留上游声明，标明变更日期。不要直接编辑 .build 下的生成文件。
3. 执行 `bash Scripts/test.sh` 和 `bash Scripts/build.sh`。涉及中转时检查仅本机、局域网、停止服务、恢复任务和断点续传。
4. 通过 Pull Request 提交单一主题的修改。请说明实测覆盖范围，并确认有权按本项目 [AGPL-3.0-only](LICENSE) 条款贡献这些内容。
5. 不要提交本机偏好、会话、任务清单、真实访问链接、下载的媒体或编译产物。安全问题请参考 [SECURITY.md](SECURITY.md)。
