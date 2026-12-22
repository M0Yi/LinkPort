// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

enum LanguageChoice: String {
  case system, english, chinese
}

enum InterfaceLanguage {
  case english, chinese

  static func resolve(_ choice: LanguageChoice, preferred: [String]) -> Self {
    switch choice {
    case .english: return .english
    case .chinese: return .chinese
    case .system:
      let primary = preferred.first?.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" })
        .first
      return primary == "zh" ? .chinese : .english
    }
  }

  var locale: Locale { Locale(identifier: self == .chinese ? "zh-Hans" : "en") }

  func callAsFunction(_ message: Message) -> String {
    self == .chinese ? message.chinese : message.english
  }

  func size(_ bytes: Int64) -> String {
    bytes.formatted(.byteCount(style: .file).locale(locale))
  }

  func removalTitle(_ scope: String, count: Int, clear: Bool) -> String {
    if self == .chinese { return "\(clear ? "清空" : "删除")\(scope)的 \(count) 项任务？" }
    let noun = count == 1 ? "task" : "tasks"
    return "\(clear ? "Clear all" : "Delete") \(count) \(noun) from \(scope)?"
  }
}

// Store both variants so existing progress and errors can be redisplayed without restarting the relay.
struct Message {
  let english, chinese: String
  init(_ english: String, _ chinese: String) {
    self.english = english
    self.chinese = chinese
  }
  var isEmpty: Bool { english.isEmpty }
  func appending(_ detail: Message) -> Message {
    if detail.isEmpty { return self }
    return Message(english + " " + detail.english, chinese + detail.chinese)
  }

  static let empty = Message("", "")
  static let system = Message("Follow System", "跟随系统")
  static let language = Message("Language", "语言")
  static let mode = Message("Mode", "工作模式")
  static let local = Message("This Mac", "本机")
  static let tagline = Message("Telegram media links", "Telegram 媒体链接提取")
  static let localOnly = Message("This Mac only", "仅本机")
  static let stopFirst = Message("Stop the relay before changing network access.", "切换前请先停止中转服务")
  static let proxy = Message("Proxy settings", "代理设置")
  static let proxyLabel = Message(
    "Proxy for sign-in and relay traffic. Public previews use the system network.",
    "授权及中转代理（公开预览使用系统网络）")
  static let proxyHint = Message(
    "Applies on the next connection. Leave passwords out of this field.", "下次连接生效，请勿在此保存密码。")
  static let cancelLogin = Message("Cancel Sign-In", "取消登录")
  static let stopRelay = Message("Stop Relay", "停止中转")
  static let startRelay = Message("Start Relay", "启动中转")
  static let signIn = Message("Sign In with Code", "验证码授权")
  static let authorized = Message("Signed in", "已授权")
  static let unauthorized = Message("Signed out", "未授权")
  static let running = Message("Relay running", "中转运行中")
  static let stopped = Message("Relay stopped", "中转未启动")
  static let source = Message("Source · AGPLv3", "源代码 · AGPLv3")
  static let tasks = Message("Tasks", "任务")
  static let placeholder = Message("https://t.me/channel/messageID", "https://t.me/频道名/消息编号")
  static let paste = Message("Paste", "粘贴")
  static let extract = Message("Get Link & Copy", "提取并复制")
  static let phone = Message("Phone number with country code", "含国家区号的手机号")
  static let code = Message("Telegram verification code", "Telegram 验证码")
  static let password = Message("Telegram two-step verification password", "Telegram 两步验证密码")
  static let submit = Message("Submit", "提交")
  static let sendCode = Message("Get Code", "获取验证码")
  static let emptyTitle = Message("Copy a video message link in Telegram", "从 Telegram 复制视频消息链接")
  static let emptyHint = Message(
    "Paste it above, then use the copied URL in your download manager.", "粘贴到上方，提取后即可在下载器中新建任务。")
  static let waiting = Message("Waiting to restore", "等待恢复")
  static let refreshPreview = Message("Refresh Preview", "刷新预览")
  static let copy = Message("Copy URL", "复制地址")
  static let again = Message("Copy Again", "再次复制")
  static let restore = Message("Restore", "恢复")
  static let localHint = Message(
    "Local relay only. Keep LinkPort open during downloads.", "仅本机中转 · 下载期间请保持应用运行")
  static let lanHint = Message(
    "Keep LinkPort open. Anyone on this subnet with the link can download the file.",
    "局域网中转 · 同一子网内持有链接的设备可下载，请保持应用运行")
  static let stopPrompt = Message(
    "Stop the relay? Downloads will pause. Your sign-in and tasks will be kept.",
    "停止中转会暂停下载，账号和任务会保留。")
  static let stop = Message("Stop", "停止")
  static let cancel = Message("Cancel", "取消")
  static let previewHint = Message(
    "Get a public video preview without signing in.", "公开视频可直接提取，无需登录。")
  static let readFailure = Message(
    "Could not read saved tasks. Saving is paused to protect your data.", "无法读取任务，已暂停写入以保留原记录")
  static let session = Message(
    "You're signed in. Start the relay to restore your tasks.", "已保留账号授权，启动服务可恢复任务。")
  static let saveFailure = Message(
    "Could not save tasks. Check storage space and permissions.", "任务保存失败，请检查存储空间和权限。")
  static let removeFailure = Message(
    "No tasks were deleted. Check storage permissions and try again.", "任务未删除，请检查存储权限后重试。")
  static let removeStopped = Message("Records deleted. The relay disconnected.", "已删除记录，中转连接已断开。")
  static let restorePartial = Message(
    "Some tasks could not be restored. Check each task for details.", "部分任务未恢复，请查看任务提示")
  static let stopDone = Message(
    "Relay stopped. Your sign-in and tasks are saved.", "服务已停止，账号和任务已保留。")
  static let connecting = Message("Connecting to Telegram…", "正在连接 Telegram…")
  static let reading = Message("Reading message…", "正在读取消息…")
  static let signedIn = Message("Signed in successfully.", "登录成功")
  static let expired = Message(
    "Session expired. Sign in again to restore your saved tasks.", "授权已失效，请重新授权，任务已保留。")
  static let ended = Message("Connection closed. Your tasks are saved.", "连接结束，任务已保留。")
  static let launchFailure = Message(
    "Could not start the relay. Check the app and its storage permissions.", "无法启动引擎，请检查应用和存储权限。")
  static let phoneHint = Message(
    "Enter your phone number with country code to receive a Telegram code.",
    "请输入含国家区号的手机号，提交后 Telegram 会发送验证码")
  static let codeHint = Message(
    "Enter the verification code from Telegram.", "请输入 Telegram 发给你的验证码")
  static let passwordHint = Message(
    "Enter your Telegram two-step verification password.", "请输入两步验证密码")
  static let resolveFailure = Message("Could not get a download link.", "解析失败。")
  static let copied = Message("URL copied. Paste it into your download manager.", "地址已复制，可粘贴到下载器")
  static let privateHint = Message(
    "Sign in with a code for private or topic messages. No QR scan needed.", "私密或话题消息需要验证码授权，无需扫码。")
  static let previewLoading = Message(
    "Loading a public preview from Telegram…", "正在读取 Telegram 公开预览…")
  static let networkFailure = Message(
    "Could not reach t.me. Check your network connection.", "无法访问 t.me，请检查系统网络。")
  static let noPreview = Message(
    "No single public video found. Sign in with a code and try again.", "未找到单个公开视频地址。可用验证码授权后重试。")
  static let preview = Message("Public preview", "公开预览")
  static let invalidLink = Message(
    "Paste a Telegram message link such as https://t.me/telegram/193.",
    "请粘贴 Telegram 消息链接，例如 https://t.me/telegram/193")
  static let resolving = Message("Getting the media link…", "正在解析媒体…")
  static let badPair = Message(
    "Enter a hostname or IPv4 address and the full pairing code.", "请填写主机名或 IPv4 地址，以及容器生成的完整配对码。")
  static let disconnected = Message(
    "Disconnected. The container is still running.", "已断开控制连接，容器状态未改变。")
  static let remoteCopied = Message("Container download URL copied.", "已复制容器下载地址")
  static let pairExpired = Message(
    "Invalid pairing code. Get a new code from the container.", "配对码已失效，请重新获取。")
  static let retry = Message(
    "Could not complete the action. Refresh and try again.", "操作未完成，请刷新后重试。")
  static let connectFailure = Message(
    "Connection failed. Check the host, pairing code and port 18788.", "连接失败，请核对主机、配对码和 18788 端口。")
  static let dockerTitle = Message("Docker Relay", "Docker 中转")
  static let guide = Message("Setup Guide", "部署指南")
  static let disconnect = Message("Disconnect", "断开连接")
  static let refresh = Message("Refresh", "刷新")
  static let available = Message("Ready to download", "可下载")
  static let resolveAgain = Message("Refresh Link", "重新解析")
  static let pairTitle = Message("Connect to LinkPort on a NAS or server", "连接 NAS 或服务器上的 LinkPort")
  static let host = Message("Hostname or IPv4 address without a port", "容器主机名或 IPv4 地址，不含端口")
  static let pairCode = Message("Pairing code (LP1:…)", "配对码 LP1:…")
  static let pairHint = Message(
    "Run this in the deployment directory. Keep the pairing code private.", "在部署目录执行以下命令获取配对码。请勿分享。"
  )
  static let connect = Message("Connect", "连接容器")
  static let tls = Message(
    "This connection uses TLS. The pairing code is kept only for this session.",
    "管理连接使用 TLS，配对码仅在本次会话中使用。")
  static let remoteHint = Message(
    "Quitting LinkPort leaves Docker running. Share links only on trusted networks.",
    "退出 Mac 客户端不影响容器。请仅在可信网络分享下载链接。")
  static let remoteStop = Message(
    "Stop the Docker relay? Downloads will stop. Your sign-in and tasks will be kept.",
    "停止容器中转会中断下载，保留账号与任务。")
  static let all = Message("Select All", "全选")
  static let none = Message("Deselect All", "取消全选")
  static let deselect = Message("Deselect", "取消选择")
  static let removeSelected = Message("Delete Selected", "删除所选")
  static let clear = Message("Clear All", "清空全部")
  static let selectRow = Message("Select task", "选择任务")
  static let removeRow = Message("Delete this task", "删除此任务")
  static let delete = Message("Delete", "删除")
  static let warning = Message(
    "This permanently removes task records and revokes relay URLs. Downloads may be interrupted. Saved files, Telegram messages and sign-in details are kept.",
    "任务记录无法恢复，相关中转链接将失效，可能影响正在进行的下载。不会删除下载器中的文件、Telegram 原消息或登录信息。")

  // Docker 1.2 and the bundled engine can send quoted or wrapped error messages.
  private static let legacy = [
    Message("Sign in to Telegram on your Mac.", "请在 Mac 上授权 Telegram"),
    Message("Relay stopped.", "中转未启动"),
    Message(
      "Could not save tasks. Check the volume permissions and free space.", "无法保存任务，请检查数据卷权限和空间"),
    Message("Relay stopped. Your sign-in and tasks are saved.", "中转已停止，账号和任务已保留"),
    Message("Could not initialize the relay engine.", "无法初始化引擎"),
    Message("Could not start the relay engine.", "无法启动引擎"),
    Message("Connecting to Telegram…", "正在连接 Telegram…"),
    Message("Session expired. Sign in again.", "授权已失效，请重新授权"),
    Message(
      "Sign-in failed. Check the code, password and network, then try again.",
      "授权失败，请检查验证码、密码及网络后重试"),
    Message("Disconnected. Check your network and restart the relay.", "连接中断，请检查网络后重新启动中转"),
    Message("The operation timed out. Reconnect to try again.", "操作超时，请重新连接"),
    Message("Engine connection closed.", "引擎连接已关闭"),
    Message("Waiting for Telegram sign-in.", "等待 Telegram 授权"),
    Message("Relay started.", "中转已启动"),
    Message("Unexpected response from the relay engine.", "引擎响应异常"),
    Message("Link ready.", "解析完成"),
    Message("The media is unavailable or the file has changed.", "无法访问媒体或文件已变化"),
    Message("Invalid input format.", "输入格式错误"),
    Message("Verifying…", "正在验证…"),
    Message("The relay is busy. Wait for the current action to finish.", "引擎正在处理其他操作"),
    Message(
      "Start the relay and enter a valid Telegram message link.", "请先启动中转并输入有效的 Telegram 消息链接"),
    Message("Task removed.", "任务已移除"),
    Message("This action is unavailable. Refresh and try again.", "当前状态不支持此操作，请刷新"),
    Message(
      "No private IPv4 address found. Connect to Wi-Fi or Ethernet, or select This Mac only.",
      "未找到可用的局域网 IPv4 地址，请连接 Wi-Fi、以太网或切换为仅本机"),
    Message("Invalid task format.", "任务格式错误"),
    Message("Unsupported file type.", "不支持此文件类型"),
    Message(
      "The original file changed. Delete the old task and get a new link instead of resuming.",
      "原消息文件已变更，请勿续传。请移除旧任务后重新提取"),
  ]

  static func backend(_ raw: String) -> Message {
    if let match = legacy.first(where: { raw.contains($0.chinese) }) { return match }
    let prefix = "正在解析，剩余 "
    if raw.hasPrefix(prefix), raw.hasSuffix(" 项"),
      let n = Int(raw.dropFirst(prefix.count).dropLast(2))
    {
      return Message("Resolving media · \(n) remaining", raw)
    }
    let lower = raw.lowercased()
    if lower.contains("phone_code_invalid") {
      return Message("Invalid verification code.", "验证码错误。")
    }
    if lower.contains("phone_code_expired") {
      return Message("Verification code expired.", "验证码已过期。")
    }
    if lower.contains("password_hash_invalid") {
      return Message("Incorrect password.", "两步验证密码错误。")
    }
    if lower.contains("address already in use") {
      return Message("The relay port is in use.", "中转端口已被占用。")
    }
    if lower.contains("not authorized") { return .expired }
    if ["no media", "message is not a media", "document is empty"].contains(where: lower.contains) {
      return Message("No media found in this message.", "这条消息中没有可用的媒体。")
    }
    return Message(raw, raw)
  }
}
