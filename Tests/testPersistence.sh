#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
cat Sources/Language.swift > .build/check.swift
sed '/^@main/,$d;s/NSPasteboard.general/NSPasteboard(name: NSPasteboard.Name("local.linkport.persistcheck"))/' Sources/LinkPort.swift >> .build/check.swift
sed '/^struct TaskList</,$d' Sources/TaskList.swift >> .build/check.swift
cat >>.build/check.swift <<'SWIFT'
for id in ["zh", "zh-Hans-CN", "zh-Hant-TW", "zh_HK", "ZH-cn"] {
  assert(InterfaceLanguage.resolve(.system, preferred: [id, "en"]) == .chinese)
}
for ids in [[], ["en"], ["ja-JP","zh-Hans"], ["fr"], ["zhx"]] {
  assert(InterfaceLanguage.resolve(.system, preferred: ids) == .english)
}
let en = InterfaceLanguage.resolve(.english, preferred: ["zh"])
let zh = InterfaceLanguage.resolve(.chinese, preferred: ["en"])
assert(en(.system) == "Follow System" && zh(.system) == "跟随系统")
assert(en(.backend("正在解析，剩余 12 项")) == "Resolving media · 12 remaining")
assert(en(.backend("LPERR \"不支持此文件类型\"")) == "Unsupported file type.")
assert(zh(.backend("PHONE_CODE_EXPIRED")) == "验证码已过期。")
assert(en(.backend("RPC 456")) == "RPC 456")
assert(en.removalTitle("Docker", count: 1, clear: false) == "Delete 1 task from Docker?")
assert(zh.removalTitle("本机", count: 3, clear: true) == "清空本机的 3 项任务？")
print("System languages / English fallback / overrides / relay messages passed")
let ids=Set((0..<300).map(String.init))
var list=TaskSelection()
list.prepare(ids)
assert(list.confirmation == nil)
list.selected=["1","299"]
list.prepare(ids)
assert(list.confirmation?.ids == ["1","299"])
list.confirmation=nil
assert(list.selected == ["1","299"])
list.toggleAll(ids)
assert(list.selected == ids)
list.toggleAll(ids)
assert(list.selected.isEmpty)
list.prepare(ids,clear:true)
list.selected.insert("new")
assert(list.confirmation?.ids==ids && list.confirmation?.clear==true)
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
let added=(1...4).map { n in FileRow(name:"file-\(n)",size:"",id:UUID().uuidString,
 source:"https://t.me/test/\(n+2)",url:"http://127.0.0.1/test-\(n)",identity:"doc-\(n)") }
second.files += added
second.save()
second.copied=added[0].url
second.failures[added[0].id]="failed"
second.busy=true
second.remove([added[0].id])
assert(second.files.count==5)
second.busy=false
second.remove([added[0].id,added[2].id,"already-removed"])
assert(second.files.map(\.id)==[task.id,added[1].id,added[3].id])
assert(second.copied.isEmpty && second.failures[added[0].id]==nil)
assert(Relay(folder:folder).files.count==3)
let snapshot=Set(second.files.map(\.id))
second.files.append(added[0])
second.remove(snapshot)
assert(second.files.map(\.id)==[added[0].id])
second.remove(Set(second.files.map(\.id)))
assert(second.ready && Relay(folder:folder).files.isEmpty)
let blocked=Relay(folder:folder)
blocked.files=added
blocked.saveError = .saveFailure
blocked.remove(Set(added.map(\.id)))
assert(blocked.files.count==4)
let active=Relay(folder:folder)
let pipe=Pipe()
active.files=added
active.pipe=pipe
active.proc=Process()
active.live=Set(added.map(\.id))
active.remove([added[1].id,added[3].id])
pipe.fileHandleForWriting.closeFile()
let revoked=String(decoding:pipe.fileHandleForReading.readDataToEndOfFile(),as:UTF8.self)
assert(Set(revoked.components(separatedBy:"\n").filter{!$0.isEmpty})==[added[1].id,added[3].id])
assert(en(active.status) == "Deleted 2 local tasks." && zh(active.status) == "已删除 2 项本机任务")
assert(active.live==[added[0].id,added[2].id])
print("Selection / cancel / clear / persistence / restart / scoped revocation passed")
SWIFT
swift .build/check.swift
