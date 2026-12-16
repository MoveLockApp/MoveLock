import Foundation

enum Watch {
  static func needsScan(sleeping: Bool, blocked: Bool, learning: Bool, unbound: Bool) -> Bool {
    !sleeping && (learning || (!blocked && unbound))
  }


  static func names(_ input: String) -> [String] {
    var keys = Set<String>()
    return input.components(separatedBy: CharacterSet(charactersIn: ",，"))
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty && keys.insert($0.lowercased()).inserted }
  }

  static func away(_ states: [(seen: Bool, lost: Bool)]) -> Bool {
    let active = states.filter { $0.seen }
    return !active.isEmpty && active.allSatisfy { $0.lost }
  }

  static func matches(_ name: String?, _ target: String) -> Bool {
    !target.isEmpty && name?.lowercased() == target.lowercased()
  }
}

struct Sample {
  var ids: [String: Set<String>] = [:]
  var times: [String: Set<Int>] = [:]
  mutating func record(_ id: String, shape: String?, second: Int) {
    var keys = ["id:" + id]
    if let shape { keys.append("shape:" + shape) }
    for key in keys {
      ids[key, default: []].insert(id)
      times[key, default: []].insert(second)
    }
  }
  func candidates(off: Sample, again: Sample) -> [String] {
    guard !off.ids.isEmpty else { return [] }
    let hits = ids.keys.filter { key in
      ids[key]?.count == 1 && again.ids[key]?.count == 1 && off.ids[key] == nil
        && times[key]!.count >= 3 && (again.times[key]?.count ?? 0) >= 3
    }
    let stable = hits.filter { $0.hasPrefix("id:") }
    return stable.isEmpty ? hits : stable
  }
}

struct ProbeSchedule {
  static let defaultTimeout = 12.0
  var timeout = defaultTimeout
  func remaining(at now: Double) -> Int? {
    guard let started else { return nil }
    return Int(max(0, started + timeout - now).rounded(.up))
  }
  var next: Double = 0
  var started: Double?
  enum Step { case connected, waiting, request, timeout, idle }
  mutating func step(now: Double, connected: Bool, interval: Double) -> Step {
    if connected {
      started = nil
      next = now + interval
      return .connected
    }
    if let remaining = remaining(at: now) {
      guard remaining == 0 else { return .waiting }
      self.started = nil
      next = now + interval
      return .timeout
    }
    guard now >= next else { return .idle }
    started = now
    return .request
  }
}

struct LockCountdown {
  enum Phase: Equatable {
    case idle
    case counting(Int)
    case finished
  }
  private(set) var start: Double?
  private(set) var phase = Phase.idle

  mutating func update(now: Double, duration: Int, eligible: Bool, inputAge: Double) {
    guard eligible, inputAge >= now - (start ?? now) else {
      self = LockCountdown()
      return
    }
    if start == nil { start = now }
    let remaining = (start ?? now) + Double(duration) - now
    phase = remaining > 0 ? .counting(Int(remaining.rounded(.up))) : .finished
  }
}

enum Action: String, Codable, CaseIterable {
  case lock = "锁定屏幕"
  case display = "关闭显示器"
  case sleep = "整机睡眠"
  case simulate = "仅模拟"
}

struct Protection {
  enum Reason { case phone, fallback }
  var countdown = LockCountdown()
  var reason: Reason?
  var fired = false

  mutating func evaluate(
    now: Double, keyboard: Double, mouse: Double, idleLimit: Int,
    away: Bool, fallback: Int, delay: Int, allowed: Bool
  ) -> Reason? {
    let idle = min(keyboard, mouse)
    let input = now - idle
    let next: Reason? =
      away && idle >= Double(idleLimit)
      ? .phone : (fallback > 0 && idle >= Double(fallback) ? .fallback : nil)
    if !allowed || next == nil || (countdown.start.map { input > $0 } ?? false) {
      self = Protection()
      return nil
    }
    if fired { return nil }
    if reason != next {
      countdown = LockCountdown()
      reason = next
    }
    countdown.update(now: now, duration: delay, eligible: true, inputAge: idle)
    if countdown.phase == .finished {
      fired = true
      return reason
    }
    return nil
  }
}

// Keep stored action and history identifiers independent of the display language.
func tr(_ key: String, _ values: Any...) -> String {
  let format = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
  guard !values.isEmpty else { return format }
  return String(format: format, arguments: values.map { String(describing: $0) as NSString })
}
