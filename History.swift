import Foundation

struct ProtectionEvent: Codable {
  enum Trigger: String, Codable {
    case phone = "手机失联"
    case idle = "长时间空闲"
    case manual = "手动"
  }
  enum Outcome: String, Codable {
    case pending = "等待确认"
    case confirmed = "已生效"
    case uncertain = "未确认"
    case failed = "失败"
    case simulated = "模拟"
  }
  let id: UUID
  let requested: Date
  let action: Action
  let trigger: Trigger
  let idleSeconds: Int?
  var outcome: Outcome
  var observed: Date?
  var error: String?
}

final class ProtectionHistory {
  typealias Event = ProtectionEvent
  private(set) var events = [Event]()
  private(set) var storageError = false
  private var unreadable = false
  var changed: (() -> Void)?
  let file: URL
  static let window: TimeInterval = 20
  init(
    file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("MoveLock/history.json"), now: Date = Date()
  ) {
    self.file = file
    if FileManager.default.fileExists(atPath: file.path) {
      do {
        events = try JSONDecoder().decode([Event].self, from: Data(contentsOf: file))
        for i in events.indices where events[i].outcome == .pending {
          events[i].outcome = .uncertain
        }
        save(now)
      } catch {
        storageError = true
        unreadable = true
      }
    }
  }
  private func save(_ now: Date) {
    events = Array(events.filter { now.timeIntervalSince($0.requested) < 30 * 86400 }.prefix(500))
    defer { changed?() }
    guard !unreadable else { return }
    do {
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(),
        withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      try JSONEncoder().encode(events).write(to: file, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
      storageError = false
    } catch { storageError = true }
  }
  func clear() {
    events.removeAll()
    unreadable = false
    save(Date())
  }
  @discardableResult
  func begin(_ action: Action, trigger: Event.Trigger, idle: Int?, now: Date = Date()) -> UUID {
    let id = UUID()
    events.insert(
      Event(
        id: id, requested: now, action: action, trigger: trigger, idleSeconds: idle,
        outcome: action == .simulate ? .simulated : .pending), at: 0)
    save(now)
    return id
  }
  func observe(_ action: Action, now: Date = Date()) {
    guard let i = events.firstIndex(where: { $0.action == action && $0.outcome == .pending }),
      (0...Self.window).contains(now.timeIntervalSince(events[i].requested))
    else { return }
    events[i].outcome = .confirmed
    events[i].observed = now
    save(now)
  }
  func fail(_ id: UUID, _ message: String, now: Date = Date()) {
    guard let i = events.firstIndex(where: { $0.id == id && $0.outcome == .pending }) else {
      return
    }
    events[i].outcome = .failed
    events[i].error = message
    save(now)
  }
  func expire(now: Date = Date()) {
    var dirty = false
    for i in events.indices
    where events[i].outcome == .pending && now.timeIntervalSince(events[i].requested) > Self.window
    {
      events[i].outcome = .uncertain
      dirty = true
    }
    if dirty || events.last.map({ now.timeIntervalSince($0.requested) >= 30 * 86400 }) == true {
      save(now)
    }
  }
}
