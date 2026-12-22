// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

@main struct RemoteCheck {
  @MainActor static func main() async throws {
    let pair = readLine()!
    var fields = pair.components(separatedBy: ":")
    let client = Remote()
    client.host = "127.0.0.1"
    func waitForReply() async throws {
      for _ in 0..<300 {
        if !client.waiting && client.state?.Busy != true { return }
        try await Task.sleep(nanoseconds: 50_000_000)
      }
      fatalError("test timeout")
    }
    fields[1] = String(repeating: "0", count: 64)
    client.pair = fields.joined(separator: ":")
    client.connect()
    try await waitForReply()
    precondition(client.state == nil)
    client.pair = pair
    client.connect()
    try await waitForReply()
    precondition(client.state?.Authorized == false, client.note.english)
    client.request("login")
    try await waitForReply()
    for p in ["LPPHONE", "LPCODE", "LPPASS"] {
      precondition(client.state?.Prompt == p, client.note.english)
      client.request("answer", "mock")
      try await waitForReply()
    }
    precondition(client.state?.Running == true, client.note.english)
    client.request("add", "https://t.me/test/123")
    try await waitForReply()
    let id = client.state!.Tasks.first!.id
    precondition(client.copied == id)
    client.disconnect()
    client.pair = pair
    client.connect()
    try await waitForReply()
    precondition(client.state?.Tasks.first?.Live == true)
    client.request("stop")
    try await waitForReply()
    precondition(client.state?.Authorized == true && client.state?.Running == false)
    client.request("start")
    try await waitForReply()
    precondition(client.state?.Tasks.first?.id == id && client.state?.Tasks.first?.Live == true)
    for n in 1...3 {
      client.request("add", "https://t.me/test/\(n)")
      try await waitForReply()
    }
    let all = client.state!.Tasks.map(\.id)
    precondition(all.count == 4)
    client.remove([id, all[1]])
    try await waitForReply()
    precondition(client.state!.Tasks.map(\.id) == [all[0], all[2]])
    precondition(client.state!.Running && client.state!.Authorized)
    let snapshot = Set(client.state!.Tasks.map(\.id))
    client.request("add", "https://t.me/test/456")
    try await waitForReply()
    client.remove(snapshot)
    try await waitForReply()
    precondition(client.state!.Tasks.count == 1 && client.state!.Tasks[0].Source.hasSuffix("/456"))
    client.request("stop")
    try await waitForReply()
    // Simulate a different controller deleting one task after we opened the dialog.
    client.request("start")
    try await waitForReply()
    client.request("add", "https://t.me/test/457")
    try await waitForReply()
    let stale = client.state!
    client.request("remove", stale.Tasks[0].id)
    try await waitForReply()
    client.state = stale
    client.remove(Set(stale.Tasks.map(\.id)))
    try await waitForReply()
    precondition(client.note.english == "Deleted 1 Docker task. Already removed: 1.")
    precondition(client.note.chinese.contains("已删除 1 项") && client.note.chinese.contains("另有 1 项"))
    client.request("status")
    try await waitForReply()
    precondition(client.state!.Tasks.isEmpty)
    client.request("add", "https://t.me/test/458")
    try await waitForReply()
    client.request("stop")
    try await waitForReply()
    client.remove(Set(client.state!.Tasks.map(\.id)))
    try await waitForReply()
    precondition(client.state!.Authorized && !client.state!.Running)
    precondition(client.state?.Tasks.count == 0)
    client.request("stop")
    try await waitForReply()
    client.disconnect()
    print(
      "TLS pin rejection, pairing, auth prompts, add, disconnect, stop, restart and remove passed")
  }
}
