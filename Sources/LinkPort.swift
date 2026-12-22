import CoreImage
// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

struct FileRow: Identifiable, Codable {
  let name, size, id, source, url, identity: String
}
class Relay: ObservableObject {
  @Published var input = ""
  @Published var status = "公开视频可直接提取，无需登录。"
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
  @Published var saveError = ""
  var pending = [FileRow]()
  var requested = ""
  init(
    folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/LinkPort")
  ) {
    storage = folder.appendingPathComponent("Tasks.json")
    if FileManager.default.fileExists(atPath: storage.path) {
      do { files = try JSONDecoder().decode([FileRow].self, from: Data(contentsOf: storage)) } catch
      { saveError = "无法读取任务，已暂停写入以保留原记录" }
    }
    if ready { status = "已保留账号授权，启动服务可恢复任务。" }
  }
  func save() {
    guard saveError.isEmpty else { return }
    do {
      try FileManager.default.createDirectory(
        at: storage.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      try JSONEncoder().encode(files).write(to: storage, options: .atomic)
    } catch { saveError = "任务保存失败：" + error.localizedDescription }
  }
  func remove(_ f: FileRow) {
    if live.contains(f.id) { send(f.id) }
    live.remove(f.id)
    files.removeAll { $0.id == f.id }
    save()
  }
  func resume(_ proxy: String) {
    pending = files.filter { !$0.identity.isEmpty }
    busy = true
    start(false, proxy)
  }
  func advance() {
    guard let f = pending.first else {
      busy = false
      status = failures.isEmpty ? "服务运行中 · 已恢复 " + String(live.count) + " 项" : "部分任务未恢复，请查看任务提示"
      return
    }
    status = "正在恢复 " + f.name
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
    status = "服务已停止，账号和任务已保留。"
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
    status = auth ? "正在连接 Telegram…" : "正在读取消息…"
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
            self.status = "登录成功"
            self.resume(proxy)
          } else if self.last.contains("not authorized")
            || self.last.contains("AUTH_KEY_UNREGISTERED")
          {
            self.ready = false
            UserDefaults.standard.set(false, forKey: "logged")
            self.status = "授权已失效，请重新授权，任务已保留。"
          } else {
            self.status = "连接结束，任务已保留。 " + self.last
          }
        }
      }
    } catch {
      stop()
      status = error.localizedDescription
    }
  }
  func read(_ line: String) {
    if ["LPPHONE", "LPCODE", "LPPASS"].contains(line) {
      ask = true
      prompt = line
      status =
        line == "LPPHONE"
        ? "请输入含国家区号的手机号，提交后 Telegram 会发送验证码"
        : (line == "LPCODE" ? "请输入 Telegram 发给你的验证码" : "请输入两步验证密码")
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
        status = "解析失败。" + msg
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
    status = "地址已复制，可粘贴到下载器"
  }
  func send(_ s: String) {
    do { try pipe?.fileHandleForWriting.write(contentsOf: Data((s + "\n").utf8)) } catch {
      stop()
      status = error.localizedDescription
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
      status = "私密或话题消息需要验证码授权，无需扫码。"
      return
    }
    busy = true
    status = "正在读取 Telegram 公开预览…"
    URLSession.shared.dataTask(
      with: URLRequest(url: page, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
    ) { data, response, error in
      DispatchQueue.main.async {
        self.busy = false
        if let error = error {
          self.status = "无法访问 t.me，请检查系统网络。" + error.localizedDescription
          return
        }
        guard let data = data, let url = Self.publicURL(data) else {
          self.status = "未找到单个公开视频地址。可用验证码授权后重试。"
          return
        }
        self.files.removeAll { $0.source == s && $0.identity.isEmpty }
        self.files.insert(
          FileRow(
            name: u.path + ".mp4", size: "公开预览", id: UUID().uuidString, source: s, url: url,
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
      status = "请从视频消息复制链接，例如 https://t.me/channel/123"
      return
    }
    if !ready {
      preview(s)
      return
    }
    busy = true
    status = "正在解析媒体…"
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
  @AppStorage("localOnly") var localOnly = false
  @AppStorage("proxy") var proxy = ""
  @State var deleting: FileRow?
  @State var settings = false
  @State var confirm = false
  var body: some Scene {
    Window("LinkPort", id: "main") {
      VStack(spacing: 0) {
        Picker("工作模式", selection: $docker) {
          Text("本机").tag(false)
          Text("Docker").tag(true)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 235).padding(.top, 15)
        if docker {
          DockerPanel(client: remote).padding(24)
        } else {
          VStack(alignment: .leading, spacing: 18) {
            HStack {
              Image(systemName: "link.circle.fill").font(.system(size: 38)).foregroundStyle(.teal)
              VStack(alignment: .leading) {
                Text("LinkPort").font(.title.bold())
                Text("Telegram 媒体链接提取").foregroundStyle(.secondary)
              }
              Spacer()
              Toggle("仅本机", isOn: $localOnly).toggleStyle(.switch).disabled(r.proc != nil || r.busy)
                .help("切换前请先停止中转服务")
              Button {
                settings.toggle()
              } label: {
                Image(systemName: "gearshape")
              }
              .popover(isPresented: $settings) {
                VStack(alignment: .leading) {
                  Text("授权及中转代理（公开预览使用系统网络）")
                  TextField("socks5://127.0.0.1:7890", text: $proxy)
                  Text("下次连接生效，请勿在此保存密码。").foregroundStyle(.secondary)
                }.padding().frame(width: 310)
              }
              if r.proc != nil {
                Button(r.login ? "取消登录" : "停止服务") {
                  if r.login || r.live.isEmpty { r.stop() } else { confirm = true }
                }
              } else if r.ready {
                Button("启动服务") { r.resume(proxy) }.disabled(r.busy)
              } else {
                Button("验证码授权") { r.start(true, proxy) }.disabled(r.busy)
              }
            }
            HStack {
              Label(r.ready ? "已授权" : "未授权", systemImage: "person.crop.circle")
              Text(r.listening ? "● 服务运行中" : "服务未启动").foregroundStyle(
                r.listening ? Color.teal : Color.secondary)
              Spacer()
              Link(
                "源代码 · AGPLv3",
                destination: URL(string: "https://github.com/M0Yi/LinkPort/tree/v1.2.0")!)
              Text("任务 " + String(r.files.count))
            }.font(.callout)
            if !r.saveError.isEmpty { Text(r.saveError).foregroundStyle(.red) }
            if !r.login {
              HStack {
                TextField("https://t.me/频道名/消息编号", text: $r.input).textFieldStyle(.plain).padding(
                  10
                )
                .background(.background, in: RoundedRectangle(cornerRadius: 9))
                Button("粘贴") { r.input = NSPasteboard.general.string(forType: .string) ?? "" }
                Button("提取并复制") { r.extract(proxy) }.buttonStyle(.borderedProminent)
                  .keyboardShortcut(
                    .defaultAction
                  ).disabled(r.busy)
              }.controlSize(.large)
            }
            HStack {
              if r.busy || (r.login && !r.ask) { ProgressView().controlSize(.small) }
              Text(r.status).textSelection(.enabled).lineLimit(3)
            }
            if r.ask {
              HStack {
                if r.prompt == "LPPHONE" {
                  TextField("+86 138…", text: $r.password)
                } else {
                  SecureField(r.prompt == "LPCODE" ? "验证码" : "两步验证密码", text: $r.password)
                }
                Button(r.prompt == "LPPHONE" ? "获取验证码" : "提交") {
                  r.send(r.password)
                  r.password = ""
                  r.ask = false
                  r.status = "正在连接 Telegram…"
                }.keyboardShortcut(.defaultAction).disabled(r.password.isEmpty)
              }
            } else if r.login {
              Spacer()
            } else if r.files.isEmpty {
              VStack(spacing: 12) {
                Image(systemName: "arrow.down.doc").font(.largeTitle).foregroundStyle(.teal)
                Text("从 Telegram 复制视频消息链接").font(.headline)
                Text("粘贴到上方，提取后即可在下载器中新建任务。").foregroundStyle(.secondary)
              }.frame(maxWidth: .infinity, maxHeight: .infinity).background(
                .quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
            } else {
              ScrollView {
                LazyVStack {
                  ForEach(r.files) { f in
                    HStack {
                      Image(systemName: "film").foregroundStyle(.teal)
                      VStack(alignment: .leading, spacing: 5) {
                        Text(f.name).bold().lineLimit(1)
                        Text(
                          f.size + "  ·  "
                            + (r.failures[f.id]
                              ?? (f.identity.isEmpty || r.live.contains(f.id)
                                ? f.url : "等待恢复 · " + f.source))
                        ).lineLimit(1).font(.caption).foregroundStyle(.secondary).textSelection(
                          .enabled)
                      }
                      Spacer()
                      Group {
                        if f.identity.isEmpty {
                          Button("刷新预览") { r.preview(f.source) }
                          Button("复制地址") { r.copy(f.url) }
                        } else if r.live.contains(f.id) {
                          Button(r.copied == f.url ? "再次复制" : "复制地址") { r.copy(f.url) }
                        } else {
                          Button("恢复") {
                            r.input = f.source
                            r.extract(proxy)
                          }.disabled(!r.ready)
                        }
                        Button {
                          deleting = f
                        } label: {
                          Image(systemName: "trash")
                        }.help("移除任务")
                      }.disabled(r.busy)
                    }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 10))
                  }
                }
              }
            }
            Spacer(minLength: 0)
            Label(
              localOnly ? "仅本机中转 · 下载期间请保持应用运行" : "局域网中转 · 同一子网内持有链接的设备可下载，请保持应用运行",
              systemImage: localOnly ? "lock" : "network"
            ).foregroundStyle(.secondary).font(.callout)
          }.padding(24).frame(minWidth: 640, minHeight: 490).tint(.teal)
            .alert("停止中转会暂停下载，账号和任务会保留。", isPresented: $confirm) {
              Button("停止", role: .destructive) { r.stop() }
              Button("取消", role: .cancel) {}
            }
            .alert(
              "移除后该任务的中转地址将失效",
              isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
              presenting: deleting
            ) { f in
              Button("移除", role: .destructive) { r.remove(f) }
              Button("取消", role: .cancel) {}
            }
        }
      }.frame(minWidth: 720, minHeight: 560).tint(.teal)
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
        ) { _ in r.stop() }
    }.defaultSize(width: 770, height: 595)
  }
}
