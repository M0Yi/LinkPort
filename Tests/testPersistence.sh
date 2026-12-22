#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
sed '/^@main/,$d;s/NSPasteboard.general/NSPasteboard(name: NSPasteboard.Name("local.linkport.persistcheck"))/' Sources/LinkPort.swift > .build/check.swift
cat >>.build/check.swift <<'SWIFT'
let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let first=Relay(folder:folder)
let task=FileRow(name:"demo",size:"",id:UUID().uuidString,source:"https://t.me/test/1",url:"",identity:"")
let link="http://127.0.0.1:18787/"+task.id
let msg="LPFILE "+String(decoding:try JSONEncoder().encode(["demo","6400",link,"doc-1-6400"]),as:UTF8.self)
first.ready=true;first.pending=[task];first.requested=task.id
first.read(msg);first.stop()
assert(first.ready && first.files.count==1 && first.live.isEmpty)
let second=Relay(folder:folder)
second.ready=true
assert(second.files.first?.url==link)
second.pending=second.files;second.read("LPREADY 127.0.0.1:18787");second.read(msg)
assert(second.files.count==1 && second.live.contains(task.id) && second.files[0].url==link)
second.stop();second.pending=second.files;second.read("LPERR changed")
assert(second.files.count==1 && second.live.isEmpty)
second.remove(second.files[0]);assert(Relay(folder:folder).files.isEmpty)
print("Persistence / stop / replay / failed replay / removal passed")
SWIFT
swift .build/check.swift
