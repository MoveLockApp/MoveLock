import Foundation

@main struct Tests {
  static func main() throws {
    precondition(
      Watch.matches("PHONE", "phone") && !Watch.matches("phone2", "phone")
        && !Watch.matches(nil, "phone"))
    precondition(Watch.names(" A，B, a , ,") == ["A", "B"])
    precondition(!Watch.away([]) && !Watch.away([(false, false)]))
    precondition(Watch.away([(true, true), (false, false)]))
    precondition(Watch.away([(true, true), (true, true)]))
    precondition(!Watch.away([(true, true), (true, false)]))
    for asleep in [false, true] {
      for locked in [false, true] {
        for learning in [false, true] {
          for unbound in [false, true] {
            let scan = Watch.needsScan(sleeping: asleep, blocked: locked,
                                       learning: learning, unbound: unbound)
            if asleep { precondition(!scan) }
            else if learning { precondition(scan) }
            else if locked { precondition(!scan) }
            else { precondition(scan == unbound) }
          }
        }
      }
    }
    var a = Sample()
    var b = Sample()
    var c = Sample()
    for i in 0...3 {
      a.record("1", shape: "x", second: i)
      c.record("2", shape: "x", second: i)
    }
    precondition(a.candidates(off: b, again: c).isEmpty)
    b.record("3", shape: nil, second: 1)
    precondition(a.candidates(off: b, again: c) == ["shape:x"])
    c.record("4", shape: "x", second: 4)
    precondition(a.candidates(off: b, again: c).isEmpty)
    precondition(a.candidates(off: b, again: a) == ["id:1"])
    b.record("1", shape: "x", second: 1)
    precondition(a.candidates(off: b, again: a).isEmpty)
    var probe = ProbeSchedule()
    precondition(probe.step(now: 0, connected: false, interval: 3) == .request)
    precondition(probe.step(now: 3, connected: false, interval: 3) == .waiting)
    precondition(probe.step(now: 12, connected: false, interval: 3) == .timeout)
    precondition(probe.step(now: 14, connected: false, interval: 3) == .idle)
    precondition(probe.step(now: 15, connected: false, interval: 3) == .request)
    precondition(probe.step(now: 16, connected: true, interval: 3) == .connected)
    precondition(probe.started == nil)
    probe = ProbeSchedule(timeout: 5)
    precondition(probe.remaining(at: 0) == nil)
    precondition(probe.step(now: 10, connected: false, interval: 3) == .request)
    precondition(probe.remaining(at: 10) == 5 && probe.remaining(at: 14.9) == 1)
    probe.timeout = 10
    precondition(probe.remaining(at: 15) == 5)
    probe.timeout = 5
    precondition(probe.step(now: 15, connected: false, interval: 3) == .timeout)
    precondition(probe.remaining(at: 15) == nil)
    precondition(probe.step(now: 18, connected: false, interval: 3) == .request)
    precondition(probe.step(now: 23, connected: true, interval: 3) == .connected)
    precondition(probe.remaining(at: 23) == nil)
    var guardState = Protection()
    func check(
      _ t: Double, _ k: Double, _ m: Double, away: Bool = true,
      allowed: Bool = true, fallback: Int = 0
    ) -> Protection.Reason? {
      guardState.evaluate(
        now: t, keyboard: k, mouse: m, idleLimit: 10, away: away,
        fallback: fallback, delay: 5, allowed: allowed)
    }
    precondition(check(10, 10, 9) == nil && guardState.countdown.phase == .idle)
    precondition(check(11, 11, 10) == nil && guardState.countdown.phase == .counting(5))
    precondition(check(16, 0, 15) == nil && guardState.countdown.phase == .idle)
    precondition(check(26, 10, 25) == nil && check(31, 15, 0) == nil)
    precondition(check(41, 25, 10) == nil && check(46, 30, 15, away: false) == nil)
    precondition(check(48, 32, 17) == nil && check(53, 37, 22) == .phone)
    precondition(check(54, 38, 23) == nil)
    precondition(check(55, 39, 24, allowed: false) == nil && guardState.countdown.phase == .idle)
    precondition(check(300, 300, 300, away: false) == nil && guardState.countdown.phase == .idle)
    precondition(check(301, 301, 301, away: false, fallback: 300) == nil)
    precondition(check(306, 306, 306, away: false, fallback: 300) == .fallback)
    probe = ProbeSchedule(timeout: 8)
    precondition(probe.step(now: 0, connected: false, interval: 5) == .request)
    precondition(check(307, 0, 0) == nil && probe.remaining(at: 7) == 1)
    precondition(probe.step(now: 8, connected: false, interval: 5) == .timeout)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appendingPathComponent("history.json")
    let t = Date(timeIntervalSince1970: 1_700_000_000)
    let log = ProtectionHistory(file: file, now: t)
    log.observe(.lock, now: t)
    precondition(log.events.isEmpty)
    let id = log.begin(.lock, trigger: .phone, idle: 12, now: t)
    log.observe(.display, now: t)
    precondition(log.events.first?.outcome == .pending)
    log.observe(.lock, now: t.addingTimeInterval(1))
    log.observe(.lock, now: t.addingTimeInterval(2))
    log.fail(id, "late", now: t.addingTimeInterval(2))
    precondition(log.events.count == 1 && log.events[0].observed == t.addingTimeInterval(1))
    log.begin(.simulate, trigger: .idle, idle: 300, now: t)
    precondition(log.events[0].outcome == .simulated)
    log.begin(.display, trigger: .phone, idle: 30, now: t)
    log.observe(.display, now: t.addingTimeInterval(21))
    log.expire(now: t.addingTimeInterval(21))
    precondition(log.events[0].outcome == .uncertain)
    let bad = log.begin(.sleep, trigger: .phone, idle: 30, now: t)
    log.fail(bad, "failed", now: t)
    log.observe(.sleep, now: t)
    precondition(log.events[0].outcome == .failed)
    log.begin(.lock, trigger: .manual, idle: nil, now: t)
    let loaded = ProtectionHistory(file: file, now: t)
    precondition(!loaded.storageError && loaded.events.count == 5)
    precondition(loaded.events[0].outcome == .uncertain)
    precondition(loaded.events.filter { $0.outcome == .confirmed }.count == 1)
    loaded.expire(now: t.addingTimeInterval(31 * 86400))
    precondition(loaded.events.isEmpty)
    loaded.begin(.simulate, trigger: .idle, idle: 300)
    loaded.clear()
    precondition(ProtectionHistory(file: file).events.isEmpty)
    try Data("invalid".utf8).write(to: file)
    let corrupt = ProtectionHistory(file: file)
    precondition(corrupt.storageError)
    corrupt.begin(.lock, trigger: .manual, idle: nil)
    let bytes = try Data(contentsOf: file)
    precondition(bytes == Data("invalid".utf8))
    print("Detection and history tests passed")
  }
}
