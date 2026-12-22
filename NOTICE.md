# LinkPort 1.1.0 · Notices

Copyright © 2026 LinkPort contributors. SPDX-License-Identifier: AGPL-3.0-only.

LinkPort is an independent project. It is not endorsed by Telegram or the tdl authors.
The SwiftUI application, original icon, documentation, build scripts, tests and
LinkPort changes to the engine are offered under the GNU Affero General Public
License, version 3 only. See [LICENSE](LICENSE) for the full terms and warranty disclaimer.
Third-party works retain their respective notices and licenses.

## Engine and source offer

The Go engine is a modified version of [iyear/tdl v0.20.4](https://github.com/iyear/tdl/tree/v0.20.4),
licensed under GNU AGPL v3 by its respective authors. The upstream source for the
main module is pinned by SHA-256 in Scripts/prepare.sh. Its go.mod and go.sum
specify the other modules, including tdl/core, tdl/extension and gotd/td.

Changes by LinkPort contributors on 2026-12-21, relative to the tag above:

- Engine/app/login/{code,qr}.go — exchange interactive prompts with a GUI process.
- Engine/cmd/dl.go and Engine/app/dl/dl.go — start the relay without an initial URL.
- Engine/app/dl/{serve,lan,bounded}.go — process commands on stdin, restrict network
  scope, serve individual files at stable paths, check media identity and cap ranges.
- Engine/app/dl/*_test.go — added scope, byte range and restart tests for these changes.

Get the source and build scripts at https://github.com/M0Yi/LinkPort/tree/v1.1.0 .
Run bash Scripts/prepare.sh to assemble the complete modified main module.
If you serve a modified build, update the source links in the app and relay
to point to the corresponding source of your version and retain notices.
