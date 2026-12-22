#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'if [[ -n "${pid:-}" ]]; then kill "$pid" 2>/dev/null || true; fi; rm -rf "$dir"' EXIT
cp Container/{go.mod,main.go,service.go} "$dir/"
sed -e 's|NSPasteboard.general|NSPasteboard(name: NSPasteboard.Name("LinkPort.Tests"))|' -e '/UserDefaults.standard.set(host/d' Sources/Remote.swift > "$dir/Remote.swift"
swiftc -parse-as-library Sources/Language.swift Sources/TaskList.swift "$dir/Remote.swift" Tests/RemoteCheck.swift -o "$dir/client"
# Extract the same fake Telegram engine used by the Go tests.
sed -n '/^.*#!/,$p' Container/service_test.go | sed '1s/.*#!/#!/; /^done`/q' | sed 's/^done`.*/done/' > "$dir/fake"
cd "$dir"
chmod +x fake
sed -i '' -e 's|"/engine"|"./fake"|' -e 's|Addr: ":187|Addr: "127.0.0.1:187|g' main.go
go build -o supervisor .
./supervisor &
pid=$!
for _ in {1..30}; do if ./supervisor health 2>/dev/null; then break; fi; sleep .1; done
kill -0 "$pid"
./supervisor pair | ./client
