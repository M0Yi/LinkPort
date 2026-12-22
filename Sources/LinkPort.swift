import CoreImage
// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct FileRow: Identifiable, Codable {
  let name, size, id, source, url, identity: String
}
class Relay: ObservableObject {
  @Published var input = ""
  @Published var status: Message = .previewHint
  @Published var password = ""
  @Published var copied = ""
  @Published var prompt = ""
  @Published var files = [FileRow]()
  @Published var login = false
  @Published var busy = false
  @Published var ask = false
  @Published var ready = UserDefaults.standard.bool(forKey: "logged")
  var proc: Process?, pipe: Pipe?, buffer = Data(), last = ""
  let storage: URL
  @Published var live = Set<String>()
  @Published var failures = [String: String]()
  @Published var listening = false
  @Published var saveError: Message = .empty
  var pending = [FileRow]()
  var requested = ""
  init(
    folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/LinkPort")
  ) {
    storage = folder.appendingPathComponent("Tasks.json")
    if FileManager.default.fileExists(atPath: storage.path) {
      do { files = try JSONDecoder().decode([FileRow].self, from: Data(contentsOf: storage)) } catch
      { saveError = .readFailure }
    }
    if ready { status = .session }
  }
  @discardableResult
  func save(_ records: [FileRow]? = nil) -> Bool {
    guard saveError.isEmpty else { return false }
    do {
      try FileManager.default.createDirectory(
        at: storage.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      try JSONEncoder().encode(records ?? files).write(to: storage, options: .atomic)
      return true
    } catch {
      saveError = .saveFailure
      return false
    }
  }
  func remove(_ ids: Set<String>) {
    guard !busy, !login, !ids.isEmpty else { return }
    let removed = files.filter { ids.contains($0.id) }
    guard !removed.isEmpty else { return }
    let remaining = files.filter { !ids.contains($0.id) }
    guard save(remaining) else {
      status = .removeFailure
      return
    }
    files = remaining
    failures = failures.filter { !ids.contains($0.key) }
    if removed.contains(where: { $0.url == copied }) { copied = "" }
    let active = live.intersection(ids)
    live.subtract(ids)
    if !active.isEmpty {
      send(active.joined(separator: "\n"))
      if proc == nil {
        status = .removeStopped
        return
      }
    }
    status = Message(
      "Deleted \(removed.count) local \(removed.count == 1 ? "task" : "tasks").",
      "已删除 \(removed.count) 项本机任务")
  }
  func resume(_ proxy: String) {
    pending = files.filter { !$0.identity.isEmpty }
    busy = true
    start(false, proxy)
  }
  func advance() {
    guard let f = pending.first else {
      busy = false
      status =
        failures.isEmpty
        ? Message("Relay running · \(live.count) restored", "服务运行中 · 已恢复 \(live.count) 项")
        : .restorePartial
      return
    }
    status = Message("Restoring " + f.name, "正在恢复 " + f.name)
    if let d = try? JSONEncoder().encode([f.source, f.id, f.identity]) {
      send(String(decoding: d, as: UTF8.self))
    }
  }
  func stop() {
    let p = proc
    proc = nil
    pipe?.fileHandleForWriting.closeFile()
    if p?.isRunning == true { p?.terminate() }
    pipe = nil
    busy = false
    login = false
    prompt = ""
    ask = false
    password = ""
    copied = ""
    live = []
    pending = []
    requested = ""
    listening = false
    failures = [:]
    status = .stopDone
  }
  func start(_ auth: Bool, _ proxy: String) {
    let p = Process()
    let out = Pipe()
    let pin = Pipe()
    let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/LinkPort")
    p.executableURL = Bundle.main.url(forAuxiliaryExecutable: "engine")
    p.arguments =
      (auth ? ["login", "-T", "code"] : ["dl", "--serve"]) + ["--reconnect-timeout", "25s"]
      + (proxy.isEmpty ? [] : ["--proxy", proxy])
    p.environment = [
      "LP_LOCAL": UserDefaults.standard.bool(forKey: "localOnly") ? "1" : "0", "HOME": home.path,
      "PATH": "/usr/bin:/bin", "NO_COLOR": "1",
    ]
    p.currentDirectoryURL = home
    p.standardOutput = out
    p.standardError = out
    p.standardInput = pin
    proc = p
    pipe = pin
    buffer = Data()
    last = ""
    login = auth
    status = auth ? .connecting : .reading
    do {
      try FileManager.default.createDirectory(
        at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      try p.run()
      DispatchQueue.global().async {
        let h = out.fileHandleForReading
        while true {
          let d = h.availableData
          if d.isEmpty { break }
          DispatchQueue.main.async {
            guard self.proc === p else { return }
            self.buffer.append(d)
            while let i = self.buffer.firstIndex(of: 10) {
              let line = String(decoding: self.buffer[..<i], as: UTF8.self)
              self.buffer.removeSubrange(...i)
              self.read(line)
            }
          }
        }
        p.waitUntilExit()
        DispatchQueue.main.async {
          guard self.proc === p else { return }
          self.stop()
          if auth && p.terminationStatus == 0 {
            self.ready = true
            UserDefaults.standard.set(true, forKey: "logged")
            self.status = .signedIn
            self.resume(proxy)
          } else if self.last.contains("not authorized")
            || self.last.contains("AUTH_KEY_UNREGISTERED")
          {
            self.ready = false
            UserDefaults.standard.set(false, forKey: "logged")
            self.status = .expired
          } else {
            self.status = .ended.appending(.backend(self.last))
          }
        }
      }
    } catch {
      stop()
      status = .launchFailure
    }
  }
  func read(_ line: String) {
    if ["LPPHONE", "LPCODE", "LPPASS"].contains(line) {
      ask = true
      prompt = line
      status =
        line == "LPPHONE"
        ? .phoneHint
        : (line == "LPCODE" ? .codeHint : .passwordHint)
    } else if line.hasPrefix("LPREADY ") {
      listening = true
      advance()
    } else if line.hasPrefix("LPFILE "),
      let a = try? JSONDecoder().decode([String].self, from: Data(line.dropFirst(7).utf8)),
      a.count == 4, let f = pending.first
    {
      pending.removeFirst()
      let item = FileRow(
        name: a[0],
        size: ByteCountFormatter.string(fromByteCount: Int64(a[1]) ?? 0, countStyle: .file),
        id: f.id, source: f.source, url: a[2], identity: a[3])
      if let i = files.firstIndex(where: { $0.id == f.id }) {
        files[i] = item
      } else {
        files.insert(item, at: 0)
      }
      live.insert(f.id)
      failures[f.id] = nil
      save()
      if requested == f.id {
        copy(a[2])
        requested = ""
        input = ""
      }
      if pending.isEmpty {
        busy = false
        if copied != a[2] { advance() }
      } else {
        advance()
      }
    } else if line.hasPrefix("LPERR "), let f = pending.first {
      pending.removeFirst()
      let msg = String(line.dropFirst(6))
      failures[f.id] = msg
      if pending.isEmpty {
        busy = false
        status = .resolveFailure.appending(.backend(msg))
      } else {
        advance()
      }
    } else if !line.isEmpty && !line.contains("tg://") {
      last = String(line.prefix(220))
    }
  }
  func copy(_ s: String) {
    let b = NSPasteboard.general
    b.clearContents()
    b.setString(s, forType: .string)
    copied = s
    status = .copied
  }
  func send(_ s: String) {
    do { try pipe?.fileHandleForWriting.write(contentsOf: Data((s + "\n").utf8)) } catch {
      stop()
      status = .ended
    }
  }
  static func publicURL(_ data: Data) -> String? {
    let html = String(decoding: data, as: UTF8.self)
    guard
      let re = try? NSRegularExpression(
        pattern: #"<video\b[^>]*?\ssrc=["'](https://[^"']+)["']"#, options: .caseInsensitive)
    else { return nil }
    let matches = re.matches(in: html, range: NSRange(html.startIndex..., in: html))
    guard matches.count == 1, let span = Range(matches[0].range(at: 1), in: html) else {
      return nil
    }
    let url = String(html[span]).replacingOccurrences(of: "&amp;", with: "&")
    guard let host = URL(string: url)?.host,
      [".telesco.pe", ".telegram.org", ".t.me"].contains(where: { host.hasSuffix($0) })
    else { return nil }
    return url
  }
  func preview(_ s: String) {
    guard let u = URL(string: s),
      u.path.range(of: #"^/[a-zA-Z0-9_]+/[0-9]+$"#, options: .regularExpression) != nil,
      !u.path.hasPrefix("/c/"), !(u.query ?? "").contains("comment="),
      let page = URL(string: "https://t.me" + u.path + "?embed=1")
    else {
      status = .privateHint
      return
    }
    busy = true
    status = .previewLoading
    URLSession.shared.dataTask(
      with: URLRequest(url: page, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
    ) { data, response, error in
      DispatchQueue.main.async {
        self.busy = false
        if error != nil {
          self.status = .networkFailure
          return
        }
        guard let data = data, let url = Self.publicURL(data) else {
          self.status = .noPreview
          return
        }
        self.files.removeAll { $0.source == s && $0.identity.isEmpty }
        self.files.insert(
          FileRow(
            name: u.path + ".mp4", size: "Public preview", id: UUID().uuidString, source: s,
            url: url,
            identity: ""), at: 0)
        self.save()
        self.copy(url)
        if self.input.trimmingCharacters(in: .whitespacesAndNewlines) == s { self.input = "" }
      }
    }.resume()
  }
  func extract(_ proxy: String) {
    let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
      s.range(
        of:
          #"^https://(?:t\.me|telegram\.me)/(?:c/[0-9]+|[A-Za-z0-9_]+)/(?:[0-9]+/)?[0-9]+(?:\?[^\s#]*)?$"#,
        options: .regularExpression) != nil
    else {
      status = .invalidLink
      return
    }
    if !ready {
      preview(s)
      return
    }
    busy = true
    status = .resolving
    let f =
      files.first { $0.source == s && !$0.identity.isEmpty }
      ?? FileRow(name: s, size: "", id: UUID().uuidString, source: s, url: "", identity: "")
    requested = f.id
    pending = [f]
    if proc == nil {
      pending += files.filter { !$0.identity.isEmpty && $0.id != f.id }
      start(false, proxy)
    } else {
      advance()
    }
  }
}
@main struct LinkPort: App {
  @StateObject var r = Relay()
  @StateObject var remote = Remote()
  @State var docker = false
  @AppStorage("language") private var language: LanguageChoice = .system
  @State private var preferred = Locale.preferredLanguages
  @AppStorage("localOnly") var localOnly = false
  @AppStorage("proxy") var proxy = ""
  @State var settings = false
  @State var confirm = false
  var body: some Scene {
    Window("LinkPort", id: "main") {
      let l = InterfaceLanguage.resolve(language, preferred: preferred)
      VStack(spacing: 0) {
        HStack {
          Picker(l(.mode), selection: $docker) {
            Text(l(.local)).tag(false)
            Text("Docker").tag(true)
          }.labelsHidden().pickerStyle(.segmented).frame(width: 235)
          Spacer()
          Picker(l(.language), selection: $language) {
            Text(l(.system)).tag(LanguageChoice.system)
            Text(verbatim: "English").tag(LanguageChoice.english)
            Text(verbatim: "简体中文").tag(LanguageChoice.chinese)
          }.frame(width: 225)
        }.padding(.horizontal, 24).padding(.top, 15)
        if docker {
          DockerPanel(client: remote, l: l).padding(24)
        } else {
          VStack(alignment: .leading, spacing: 18) {
            HStack {
              Image(systemName: "link.circle.fill").font(.system(size: 38)).foregroundStyle(.teal)
              VStack(alignment: .leading) {
                Text("LinkPort").font(.title.bold())
                Text(l(.tagline)).foregroundStyle(.secondary)
              }
              Spacer()
              Toggle(l(.localOnly), isOn: $localOnly).toggleStyle(.switch).disabled(
                r.proc != nil || r.busy
              )
              .help(l(.stopFirst))
              Button {
                settings.toggle()
              } label: {
                Image(systemName: "gearshape")
              }
              .help(l(.proxy))
              .popover(isPresented: $settings) {
                VStack(alignment: .leading) {
                  Text(l(.proxyLabel))
                  TextField("socks5://127.0.0.1:7890", text: $proxy)
                  Text(l(.proxyHint)).foregroundStyle(.secondary)
                }.padding().frame(width: 310)
              }
              if r.proc != nil {
                Button(r.login ? l(.cancelLogin) : l(.stopRelay)) {
                  if r.login || r.live.isEmpty { r.stop() } else { confirm = true }
                }
              } else if r.ready {
                Button(l(.startRelay)) { r.resume(proxy) }.disabled(r.busy)
              } else {
                Button(l(.signIn)) { r.start(true, proxy) }.disabled(r.busy)
              }
            }
            HStack {
              Label(r.ready ? l(.authorized) : l(.unauthorized), systemImage: "person.crop.circle")
              Text(r.listening ? "● " + l(.running) : l(.stopped)).foregroundStyle(
                r.listening ? Color.teal : Color.secondary)
              Spacer()
              Link(
                l(.source),
                destination: URL(string: "https://github.com/M0Yi/LinkPort/tree/v1.3.0")!)
              Text(l(.tasks) + " " + String(r.files.count))
            }.font(.callout)
            if !r.saveError.isEmpty { Text(l(r.saveError)).foregroundStyle(.red) }
            if !r.login {
              HStack {
                TextField(l(.placeholder), text: $r.input).textFieldStyle(.plain).padding(
                  10
                )
                .background(.background, in: RoundedRectangle(cornerRadius: 9))
                Button(l(.paste)) { r.input = NSPasteboard.general.string(forType: .string) ?? "" }
                Button(l(.extract)) { r.extract(proxy) }.buttonStyle(.borderedProminent)
                  .keyboardShortcut(
                    .defaultAction
                  ).disabled(r.busy)
              }.controlSize(.large)
            }
            HStack {
              if r.busy || (r.login && !r.ask) { ProgressView().controlSize(.small) }
              Text(l(r.status)).textSelection(.enabled).lineLimit(3)
            }
            if r.ask {
              HStack {
                if r.prompt == "LPPHONE" {
                  TextField(l(.phone), text: $r.password)
                } else {
                  SecureField(r.prompt == "LPCODE" ? l(.code) : l(.password), text: $r.password)
                }
                Button(r.prompt == "LPPHONE" ? l(.sendCode) : l(.submit)) {
                  r.send(r.password)
                  r.password = ""
                  r.ask = false
                  r.status = .connecting
                }.keyboardShortcut(.defaultAction).disabled(r.password.isEmpty)
              }
            } else if r.login {
              Spacer()
            } else if r.files.isEmpty {
              VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc").font(.largeTitle).foregroundStyle(.teal)
                Text(l(.emptyTitle)).font(.headline)
                Text(l(.emptyHint)).foregroundStyle(.secondary)
              }.frame(maxWidth: .infinity, maxHeight: .infinity).background(
                .quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
            } else {
              TaskList(l: l, scope: l(.local), items: r.files, locked: r.busy, remove: r.remove) {
                f in
                Image(systemName: "film").foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 5) {
                  Text(f.name).bold().lineLimit(1)
                  Text(
                    (f.identity.isEmpty
                      ? l(.preview)
                      : (f.identity.split(separator: "-").last.flatMap { Int64($0) }.map {
                        l.size($0)
                      } ?? f.size)) + "  ·  "
                      + (r.failures[f.id].map { l(.backend($0)) }
                        ?? (f.identity.isEmpty || r.live.contains(f.id)
                          ? f.url : l(.waiting) + " · " + f.source))
                  ).lineLimit(1).font(.caption).foregroundStyle(.secondary).textSelection(
                    .enabled)
                }
                Spacer()
                Group {
                  if f.identity.isEmpty {
                    Button(l(.refreshPreview)) { r.preview(f.source) }
                    Button(l(.copy)) { r.copy(f.url) }
                  } else if r.live.contains(f.id) {
                    Button(r.copied == f.url ? l(.again) : l(.copy)) { r.copy(f.url) }
                  } else {
                    Button(l(.restore)) {
                      r.input = f.source
                      r.extract(proxy)
                    }.disabled(!r.ready)
                  }
                }
              }
            }
            Spacer(minLength: 0)
            Label(
              localOnly ? l(.localHint) : l(.lanHint),
              systemImage: localOnly ? "lock" : "network"
            ).foregroundStyle(.secondary).font(.callout)
          }.padding(24).frame(minWidth: 640, minHeight: 490).tint(.teal)
            .alert(l(.stopPrompt), isPresented: $confirm) {
              Button(l(.stop), role: .destructive) { r.stop() }
              Button(l(.cancel), role: .cancel) {}
            }
        }
      }.frame(minWidth: 790, minHeight: 595).tint(.teal)
        .environment(\.locale, l.locale)
        .onReceive(
          NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
        ) { _ in
          preferred = Locale.preferredLanguages
        }
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
        ) { _ in r.stop() }
    }.defaultSize(width: 860, height: 640)
  }
}
