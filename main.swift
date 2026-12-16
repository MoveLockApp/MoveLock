import Cocoa
import CoreBluetooth
import IOBluetooth
import os

final class GuardApp: NSObject, NSApplicationDelegate, CBCentralManagerDelegate,
  IOBluetoothDeviceInquiryDelegate
{
  let classic = NSMenuItem(title: tr("扫描经典蓝牙（仅观察）"), action: #selector(probe), keyEquivalent: "")
  var inquiry: IOBluetoothDeviceInquiry?
  var probeName = ""
  func finishProbe(_ result: String) {
    inquiry?.delegate = nil
    inquiry = nil
    classic.isEnabled = true
    classic.title = tr("经典蓝牙 · %@ · %@ · 点击重扫", probeName, result)
    defaults.set(result, forKey: "classicResult")
  }
  @objc func probe() {
    guard inquiry == nil else { return }
    probeName = name
    guard !enabled, central.state == .poweredOn, !sleeping else {
      finishProbe(tr("请开启蓝牙并停用自动保护"))
      return
    }
    guard let q = IOBluetoothDeviceInquiry(delegate: self) else {
      finishProbe(tr("无法初始化"))
      return
    }
    inquiry = q
    classic.isEnabled = false
    classic.title = tr("经典蓝牙 · 正在查找 ") + probeName
    defaults.set("running", forKey: "classicResult")
    q.inquiryLength = 10
    q.updateNewDeviceNames = false
    defaults.removeObject(forKey: "classicHits")
    defaults.removeObject(forKey: "classicCount")
    let result = q.start()
    guard result == 0 else {
      finishProbe(tr("启动失败 %@", result))
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [weak self, weak q] in
      guard let self, let q, self.inquiry === q else { return }
      _ = self.countHits(q)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self, weak q] in
      guard let self, let q, self.inquiry === q else { return }
      self.finishProbe(self.countHits(q) > 0 ? tr("已发现，查询超时") : tr("超时"))
      _ = q.stop()
    }
  }
  func deviceInquiryComplete(_ sender: IOBluetoothDeviceInquiry!, error: IOReturn, aborted: Bool) {
    guard inquiry === sender else { return }
    guard !aborted, error == 0 else {
      finishProbe(tr("中断 %@", error))
      return
    }
    let hits = countHits(sender)
    finishProbe(hits > 0 ? tr("发现 %@ 个同名设备", hits) : tr("本次未发现"))
  }
  func countHits(_ sender: IOBluetoothDeviceInquiry) -> Int {
    let devices = sender.foundDevices().compactMap { $0 as? IOBluetoothDevice }
    let hits = devices.filter { Watch.matches($0.name, probeName) }.count
    defaults.set(devices.count, forKey: "classicCount")
    defaults.set(hits, forKey: "classicHits")
    return hits
  }

  let history = ProtectionHistory()
  private var historyWindow: HistoryWindow?
  private var historyPosition = HistoryWindow.Position()
  lazy var dashboard = Dashboard(self)
  @objc func reopenExisting(_ notification: Notification) {
    DispatchQueue.main.async { self.openDashboard() }
  }

  @objc func openDashboard() {
    dashboard.show()
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    openDashboard()
    return true
  }
  let defaults = UserDefaults.standard
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let status = NSMenuItem()
  let toggle = NSMenuItem(title: "", action: #selector(change), keyEquivalent: "")
  var central: CBCentralManager!
  var sleeping = false
  var broadcasts = [String: Double]()
  private var cachedNames: [String]?
  var names: [String] {
    if let cachedNames { return cachedNames }
    let list = defaults.stringArray(forKey: "targets") ?? (name.isEmpty ? [] : [name])
    cachedNames = list
    return list
  }
  func bindingKey(_ target: String) -> String {
    "deviceAddress." + target.lowercased()
  }
  var now: Double { ProcessInfo.processInfo.systemUptime }
  var name: String { defaults.string(forKey: "target") ?? "" }
  var seconds: Double { defaults.double(forKey: "seconds") }
  var lockDelay: Int { defaults.integer(forKey: "lockDelay") }
  var idleLimit: Int { defaults.integer(forKey: "idleLimit") }
  var fallback: Int { defaults.integer(forKey: "fallback") }
  var grace: Int { defaults.integer(forKey: "grace") }
  var action: Action { Action(rawValue: defaults.string(forKey: "action") ?? "") ?? .simulate }
  let detail = NSMenuItem()
  let activity = NSMenuItem()
  let pauseMenu = NSMenu()
  var blocked = false
  var graceEnd = 0.0
  var pauseEnd: Double {
    get { defaults.double(forKey: "pauseEnd") }
    set { defaults.set(newValue, forKey: "pauseEnd") }
  }
  var paused: Bool { pauseEnd > Date().timeIntervalSince1970 }

  var probeTimeout: Double { defaults.double(forKey: "probeTimeout") }
  var enabled: Bool { defaults.bool(forKey: "enabled") }

  func applicationDidFinishLaunching(_ notification: Notification) {

    defaults.register(defaults: [
      "action": Action.simulate.rawValue,
      "idleLimit": 10, "grace": 30,
      "lockDelay": 5, "seconds": 3.0, "probeTimeout": 10.0,
    ])
    if !name.isEmpty, let address = defaults.string(forKey: "deviceAddress") {
      defaults.set(address, forKey: bindingKey(name))
      defaults.removeObject(forKey: "deviceAddress")
    }
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(reopenExisting(_:)), name: reopenNotification, object: nil)
    let menu = NSMenu()
    menu.autoenablesItems = false
    func add(_ label: String, _ symbol: String, _ selector: Selector?) -> NSMenuItem {
      let entry = menu.addItem(withTitle: label, action: selector, keyEquivalent: "")
      entry.target = self
      entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      return entry
    }
    _ = add("MoveLock", "shield.fill", #selector(openDashboard))
    for row in [status, detail, activity] {
      row.isEnabled = false
      menu.addItem(row)
    }
    menu.addItem(.separator())
    toggle.title = tr("自动保护")
    toggle.target = self
    menu.addItem(toggle)
    for minutes in [0, 15, 30, 60] {
      let row = pauseMenu.addItem(
        withTitle: minutes == 0 ? tr("立即恢复") : tr("暂停 %@ 分钟", minutes),
        action: #selector(setPause(_:)), keyEquivalent: "")
      row.tag = minutes
      row.target = self
    }
    add(tr("暂停保护"), "pause.circle", nil).submenu = pauseMenu
    _ = add(tr("立即锁屏"), "lock", #selector(lockNow))
    menu.addItem(.separator())
    _ = add(tr("打开主窗口"), "macwindow", #selector(openDashboard))
    _ = add(tr("保护历史"), "clock", #selector(records))
    _ = add(tr("使用指南"), "questionmark.circle", #selector(guide))
    let tools = NSMenu()
    tools.autoenablesItems = false
    add(tr("蓝牙工具"), "antenna.radiowaves.left.and.right", nil).submenu = tools
    for entry in [classic, report, learn] {
      entry.target = self
      tools.addItem(entry)
    }
    report.isEnabled = false
    tools.addItem(withTitle: tr("取消学习 / 清除候选"), action: #selector(cancelLearning), keyEquivalent: "")
      .target = self
    cancelLearning()
    let poll = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(poll, forMode: .common)
    add(tr("设备与保护…"), "gearshape", #selector(settings)).keyEquivalent = ","
    menu.addItem(
      withTitle: tr("退出（常驻模式会重启）"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    ).target = NSApp
    item.menu = menu
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(sleepStart), name: NSWorkspace.willSleepNotification, object: nil)
    center.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    for (event, selector) in [
      ("com.apple.screenIsLocked", #selector(screenLocked)),
      ("com.apple.screenIsUnlocked", #selector(unlocked)),
    ] {
      DistributedNotificationCenter.default().addObserver(
        self, selector: selector,
        name: Notification.Name(event), object: nil)
    }
    center.addObserver(
      self, selector: #selector(locked), name: NSWorkspace.sessionDidResignActiveNotification,
      object: nil)
    center.addObserver(
      self, selector: #selector(unlocked), name: NSWorkspace.sessionDidBecomeActiveNotification,
      object: nil)
    center.addObserver(
      self, selector: #selector(displaySlept), name: NSWorkspace.screensDidSleepNotification,
      object: nil)
    item.button?.setAccessibilityLabel("MoveLock")
    central = CBCentralManager(delegate: self, queue: nil)
    openDashboard()
    dashboard.update()
    if name.isEmpty && !defaults.bool(forKey: "guideShown") {
      defaults.set(true, forKey: "guideShown")
      DispatchQueue.main.async { self.guide() }
    }
  }
  @objc func guide() {
    let alert = NSAlert()
    alert.messageText = tr("开始使用 MoveLock")
    alert.informativeText = tr("使用指南正文")
    alert.addButton(withTitle: tr("打开“设备与保护”"))
    alert.addButton(withTitle: tr("知道了"))
    if alert.runModal() == .alertFirstButtonReturn { settings() }
  }
  let learn = NSMenuItem(title: "", action: #selector(begin), keyEquivalent: "")
  let report = NSMenuItem()
  var samples = [Sample]()
  var start: Double?
  var candidate: String?
  var seen: Double?
  var busy: Bool { start != nil || (1...2).contains(samples.count) }

  func note(_ text: String) {
    report.title = text
    if defaults.string(forKey: "learningStatus") != text {
      defaults.set(text, forKey: "learningStatus")
    }
  }
  @objc func cancelLearning() {
    samples = []
    start = nil
    candidate = nil
    seen = nil
    learn.title = tr("学习设备 · 手机蓝牙已开启")
    learn.isEnabled = true
    toggle.isEnabled = true
    note(tr("未学习"))
    syncScan()
  }
  @objc func begin() {
    guard start == nil else { return }
    guard !enabled else {
      note(tr("请先停用自动保护"))
      return
    }
    reset()
    if samples.count == 3 { cancelLearning() }
    syncScan(startingLearning: true)
    guard central.isScanning, !sleeping else {
      note(tr("扫描不可用，请检查 Mac 蓝牙权限"))
      return
    }

    learn.isEnabled = false
    samples.append(Sample())
    start = now
    note(tr("第 %@ 段采集中，保持手机状态 15 秒", samples.count))
  }
  func tick() {
    history.expire()
    dashboard.update()
    if defaults.bool(forKey: "probeClassic"), central.state == .poweredOn, !sleeping {
      defaults.removeObject(forKey: "probeClassic")
      probe()
    }
    if defaults.bool(forKey: "sampleNext") {
      defaults.removeObject(forKey: "sampleNext")
      begin()
    }
    guard let start else {
      if let candidate, let seen {
        let type = candidate.hasPrefix("id:") ? tr("设备标识候选") : tr("广播格式弱候选")
        note(type + (now - seen <= seconds ? tr(" · 附近") : tr(" · 暂未收到")))
      }
      return
    }
    guard now - start >= 15 else { return }
    self.start = nil
    learn.isEnabled = true
    let count = samples.last!.ids.keys.filter { $0.hasPrefix("id:") }.count
    guard count > 0 else {
      cancelLearning()
      note(tr("没有收到广播，请检查权限后重试"))
      return
    }
    note(tr("第 %@ 段完成 · %@ 个广播标识", samples.count, count))
    if samples.count < 3 {
      learn.title = samples.count == 1 ? tr("手机蓝牙已关闭 · 采集第二段") : tr("手机蓝牙已重新开启 · 采集第三段")
      return
    }
    let hits = samples[0].candidates(off: samples[1], again: samples[2])
    cancelLearning()
    if hits.count == 1 {
      candidate = hits[0]
      syncScan()
      seen = now - 3601

    } else {
      note(tr("候选 %@ 个，无法唯一识别，请重试", hits.count))
    }
  }
  func observe(_ p: CBPeripheral, _ data: [String: Any]) {
    guard start != nil || candidate != nil else { return }
    let id = p.identifier.uuidString
    var parts = (data[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map { $0.uuidString }
    if let m = data[CBAdvertisementDataManufacturerDataKey] as? Data, m.count >= 2 {
      parts.append("M\(m.prefix(2).base64EncodedString())-\(m.count)")
    }
    if let services = data[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
      for (key, value) in services { parts.append("S\(key.uuidString)-\(value.count)") }
    }
    let shape = parts.isEmpty ? nil : parts.sorted().joined(separator: ",")
    if let start, now - start >= 2 {
      samples[samples.count - 1].record(id, shape: shape, second: Int(now - start))
    }
    if candidate == "id:" + id || (shape != nil && candidate == "shape:" + (shape ?? "")) {
      seen = now
    }
  }
  func reset() {
    broadcasts.removeAll()
    dashboard.reset()
  }
  @objc func screenLocked() {
    history.observe(.lock)
    locked()
  }
  @objc func displaySlept() { history.observe(.display) }
  @objc func locked() {
    blocked = true
    reset()
    syncScan()
  }
  @objc func unlocked() {
    blocked = false
    graceEnd = now + Double(grace)
    reset()
    syncScan()
  }
  @objc func sleepStart() {
    history.observe(.sleep)
    sleeping = true
    reset()
    if central.isScanning { central.stopScan() }
  }
  @objc func wake() {
    sleeping = false
    graceEnd = now + Double(grace)
    scan()
  }
  func centralManagerDidUpdateState(_ central: CBCentralManager) { scan() }
  func scan() {
    if busy { cancelLearning() }
    reset()
    guard !sleeping, central.state == .poweredOn else { return }
    if central.isScanning { central.stopScan() }
    syncScan()
  }

  // A bound target uses only its paired address. Learning still needs all advertisements.
  func syncScan(startingLearning: Bool = false) {
    guard let central, central.state == .poweredOn else { return }
    let required = Watch.needsScan(
      sleeping: sleeping, blocked: blocked,
      learning: startingLearning || busy || candidate != nil,
      unbound: names.contains { defaults.string(forKey: bindingKey($0)) == nil })
    guard required != central.isScanning else { return }
    if required {
      central.scanForPeripherals(
        withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    } else {
      central.stopScan()
    }
  }
  func centralManager(
    _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any], rssi RSSI: NSNumber
  ) {
    observe(peripheral, advertisementData)
    if !busy, !blocked, !sleeping, central.isScanning,
      let local = advertisementData[CBAdvertisementDataLocalNameKey] as? String,
      let target = names.first(where: { Watch.matches(local, $0) })
    {
      broadcasts[target] = now
    }
  }
  @objc func change() {
    if !enabled && name.isEmpty {
      settings()
      return
    }
    if busy { cancelLearning() }
    defaults.set(!enabled, forKey: "enabled")
    pauseEnd = 0
    dashboard.cancel()
    dashboard.update()
  }
  @objc func setPause(_ sender: NSMenuItem) {
    pauseEnd = Date().timeIntervalSince1970 + Double(sender.tag * 60)
    dashboard.cancel()
    dashboard.update()
  }
  @objc func records() {
    if historyWindow == nil {
      historyWindow = HistoryWindow(history, position: historyPosition) { [weak self] position in
        self?.historyPosition = position
        self?.historyWindow = nil
      }
    }
    historyWindow?.show()
  }
  @objc func lockNow() { performAction(.lock) }
  func performAction(_ choice: Action, trigger: ProtectionEvent.Trigger = .manual, idle: Int? = nil)
  {
    let id = history.begin(choice, trigger: trigger, idle: idle)
    func fail(_ message: String) {
      history.fail(id, message)
      dashboard.issue = message
    }
    switch choice {
    case .simulate: return
    case .lock:
      // The login framework is private. Never substitute sleep for an unavailable lock.
      guard let lib = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY),
        let entry = dlsym(lib, "SACLockScreenImmediate")
      else {
        fail(tr("系统锁屏接口不可用"))
        return
      }
      defer { dlclose(lib) }
      let request = unsafeBitCast(entry, to: (@convention(c) () -> Int32).self)
      if request() != 0 { fail(tr("系统未接受锁屏请求")) }
    case .sleep, .display:
      let task = Process()
      task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
      task.arguments = [choice == .sleep ? "sleepnow" : "displaysleepnow"]
      task.terminationHandler = { task in
        if task.terminationStatus != 0 {
          DispatchQueue.main.async { fail(tr("执行失败 · ") + tr(choice.rawValue)) }
        }
      }
      do { try task.run() } catch { fail(tr("无法启动 pmset")) }
    }
  }
  @objc func settings() {
    let alert = NSAlert()
    alert.messageText = tr("设备与保护")
    alert.informativeText = tr("多个名称用逗号分隔，任一在线即可阻止离席锁屏。更改设备后需重新开启保护。时间单位为秒。启用兜底后，长时间无操作会锁屏，包括手机在线或蓝牙不可用时。仅模拟模式不会锁屏。")
    let labels = [tr("设备名称"), tr("蓝牙检测间隔"), tr("失联确认时间"), tr("用户空闲时间"), tr("离席倒计时"), tr("解锁保护时间"), tr("长时间空闲兜底")]
    let values = [
      names.joined(separator: ", "), String(Int(seconds)), String(Int(probeTimeout)), String(idleLimit),
      String(lockDelay), String(grace), String(fallback == 0 ? 300 : fallback),
    ]
    let fields = values.map { NSTextField(string: $0) }
    fields[0].placeholderString = tr("手机, 手表")
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 446, height: 278))
    for (i, field) in fields.enumerated() {
      let y = 248 - i * 35
      let label = NSTextField(labelWithString: labels[i])
      label.frame = NSRect(x: 0, y: y + 2, width: 145, height: 22)
      field.frame = NSRect(x: 150, y: y, width: 290, height: 26)
      field.setAccessibilityLabel(labels[i])
      box.addSubview(label)
      box.addSubview(field)
    }
    let useFallback = NSButton(checkboxWithTitle: tr("启用长时间空闲兜底"), target: nil, action: nil)
    useFallback.state = fallback > 0 ? .on : .off
    useFallback.frame = NSRect(x: 0, y: 0, width: 320, height: 24)
    box.addSubview(useFallback)
    alert.accessoryView = box
    alert.addButton(withTitle: tr("保存"))
    alert.addButton(withTitle: tr("取消"))
    alert.window.appearance = NSAppearance(named: .darkAqua)
    NSApp.activate(ignoringOtherApps: true)
    while alert.runModal() == .alertFirstButtonReturn {
      let targets = Watch.names(fields[0].stringValue)
      guard let target = targets.first else {
        alert.messageText = tr("请填写至少一个蓝牙设备名称")
        continue
      }
      let n = fields.dropFirst().compactMap { Int($0.stringValue) }
      guard n.count == 6, n.prefix(4).allSatisfy({ (1...3600).contains($0) }),
        (0...3600).contains(n[4]), (1...86400).contains(n[5])
      else {
        alert.messageText = tr("检查秒数：1–3600，解锁保护可为 0，兜底最长 86400")
        continue
      }
      let changed = targets != names
      if central.state == .poweredOn {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        if targets.contains(where: { item in
          defaults.string(forKey: bindingKey(item)) == nil &&
            Set(paired.filter { Watch.matches($0.name, item) }.compactMap { $0.addressString }).count > 1
        }) {
          alert.messageText = tr("有多个同名设备，请先在系统中区分名称")
          continue
        }
      }
      if changed {
        for old in names where !targets.contains(where: { Watch.matches(old, $0) }) {
          defaults.removeObject(forKey: bindingKey(old))
        }
        defaults.set(false, forKey: "enabled")
        cancelLearning()
      }
      defaults.set(targets, forKey: "targets")
      defaults.set(target, forKey: "target")
      for (key, value) in zip(["seconds", "probeTimeout", "idleLimit", "lockDelay", "grace"], n) {
        defaults.set(value, forKey: key)
      }
      defaults.set(useFallback.state == .on ? n[5] : 0, forKey: "fallback")
      if changed { cachedNames = nil; scan() }
      dashboard.cancel()
      dashboard.update()
      break
    }
  }
}
// Share one detector across installed, login and disk-image launches for this user.
// Keep the descriptor open for the process lifetime. The kernel releases it on exit.
let reopenNotification = Notification.Name("app.movelock.desktop.reopen")
let lockPath = FileManager.default.temporaryDirectory
  .appendingPathComponent("app.movelock.desktop.lock").path
let instanceFD = open(lockPath, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
guard instanceFD >= 0 else { exit(EXIT_FAILURE) }
if flock(instanceFD, LOCK_EX | LOCK_NB) != 0 {
  guard errno == EWOULDBLOCK else { exit(EXIT_FAILURE) }
  DistributedNotificationCenter.default().postNotificationName(
    reopenNotification, object: nil, userInfo: nil, deliverImmediately: true)
  exit(EXIT_SUCCESS)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = GuardApp()
app.delegate = delegate
app.run()
