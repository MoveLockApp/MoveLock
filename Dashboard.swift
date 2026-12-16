import Cocoa
import IOBluetooth
import os

private let mint = NSColor(srgbRed: 0.29, green: 0.95, blue: 0.82, alpha: 1)
private let sky = NSColor(srgbRed: 0.51, green: 0.79, blue: 1, alpha: 1)
private let muted = NSColor(srgbRed: 0.68, green: 0.74, blue: 0.86, alpha: 1)
private let logo = NSImage(
  contentsOf: Bundle.main.url(forResource: "DashboardLogo", withExtension: "png")!)!

final class Backdrop: NSView {
  var ratio: CGFloat = 0
  var tint = mint
  override func draw(_ dirtyRect: NSRect) {
    func box(_ rect: NSRect, _ radius: CGFloat, _ color: NSColor) {
      color.setFill()
      NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
    NSGradient(
      starting: NSColor(srgbRed: 0.045, green: 0.066, blue: 0.13, alpha: 1),
      ending: NSColor(srgbRed: 0.08, green: 0.105, blue: 0.22, alpha: 1))?.draw(
        in: bounds, angle: 80)
    let banner = NSBezierPath(
      roundedRect: NSRect(x: 22, y: 430, width: 476, height: 136), xRadius: 21, yRadius: 21)
    NSGraphicsContext.saveGraphicsState()
    banner.addClip()
    NSGradient(colors: [
      NSColor(srgbRed: 0.13, green: 0.13, blue: 0.42, alpha: 1),
      NSColor(srgbRed: 0.10, green: 0.26, blue: 0.68, alpha: 1),
      NSColor(srgbRed: 0.05, green: 0.48, blue: 0.60, alpha: 1),
    ])?.draw(in: banner.bounds, angle: 15)
    for r in stride(from: 35, to: 140, by: 18) {
      tint.withAlphaComponent(0.33 - CGFloat(r) / 550).setStroke()
      NSBezierPath(ovalIn: NSRect(x: 421 - r, y: 498 - r, width: 2 * r, height: 2 * r)).stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
    box(NSRect(x: 44, y: 534, width: 8, height: 8), 4, tint)
    for (y, h) in [(166, 248), (68, 82)] {
      box(NSRect(x: 22, y: y, width: 476, height: h), 18, .white.withAlphaComponent(0.055))
    }
    for y in [351, 303, 255] {
      box(NSRect(x: 44, y: y, width: 432, height: 1), 0, .white.withAlphaComponent(0.085))
    }
    box(NSRect(x: 44, y: 191, width: 432, height: 6), 3, .white.withAlphaComponent(0.12))
    if ratio > 0 { box(NSRect(x: 44, y: 191, width: 432 * ratio, height: 6), 3, tint) }
  }
}

private final class DashboardView {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 520, height: 646),
    styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered,
    defer: false)
  let canvas = Backdrop()
  let state = NSTextField(labelWithString: "")
  let subtitle = NSTextField(labelWithString: "")
  let emblem = NSImageView()
  let phone = NSTextField(labelWithString: "")
  let connection = NSTextField(labelWithString: "")
  let keyboard = NSTextField(labelWithString: "")
  let mouse = NSTextField(labelWithString: "")
  let progress = NSTextField(labelWithString: "")
  let idleText = NSTextField(labelWithString: "")
  let mode = NSPopUpButton()
  let toggle = NSSwitch()
  let pause = NSButton(title: tr("暂停保护"), target: nil, action: nil)
  let label = NSTextField(labelWithString: "")
  var lastSymbol = ""

  init(_ controller: Dashboard, owner: GuardApp) {
    window.delegate = controller
    window.title = "MoveLock"
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.isMovableByWindowBackground = true
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = canvas
    window.center()
    func add(_ v: NSView, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
      v.frame = NSRect(x: x, y: y, width: w, height: h)
      canvas.addSubview(v)
    }
    func text(
      _ field: NSTextField, _ x: Int, _ y: Int, _ w: Int, _ size: CGFloat,
      _ color: NSColor = .white, _ weight: NSFont.Weight = .medium, right: Bool = false
    ) {
      field.font = .monospacedDigitSystemFont(ofSize: size, weight: weight)
      field.textColor = color
      field.lineBreakMode = .byTruncatingTail
      field.alignment = right ? .right : .left
      add(field, x, y, w, Int(size * 1.4) + 3)
    }
    func symbol(_ name: String, _ x: Int, _ y: Int) {
      let view = NSImageView(image: NSImage(systemSymbolName: name, accessibilityDescription: nil)!)
      view.contentTintColor = sky
      view.imageScaling = .scaleProportionallyUpOrDown
      add(view, x, y, 21, 21)
    }
    let brand = NSImageView(image: logo)
    add(brand, 18, 572, 51, 51)
    text(NSTextField(labelWithString: "MoveLock"), 73, 580, 184, 21, .white, .bold)
    let settings = NSButton(
      title: tr(" 设备与保护"),
      image: NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)!,
      target: owner, action: #selector(owner.settings))
    settings.bezelColor = NSColor(srgbRed: 0.08, green: 0.38, blue: 0.49, alpha: 1)
    settings.font = .systemFont(ofSize: 14, weight: .semibold)
    settings.keyEquivalent = ","
    settings.keyEquivalentModifierMask = .command
    add(settings, 280, 578, 222, 38)
    text(label, 60, 524, 290, 12, mint, .semibold)
    text(state, 42, 476, 330, 29, .white, .bold)
    text(subtitle, 43, 446, 332, 13, .white.withAlphaComponent(0.88))
    emblem.imageScaling = .scaleProportionallyUpOrDown
    add(emblem, 393, 469, 56, 58)
    for (idx, icon) in ["iphone", "keyboard", "computermouse"].enumerated() {
      symbol(icon, 44, 369 - idx * 48)
    }
    text(phone, 78, 365, 220, 15)
    text(connection, 296, 365, 180, 14, mint, .medium, right: true)
    text(NSTextField(labelWithString: tr("键盘")), 78, 317, 120, 14)
    text(NSTextField(labelWithString: tr("鼠标与触控板")), 78, 269, 180, 14)
    text(keyboard, 202, 317, 274, 14, muted, .medium, right: true)
    text(mouse, 202, 269, 274, 14, muted, .medium, right: true)
    text(idleText, 43, 211, 204, 13, muted)
    text(progress, 242, 211, 235, 13, .white, .semibold, right: true)
    text(NSTextField(labelWithString: tr("自动保护")), 43, 108, 210, 16, .white, .semibold)
    text(NSTextField(labelWithString: tr("离席动作")), 43, 80, 108, 13, muted)
    mode.addItems(withTitles: Action.allCases.map { tr($0.rawValue) })
    mode.selectItem(at: Action.allCases.firstIndex(of: owner.action)!)
    mode.target = controller
    mode.action = #selector(controller.selectMode)
    add(mode, 144, 79, 164, 27)
    toggle.target = owner
    toggle.action = #selector(owner.change)
    toggle.setAccessibilityLabel(tr("自动保护"))
    add(toggle, 433, 96, 46, 28)
    pause.target = controller
    pause.action = #selector(controller.pauseClick)
    add(pause, 18, 17, 145, 34)
    let log = NSButton(
      title: tr(" 保护历史"),
      image: NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: nil)!,
      target: owner, action: #selector(owner.records))
    add(log, 342, 17, 160, 34)
  }
}

// Ask the allocator to return unused pages after AppKit finishes closing the window.
func reclaimWindowMemory() {
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
    _ = malloc_zone_pressure_relief(nil, 0)
  }
}

final class Dashboard: NSObject, NSWindowDelegate {
  private var view: DashboardView?
  private var lastFrame: NSRect?

  func show() {
    if view == nil {
      let content = DashboardView(self, owner: owner)
      if let lastFrame { content.window.setFrame(lastFrame, display: false) }
      view = content
    }
    view?.window.makeKeyAndOrderFront(nil)
    if !lastLink.isEmpty {
      render(linkText: lastLink, ages: inputAges(), grace: Int(max(0, owner.graceEnd - owner.now).rounded(.up)))
    }
  }

  func windowWillClose(_ notification: Notification) {
    lastFrame = view?.window.frame
    view = nil
    reclaimWindowMemory()
  }

  final class Tracker {
    var schedule = ProbeSchedule()
    var confirmed = false
    var seenPhone = false
    var device: IOBluetoothDevice?
    var retry = 0.0
    var lastLink = ""
    var nextLinkCheck = 0.0
  }
  var trackers = [String: Tracker]()
  var confirmed = false
  var seenPhone = false
  var protection = Protection()
  var fastPoll: Timer?
  var issue = ""
  private var displaying: Bool {
    guard let window = view?.window else { return false }
    return window.isVisible && !window.isMiniaturized && !owner.sleeping && !owner.blocked
  }
  var iconColor: NSColor?
  var lastLink = ""
  unowned let owner: GuardApp

  init(_ owner: GuardApp) {
    self.owner = owner
    super.init()
    updateIcon(muted)
  }

  func updateIcon(_ color: NSColor) {
    guard iconColor != color else { return }
    iconColor = color
    let icon = NSImage(size: NSSize(width: 25, height: 22), flipped: false) { _ in
      logo.draw(in: NSRect(x: 0, y: 0, width: 22, height: 22))
      NSColor.black.withAlphaComponent(0.7).setFill()
      NSBezierPath(ovalIn: NSRect(x: 15, y: 0, width: 9, height: 9)).fill()
      color.setFill()
      NSBezierPath(ovalIn: NSRect(x: 16, y: 1, width: 7, height: 7)).fill()
      return true
    }
    owner.item.button?.image = icon
  }
  @objc func selectMode() {
    guard let mode = view?.mode else { return }
    owner.defaults.set(Action.allCases[mode.indexOfSelectedItem].rawValue, forKey: "action")
    cancel()
    update()
  }
  @objc func pauseClick() {
    guard let pause = view?.pause else { return }
    owner.pauseMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: pause.bounds.maxY), in: pause)
  }
  func cancel() {
    protection = Protection()
    fastPoll?.invalidate()
    fastPoll = nil
    issue = ""
  }
  func reset() {
    cancel()
    trackers.removeAll()
    lastLink = ""
    confirmed = false
    seenPhone = false
  }
  @objc(sdpQueryComplete:status:) func completed(_ sender: IOBluetoothDevice, status: IOReturn) {}
  func inputAges() -> (Double, Double)? {
    func elapsed(_ types: [CGEventType]) -> Double? {
      let times = types.map {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
      }
      guard let seconds = times.min(), seconds.isFinite, seconds >= 0, seconds < 1e10 else {
        return nil
      }
      return seconds
    }
    guard let k = elapsed([.keyDown, .keyUp, .flagsChanged]),
      let m = elapsed([
        .mouseMoved, .scrollWheel, .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
        .otherMouseDown, .otherMouseUp, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
      ])
    else { return nil }
    return (k, m)
  }
  func linkTitle(_ value: String) -> String {
    if value.hasPrefix("探测中 · "), let seconds = value.split(separator: " ").dropFirst(2).first {
      return tr("探测中 · %@ 秒", seconds)
    }
    return tr(value)
  }

  func link(_ now: Double) -> String {
    guard owner.central.state == .poweredOn else {
      confirmed = false
      return owner.central.state == .unauthorized ? "蓝牙未授权" : "蓝牙不可用"
    }
    guard !owner.name.isEmpty else { return "未设置" }
    let names = owner.names
    let labels = names.map { target -> String in
      let tracker: Tracker
      if let existing = trackers[target] {
        tracker = existing
      } else {
        tracker = Tracker()
        trackers[target] = tracker
      }
      tracker.lastLink = probe(target, tracker, now)
      return tracker.lastLink
    }
    let states = trackers.values.map { ($0.seenPhone, $0.confirmed) }
    seenPhone = states.contains { $0.0 }
    confirmed = Watch.away(states)
    if displaying, let view {
      let details = zip(names, labels).map { $0 + " · " + linkTitle($1) }.joined(separator: "\n")
      if view.phone.toolTip != details {
        view.phone.toolTip = details
        view.connection.toolTip = details
      }
    }
    if labels.count == 1 { return labels[0] }
    if labels.contains("已连接") { return "已连接" }
    if labels.contains("广播在线") { return "广播在线" }
    if confirmed { return "已失联" }
    return labels.first(where: { $0.hasPrefix("探测") }) ?? labels.first ?? "未设置"
  }

  func probe(_ target: String, _ tracker: Tracker, _ now: Double) -> String {
    let bound = tracker.device == nil ? owner.defaults.string(forKey: owner.bindingKey(target)) : nil
    if tracker.device == nil && now >= tracker.retry {
      tracker.retry = now + 5
      if let address = bound {
        if let d = IOBluetoothDevice(addressString: address), d.isPaired(),
          Watch.matches(d.name, target)
        {
          tracker.device = d
        }
      } else {
        let matches = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).filter {
          Watch.matches($0.name, target)
        }
        let addresses = Set(matches.compactMap { $0.addressString })
        if addresses.count > 1 {
          tracker.confirmed = false
          return "设备重名"
        }
        if let address = addresses.first {
          tracker.device = matches.first
          owner.defaults.set(address, forKey: owner.bindingKey(target))
          owner.syncScan()
        }
      }
    }
    guard let device = tracker.device else {
      guard bound == nil, let last = owner.broadcasts[target], owner.central.isScanning else {
        tracker.confirmed = false
        return "等待连接"
      }
      tracker.seenPhone = true
      tracker.confirmed = now - last >= owner.probeTimeout
      return tracker.confirmed ? "已失联" : "广播在线"
    }
    if tracker.lastLink == "已连接", now < tracker.nextLinkCheck { return tracker.lastLink }
    if device.isConnected() {
      tracker.nextLinkCheck = now + owner.seconds
      tracker.seenPhone = true
      tracker.confirmed = false
      if tracker.lastLink != "已连接" {
        _ = tracker.schedule.step(now: now, connected: true, interval: owner.seconds)
      }
      return "已连接"
    }
    tracker.schedule.timeout = owner.probeTimeout
    switch tracker.schedule.step(now: now, connected: false, interval: owner.seconds) {
    case .request:
      if device.performSDPQuery(self) != 0 {
        tracker.schedule.started = nil
        tracker.schedule.next = now + owner.seconds
        tracker.confirmed = false
        return "探测请求失败"
      }
    case .timeout: tracker.confirmed = tracker.seenPhone
    default: break
    }
    if tracker.confirmed { return "已失联" }
    if let remaining = tracker.schedule.remaining(at: now) { return "探测中 · \(remaining) 秒" }
    return tracker.seenPhone ? "未连接" : "等待首次连接"
  }

  func update() {
    let now = owner.now
    let linkText =
      owner.sleeping || owner.blocked || owner.busy || owner.inquiry != nil ? "暂停检测" : link(now)
    if linkText != lastLink {
      if !linkText.hasPrefix("探测中") || !lastLink.hasPrefix("探测中") {
        os_log(
          "MoveLock link=%{public}@ visible=%{public}d icon=%{public}d", linkText,
          view?.window.isVisible == true ? 1 : 0, owner.item.button?.image == nil ? 0 : 1)
      }
      lastLink = linkText
    }
    let ages = inputAges()
    let (k, m) = ages ?? (0, 0)
    let idle = Int(min(k, m))
    let fallback = owner.fallback
    let grace = Int(max(0, owner.graceEnd - now).rounded(.up))
    let result = protection.evaluate(
      now: now, keyboard: k, mouse: m, idleLimit: owner.idleLimit,
      away: confirmed, fallback: fallback, delay: owner.lockDelay, allowed: canRun(grace, ages != nil))
    let phase = protection.countdown.phase
    if case .counting = phase {
      if fastPoll == nil {
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.update() }
        RunLoop.main.add(timer, forMode: .common)
        fastPoll = timer
      }
    } else {
      fastPoll?.invalidate()
      fastPoll = nil
    }
    if let result {
      owner.performAction(
        result == .fallback && owner.action != .simulate ? .lock : owner.action,
        trigger: result == .fallback ? .idle : .phone, idle: idle)
    }
    render(linkText: linkText, ages: ages, grace: grace)
  }

  private func canRun(_ grace: Int, _ hasInput: Bool) -> Bool {
    owner.enabled && !owner.paused && grace == 0 && hasInput && !owner.blocked && !owner.sleeping
      && !owner.busy && owner.inquiry == nil && NSApp.modalWindow == nil
  }

  private func render(linkText: String, ages: (Double, Double)?, grace: Int) {
    let (k, m) = ages ?? (0, 0)
    let idle = Int(min(k, m))
    let enabled = owner.enabled
    let running = canRun(grace, ages != nil)
    let fallback = owner.fallback
    let phase = protection.countdown.phase
    let active = idle < owner.idleLimit
    var headline = tr("正在保护")
    var info = active ? tr("用户活跃 · 最近一次操作距今 %@ 秒", idle) : tr("设备在线 · 未达到离席条件")
    var tint = mint
    var symbol = "checkmark.shield.fill"
    if owner.name.isEmpty {
      headline = tr("添加随身设备")
      info = tr("点击右上角“设备与保护”，添加蓝牙设备")
      tint = sky
      symbol = "iphone"
    } else if !enabled || owner.paused {
      headline = enabled ? tr("保护已暂停") : tr("自动保护已关闭")
      info =
        enabled
        ? tr("剩余 %@ 分钟 · 可随时恢复", max(1,Int(ceil((owner.pauseEnd-Date().timeIntervalSince1970)/60))))
        : tr("仅显示检测状态，不执行离席动作")
      tint = muted
      symbol = "pause.circle.fill"
    } else if !running {
      headline = grace > 0 ? tr("解锁保护 · %@ 秒", grace) : tr("保护待命")
      info = ages == nil ? tr("无法读取键鼠空闲时间") : tr("当前暂停执行离席动作")
      symbol = "shield"
      tint = sky
    } else if case .counting(let left) = phase {
      let automatic =
        protection.reason == .fallback && owner.action != .simulate ? Action.lock : owner.action
      headline = tr("%@ 秒后", left) + tr(automatic.rawValue)
      info = (protection.reason == .fallback ? tr("长时间空闲") : tr("设备已失联")) + tr(" · 操作键鼠即可取消")
      tint = .systemOrange
      symbol = "timer"
    } else if phase == .finished {
      headline = issue.isEmpty ? (owner.action == .simulate ? tr("模拟完成") : tr("已发送请求")) : tr("执行失败")
      info = issue.isEmpty ? tr("等待下一次用户操作") : issue
      symbol = "shield"
    } else if confirmed {
      headline = active ? tr("用户活跃") : tr("正在确认离席")
      info = tr("设备已失联 · 空闲达到 %@ 秒后开始倒计时", owner.idleLimit)
      tint = sky
      symbol = "keyboard"
    } else if linkText != "已连接" && linkText != "广播在线" {
      headline = seenPhone && linkText.hasPrefix("探测") ? tr("正在确认离席") : tr("等待设备连接")
      info = fallback > 0 ? tr("长时间空闲兜底已开启") : tr("仅在确认手机连接后启动离席保护")
      tint = .systemYellow
      symbol = "antenna.radiowaves.left.and.right"
      if linkText.contains("蓝牙") || linkText.contains("失败") {
        headline = linkTitle(linkText)
        tint = .systemRed
        symbol = "exclamationmark.shield.fill"
      }
    } else if fallback > 0 && !active {
      info = tr("设备在线 · 空闲兜底还需 %@ 秒", max(0,fallback-idle))
    }
    let names = owner.names
    let online = trackers.values.filter { ["已连接", "广播在线"].contains($0.lastLink) }.count
    let deviceTitle = names.count > 1
      ? tr("设备在线 %@/%@", online, names.count) : (names.first ?? tr("手机蓝牙"))
    let connectionTitle = linkTitle(linkText)
    let detail = deviceTitle + "  ·  " + connectionTitle
    let activity = tr("键鼠空闲  ·  %@ 秒", idle)
    let switchState: NSControl.StateValue = enabled ? .on : .off
    if owner.status.title != headline {
      owner.status.title = headline
      owner.item.button?.toolTip = "MoveLock · " + headline
    }
    if owner.detail.title != detail { owner.detail.title = detail }
    if owner.activity.title != activity { owner.activity.title = activity }
    if owner.toggle.state != switchState { owner.toggle.state = switchState }
    updateIcon(tint)

    // Detection, countdown, history and the status item stay live without a window.
    guard displaying, let view else { return }
    func setText(_ field: NSTextField, _ value: String) {
      if field.stringValue != value { field.stringValue = value }
    }
    setText(view.state, headline)
    setText(view.label, enabled && !owner.paused ? tr("离席保护   /   ") + tr(owner.action.rawValue) : tr("离席保护"))
    setText(view.subtitle, info)
    if view.lastSymbol != symbol {
      view.lastSymbol = symbol
      view.emblem.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }
    if view.label.textColor != tint { view.label.textColor = tint }
    if view.emblem.contentTintColor != tint { view.emblem.contentTintColor = tint }
    setText(view.phone, deviceTitle)
    setText(view.connection, connectionTitle)
    let color = linkText == "已连接" || linkText == "广播在线" ? mint : NSColor.systemOrange
    if view.connection.textColor != color { view.connection.textColor = color }
    func age(_ seconds: Double) -> String {
      if ages == nil { return tr("不可用") }
      if seconds < 1 { return tr("刚刚") }
      return seconds < 60 ? tr("%@ 秒前", Int(seconds)) : tr("%@ 分钟前", Int(seconds/60))
    }
    setText(view.keyboard, age(k))
    setText(view.mouse, age(m))
    setText(view.idleText, tr("用户空闲时间"))
    setText(view.progress, ages == nil ? "—" : tr("%@ 秒  /  %@ 秒", idle, owner.idleLimit))
    let ratio = min(1, CGFloat(idle) / CGFloat(owner.idleLimit))
    if view.canvas.tint != tint {
      view.canvas.tint = tint
      view.canvas.needsDisplay = true
    }
    if view.canvas.ratio != ratio {
      view.canvas.ratio = ratio
      view.canvas.setNeedsDisplay(NSRect(x: 43, y: 190, width: 434, height: 8))
    }
    if view.toggle.state != switchState { view.toggle.state = switchState }
    let pauseTitle = owner.paused ? tr("恢复保护…") : tr("暂停保护…")
    if view.pause.title != pauseTitle { view.pause.title = pauseTitle }
    if view.pause.isEnabled != enabled { view.pause.isEnabled = enabled }
  }
}
