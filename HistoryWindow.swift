import Cocoa

private final class HistoryBackground: NSView {
  override func draw(_ dirtyRect: NSRect) {
    NSGradient(
      starting: NSColor(srgbRed: 0.045, green: 0.066, blue: 0.13, alpha: 1),
      ending: NSColor(srgbRed: 0.08, green: 0.105, blue: 0.22, alpha: 1))?.draw(
        in: bounds, angle: 80)
    NSColor.white.withAlphaComponent(0.05).setFill()
    NSBezierPath(
      roundedRect: NSRect(x: 14, y: 64, width: 562, height: 356), xRadius: 15, yRadius: 15
    ).fill()
  }
}
final class HistoryWindow: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
  private let store: ProtectionHistory
  private let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 590, height: 532),
    styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
  private let summary = NSTextField(labelWithString: "")
  private let empty = NSTextField(labelWithString: "")
  private let footer = NSTextField(labelWithString: "")
  private let filter = NSSegmentedControl(
    labels: [tr("已生效"), tr("全部"), tr("异常"), tr("模拟")], trackingMode: .selectOne, target: nil, action: nil)
  private let table = NSTableView()
  private var rows = [ProtectionEvent]()
  private let mint = NSColor(srgbRed: 0.29, green: 0.95, blue: 0.82, alpha: 1)
  private let clock = DateFormatter()

  struct Position {
    var frame: NSRect?
    var category = 0
    var offset = NSPoint.zero
  }
  private var initialOffset: NSPoint?
  private let onClose: (Position) -> Void

  func windowWillClose(_ notification: Notification) {
    store.changed = nil
    onClose(Position(frame: window.frame, category: filter.selectedSegment,
                     offset: table.visibleRect.origin))
    reclaimWindowMemory()
  }

  init(_ store: ProtectionHistory, position: Position, onClose: @escaping (Position) -> Void) {
    self.onClose = onClose
    initialOffset = position.offset
    self.store = store
    super.init()
    clock.setLocalizedDateFormatFromTemplate("MMddjmmss")
    window.contentView = HistoryBackground()
    window.title = tr("MoveLock · 保护历史")
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = NSColor(srgbRed: 0.055, green: 0.08, blue: 0.16, alpha: 1)
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.delegate = self
    if let frame = position.frame { window.setFrame(frame, display: false) }
    else { window.center() }
    func add(_ view: NSView, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
      view.frame = NSRect(x: x, y: y, width: w, height: h)
      window.contentView?.addSubview(view)
    }
    summary.font = .systemFont(ofSize: 21, weight: .semibold)
    summary.textColor = mint
    add(summary, 24, 473, 550, 34)
    filter.selectedSegment = position.category
    filter.target = self
    filter.action = #selector(refresh)
    add(filter, 22, 427, 392, 31)
    let clear = NSButton(title: tr("清空历史…"), target: self, action: #selector(clearAll))
    add(clear, 420, 426, 148, 32)
    let scroll = NSScrollView()
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    table.backgroundColor = .clear
    table.rowHeight = 60
    table.headerView = nil
    table.selectionHighlightStyle = .none
    table.intercellSpacing = .zero
    let column = NSTableColumn(identifier: .init("event"))
    column.width = 530
    table.addTableColumn(column)
    table.delegate = self
    table.dataSource = self
    scroll.documentView = table
    add(scroll, 20, 67, 550, 348)
    empty.alignment = .center
    empty.textColor = .secondaryLabelColor
    add(empty, 20, 226, 550, 26)
    footer.textColor = .secondaryLabelColor
    footer.font = .systemFont(ofSize: 12)
    add(footer, 24, 21, 550, 25)
    store.changed = { [weak self] in self?.refresh() }
  }
  func show() {
    refresh()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    if let initialOffset {
      table.scroll(initialOffset)
      self.initialOffset = nil
    }
  }
  @objc func refresh() {
    let confirmed = store.events.filter { $0.outcome == .confirmed }
    let today = confirmed.filter { Calendar.current.isDateInToday($0.observed ?? $0.requested) }
      .count
    summary.stringValue = tr("今日生效  %@ 次     ·     近 30 天已记录  %@ 次", today, confirmed.count)
    switch filter.selectedSegment {
    case 0: rows = confirmed
    case 2: rows = store.events.filter { $0.outcome == .failed || $0.outcome == .uncertain }
    case 3: rows = store.events.filter { $0.outcome == .simulated }
    default: rows = store.events
    }
    empty.stringValue = filter.selectedSegment == 0 ? tr("暂无已生效记录 · 系统确认动作后会显示在这里") : tr("此分类暂无记录")
    empty.isHidden = !rows.isEmpty
    footer.stringValue =
      store.storageError ? tr("本地历史文件读写失败，当前记录可能无法保存") : tr("仅保存在此 Mac · 最多 500 条 · 仅系统确认的动作计入生效次数")
    table.reloadData()
  }
  @objc func clearAll() {
    let alert = NSAlert()
    alert.messageText = tr("清空此 Mac 上的全部保护历史？")
    alert.informativeText = tr("所有分类的记录都将删除，无法恢复。保护设置不受影响。")
    alert.addButton(withTitle: tr("取消"))
    alert.addButton(withTitle: tr("清空"))
    alert.beginSheetModal(for: window) { [weak self] result in
      if result == .alertSecondButtonReturn { self?.store.clear() }
    }
  }
  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
  func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
    let e = rows[row]
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 530, height: 60))
    func line(_ value: String, _ x: Int, _ y: Int, _ width: Int, _ color: NSColor, _ size: CGFloat)
    {
      let label = NSTextField(labelWithString: value)
      label.frame = NSRect(x: x, y: y, width: width, height: 21)
      label.textColor = color
      label.font = .monospacedDigitSystemFont(ofSize: size, weight: .medium)
      view.addSubview(label)
    }
    let tint: NSColor
    switch e.outcome {
    case .confirmed: tint = mint
    case .pending, .simulated: tint = .systemTeal
    case .failed: tint = .systemRed
    case .uncertain: tint = .systemOrange
    }
    let dot = NSView(frame: NSRect(x: 8, y: 36, width: 7, height: 7))
    dot.wantsLayer = true
    dot.layer?.backgroundColor = tint.cgColor
    dot.layer?.cornerRadius = 3.5
    view.addSubview(dot)
    line(tr(e.action.rawValue), 26, 30, 101, .white, 15)
    line(tr(e.outcome.rawValue), 130, 30, 100, tint, 13)
    line(clock.string(from: e.observed ?? e.requested), 366, 30, 164, .secondaryLabelColor, 13)
    var details = tr(e.trigger.rawValue)
    if let idle = e.idleSeconds { details += tr("   ·   键鼠空闲 %@ 秒", idle) }
    if let message = e.error { details += "   ·   " + message }
    if let observed = e.observed {
      details +=
        tr("   ·   系统确认用时 ") + String(format: tr("%.1f 秒"), observed.timeIntervalSince(e.requested))
    }
    line(details, 26, 7, 500, .secondaryLabelColor, 12)
    return view
  }
}
