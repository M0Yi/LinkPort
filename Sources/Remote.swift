import CryptoKit
// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct RemoteTask: Decodable, Identifiable {
  let id, Name, Size, Source, Failure: String
  let Live: Bool
  enum CodingKeys: String, CodingKey {
    case id = "ID"
    case Name, Size, Source, Failure, Live
  }
}
struct RemoteStatus: Decodable {
  let Authorized, Running, Active, Busy: Bool
  let Prompt, Message: String
  let Tasks: [RemoteTask]
}

final class Pin: NSObject, URLSessionDelegate, URLSessionTaskDelegate, @unchecked Sendable {
  let fingerprint: String
  init(_ hash: String) { fingerprint = hash }
  func urlSession(
    _ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
      let trust = challenge.protectionSpace.serverTrust,
      let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let leaf = chain.first,
      SHA256.hash(data: SecCertificateCopyData(leaf) as Data).map({ String(format: "%02x", $0) })
        .joined() == fingerprint
    else {
      completionHandler(.cancelAuthenticationChallenge, nil)
      return
    }
    completionHandler(.useCredential, URLCredential(trust: trust))
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

@MainActor final class Remote: ObservableObject {
  @Published var host = UserDefaults.standard.string(forKey: "dockerHost") ?? ""
  @Published var pair = ""
  @Published var link = ""
  @Published var answer = ""
  @Published var note: Message = .empty
  @Published var copied = ""
  @Published var state: RemoteStatus?
  @Published var waiting = false
  private var session: URLSession?
  private var token = "", pending = ""
  private var epoch = 0
  func connect() {
    host = host.trimmingCharacters(in: .whitespacesAndNewlines)
    let fields = pair.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ":")
    guard host.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$"#, options: .regularExpression) != nil,
      fields.count == 3, fields[0] == "LP1",
      fields.dropFirst().allSatisfy({
        $0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil
      })
    else {
      note = .badPair
      return
    }
    session = URLSession(configuration: .ephemeral, delegate: Pin(fields[1]), delegateQueue: nil)
    token = fields[2]
    pair = ""
    request("status")
  }
  func disconnect() {
    epoch += 1
    session?.invalidateAndCancel()
    session = nil
    state = nil
    waiting = false
    token = ""
    answer = ""
    pair = ""
    pending = ""
    link = ""
    copied = ""
    note = .disconnected
  }
  func copy(_ item: RemoteTask) {
    guard item.Live else { return }
    let board = NSPasteboard.general
    board.clearContents()
    board.setString("http://" + host + ":18787/" + item.id, forType: .string)
    copied = item.id
    note = .remoteCopied
  }
  private func controlRequest(_ url: URL, _ action: String, _ value: String) -> URLRequest {
    var req = URLRequest(url: url, timeoutInterval: 12)
    req.httpMethod = "POST"
    req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try? JSONEncoder().encode(["Action": action, "Value": value])
    return req
  }

  // The 1.2.0 container accepts one ID at a time. Only use the confirmed IDs,
  // never a new row that appeared during the batch.
  func remove(_ ids: Set<String>) {
    guard let session, !waiting, let initial = state, !initial.Busy, initial.Prompt.isEmpty,
      let url = URL(string: "https://" + host + ":18788/v1/control")
    else { return }
    let targets = initial.Tasks.map(\.id).filter(ids.contains)
    guard !targets.isEmpty else { return }
    let current = epoch
    waiting = true
    Task {
      defer { if current == epoch { waiting = false } }
      var completed = 0
      var skipped = 0
      do {
        for id in targets {
          guard current == epoch else { return }
          if state?.Tasks.contains(where: { $0.id == id }) != true {
            skipped += 1
            continue
          }
          note = Message(
            "Deleting Docker tasks · \(completed + skipped) / \(targets.count)",
            "正在删除容器任务 · \(completed + skipped) / \(targets.count)")
          var (data, response) = try await session.data(for: controlRequest(url, "remove", id))
          guard current == epoch else { return }
          // A 409 can mean a second controller removed the same task, or the relay is busy.
          let conflict = (response as? HTTPURLResponse)?.statusCode == 409
          if conflict {
            (data, response) = try await session.data(for: controlRequest(url, "status", ""))
            guard current == epoch else { return }
          }
          guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
          }
          let result = try JSONDecoder().decode(RemoteStatus.self, from: data)
          state = result
          guard !result.Tasks.contains(where: { $0.id == id }),
            !result.Message.contains("无法保存")
          else { throw URLError(.cannotWriteToFile) }
          if copied == id { copied = "" }
          if conflict { skipped += 1 } else { completed += 1 }
        }
        note = Message(
          "Deleted \(completed) Docker \(completed == 1 ? "task" : "tasks")."
            + (skipped > 0 ? " Already removed: \(skipped)." : ""),
          "已删除 \(completed) 项容器任务" + (skipped > 0 ? "，另有 \(skipped) 项已被移除" : ""))
      } catch {
        guard current == epoch else { return }
        note = Message(
          "Deletion interrupted. Confirmed \(completed + skipped) of \(targets.count). Refresh and try again.",
          "删除中断，已确认 \(completed + skipped) / \(targets.count) 项。请刷新任务列表后重试。")
      }
    }
  }
  func request(_ action: String, _ value: String = "") {
    guard let session = session, !waiting,
      let url = URL(string: "https://" + host + ":18788/v1/control")
    else { return }
    let current = epoch
    let req = controlRequest(url, action, value)
    if action == "add" { pending = value }
    if action == "stop" { pending = "" }
    waiting = true
    note = .empty
    Task {
      do {
        let (data, response) = try await session.data(for: req)
        guard current == epoch else { return }
        waiting = false
        let code = (response as? HTTPURLResponse)?.statusCode
        guard code == 200 else {
          if state == nil { disconnect() }
          pending = ""
          note = code == 401 ? .pairExpired : .retry
          return
        }
        let result = try JSONDecoder().decode(RemoteStatus.self, from: data)
        state = result
        UserDefaults.standard.set(host, forKey: "dockerHost")
        if result.Busy {
          try? await Task.sleep(nanoseconds: 850_000_000)
          if current == epoch && state?.Busy == true { request("status") }
        } else if !pending.isEmpty {
          if let f = result.Tasks.first(where: {
            $0.Source == pending && $0.Live && $0.Failure.isEmpty
          }) {
            copy(f)
            if link == pending { link = "" }
          }
          pending = ""
        }
      } catch {
        guard current == epoch else { return }
        disconnect()
        note = .connectFailure
      }
    }
  }
}
struct DockerPanel: View {
  @ObservedObject var client: Remote
  let l: InterfaceLanguage
  @State private var stopping = false
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label(l(.dockerTitle), systemImage: "server.rack").font(.title2.bold())
        Spacer()
        Link(
          l(.guide),
          destination: URL(
            string:
              "https://github.com/M0Yi/LinkPort/blob/v1.3.0/Docs/Docker\(l == .chinese ? ".zh-CN" : "").md"
          )!)
        if client.state != nil {
          Button(l(.disconnect)) { client.disconnect() }.disabled(client.waiting)
        }
      }
      if let st = client.state {
        HStack {
          Circle().fill(st.Running ? Color.teal : Color.secondary).frame(width: 9, height: 9)
          Text(client.host).bold().lineLimit(1)
          Text(st.Authorized ? l(.authorized) : l(.unauthorized))
          Text(st.Running ? l(.running) : l(.stopped))
          Spacer()
          Button(l(.refresh)) { client.request("status") }
          if st.Active {
            Button(st.Running ? l(.stopRelay) : l(.cancel)) { stopping = true }
          } else if st.Authorized {
            Button(l(.startRelay)) { client.request("start") }
          } else {
            Button(l(.signIn)) { client.request("login") }.buttonStyle(.borderedProminent)
          }
        }.disabled(client.waiting)
        if !st.Prompt.isEmpty {
          HStack {
            if st.Prompt == "LPPHONE" {
              TextField(l(.phone), text: $client.answer)
            } else {
              SecureField(
                st.Prompt == "LPCODE" ? l(.code) : l(.password), text: $client.answer)
            }
            Button(l(.submit)) {
              client.request("answer", client.answer)
              client.answer = ""
            }.disabled(client.answer.isEmpty || client.waiting).keyboardShortcut(.defaultAction)
          }.controlSize(.large)
        } else if st.Running {
          HStack {
            TextField(l(.placeholder), text: $client.link)
            Button(l(.paste)) { client.link = NSPasteboard.general.string(forType: .string) ?? "" }
            Button(l(.extract)) {
              client.link = client.link.trimmingCharacters(in: .whitespacesAndNewlines)
              client.request("add", client.link)
            }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(
              client.link.isEmpty)
          }.controlSize(.large).disabled(client.waiting || st.Busy)
        }
        TaskList(
          l: l, scope: "Docker · " + client.host, items: st.Tasks,
          locked: client.waiting || st.Busy || !st.Prompt.isEmpty, remove: client.remove
        ) { f in
          Image(systemName: "film").foregroundStyle(.teal)
          VStack(alignment: .leading, spacing: 4) {
            Text(f.Name).bold().lineLimit(1)
            Text(
              l.size(Int64(f.Size) ?? 0) + " · "
                + (f.Failure.isEmpty
                  ? (f.Live ? l(.available) : l(.waiting)) : l(.backend(f.Failure)))
            ).font(.caption).foregroundStyle(.secondary)
          }
          Spacer()
          if f.Live { Button(client.copied == f.id ? l(.again) : l(.copy)) { client.copy(f) } }
          if st.Running { Button(l(.resolveAgain)) { client.request("add", f.Source) } }
        }
      } else {
        VStack(alignment: .leading, spacing: 14) {
          Text(l(.pairTitle)).font(.headline)
          TextField(l(.host), text: $client.host)
          SecureField(l(.pairCode), text: $client.pair)
          Text(l(.pairHint)).foregroundStyle(.secondary)
          Text("docker compose exec linkport /linkport pair").font(
            .system(.body, design: .monospaced)
          ).textSelection(.enabled)
          Button(l(.connect)) { client.connect() }.keyboardShortcut(.defaultAction).buttonStyle(
            .borderedProminent)
        }.padding(18).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
          .controlSize(.large).disabled(client.waiting)
        Spacer()
      }
      HStack {
        if client.waiting || client.state?.Busy == true { ProgressView().controlSize(.small) }
        Text(
          l(
            client.note.isEmpty
              ? (client.state.map { Message.backend($0.Message) } ?? .tls) : client.note)
        ).textSelection(.enabled)
      }
      Label(l(.remoteHint), systemImage: "network").font(.callout)
        .foregroundStyle(.secondary)
    }.alert(l(.remoteStop), isPresented: $stopping) {
      Button(l(.stop), role: .destructive) { client.request("stop") }
      Button(l(.cancel), role: .cancel) {}
    }
  }
}
