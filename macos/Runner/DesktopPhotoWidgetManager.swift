import AVFoundation
import Cocoa
import FlutterMacOS
import QuartzCore

struct DesktopWidgetPhotoItem {
  let id: String
  let path: String
  let mediaType: String
  let videoPath: String
  let title: String
  let subtitle: String
  let groupId: String
  let groupName: String

  var isVideo: Bool {
    mediaType == "video" || !videoPath.isEmpty
  }
}

struct DesktopWidgetBirthdayItem {
  let id: String
  let celebrantName: String
  let title: String
  let month: Int
  let day: Int
  let year: Int
  let isRecurring: Bool
  let daysUntil: Int
  let groupId: String
  let groupName: String
  let avatarPath: String

  func computedDaysUntil() -> Int {
    let cal = Calendar.current
    let today = cal.startOfDay(for: Date())
    var comps = DateComponents()
    comps.year = isRecurring ? cal.component(.year, from: today) : max(1970, year)
    comps.month = max(1, min(12, month))
    comps.day = max(1, min(31, day))
    guard var target = cal.date(from: comps) else { return daysUntil }
    target = cal.startOfDay(for: target)
    if isRecurring && target < today {
      target = cal.date(byAdding: .year, value: 1, to: target) ?? target
    }
    return cal.dateComponents([.day], from: today, to: target).day ?? daysUntil
  }

  func formattedMonthDay() -> String {
    let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    let m = names[max(0, min(11, month - 1))]
    return "\(m) \(day)"
  }
}

struct DesktopWidgetSlotState {
  let slotId: String
  var name: String
  var kind: String
  var photos: [DesktopWidgetPhotoItem]
  var birthdays: [DesktopWidgetBirthdayItem]
  var showUpcomingList: Bool
  var currentIndex: Int
  var showTitle: Bool
  var showCounter: Bool = true
  var showControls: Bool = true
  var showVideoBadge: Bool = true
  var sourceLabel: String
  var themePreset: String = "obsidian"
  var accentColorHex: String = "#FFFF2D78"
  var fitMode: String = "cover"
  var cornerRadius: Double = 20.0
  var borderWidth: Double = 1.2
  var backgroundOpacity: Double = 1.0
  var frameWidth: Double = 260.0
  var frameHeight: Double = 320.0
  var tapAction: String = "open_settings"
  var isFrameVisible: Bool
  var alwaysOnTop: Bool

  var isVideoWidget: Bool {
    kind == "video"
  }

  var isBirthdayWidget: Bool {
    kind == "birthday"
  }

  var itemCount: Int {
    isBirthdayWidget ? birthdays.count : photos.count
  }

  func todayBirthdays() -> [DesktopWidgetBirthdayItem] {
    birthdays.filter { $0.computedDaysUntil() == 0 }
  }

  func activePhoto() -> DesktopWidgetPhotoItem? {
    guard !photos.isEmpty else { return nil }
    let idx = max(0, min(currentIndex, photos.count - 1))
    return photos[idx]
  }

  func activeBirthday() -> DesktopWidgetBirthdayItem? {
    guard !birthdays.isEmpty else { return nil }
    let idx = max(0, min(currentIndex, birthdays.count - 1))
    return birthdays[idx]
  }
}

private func parseDesktopHexColor(_ raw: String, fallback: NSColor) -> NSColor {
  let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
  guard let value = UInt64(clean, radix: 16) else { return fallback }
  if clean.count == 8 {
    let a = CGFloat((value >> 24) & 0xFF) / 255.0
    let r = CGFloat((value >> 16) & 0xFF) / 255.0
    let g = CGFloat((value >> 8) & 0xFF) / 255.0
    let b = CGFloat(value & 0xFF) / 255.0
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: a)
  }
  if clean.count == 6 {
    let r = CGFloat((value >> 16) & 0xFF) / 255.0
    let g = CGFloat((value >> 8) & 0xFF) / 255.0
    let b = CGFloat(value & 0xFF) / 255.0
    return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
  }
  return fallback
}

private func desktopThemeBackgroundColor(preset: String, opacity: Double) -> NSColor {
  let alpha = CGFloat(max(0.15, min(1.0, opacity)))
  switch preset.lowercased() {
  case "glass":
    return NSColor(calibratedRed: 0.09, green: 0.085, blue: 0.16, alpha: min(alpha, 0.72))
  case "gold":
    return NSColor(calibratedRed: 0.125, green: 0.094, blue: 0.055, alpha: alpha)
  case "rose":
    return NSColor(calibratedRed: 0.145, green: 0.065, blue: 0.125, alpha: alpha)
  case "minimal":
    return NSColor(calibratedRed: 0.05, green: 0.05, blue: 0.08, alpha: min(alpha, 0.28))
  default:
    return NSColor(calibratedRed: 0.086, green: 0.078, blue: 0.149, alpha: alpha)
  }
}

/// Manages one or more independent macOS Floating Desktop Photo Widgets (`NSPanel`)
/// and the Top Menu Bar Quick Viewer (`NSStatusItem` + `NSPopover`), synchronized
/// bidirectionally with Flutter via [MethodChannel].
final class DesktopPhotoWidgetManager: NSObject {
  static let shared = DesktopPhotoWidgetManager()

  private let defaultSlotId = "default"
  private let legacyDefaultsOriginXKey = "worship_desktop_widget_origin_x"
  private let legacyDefaultsOriginYKey = "worship_desktop_widget_origin_y"

  private weak var eventsChannel: FlutterMethodChannel?
  private weak var hostWindow: NSWindow?

  private var statusItem: NSStatusItem?
  private var popover: NSPopover?
  private var popoverVC: DesktopWidgetPopoverController?
  private var panelsBySlotId: [String: (panel: DesktopFloatingWidgetPanel, cardView: DesktopWidgetCardView)] = [:]

  private var slots: [DesktopWidgetSlotState] = [
    DesktopWidgetSlotState(
      slotId: "default",
      name: "Widget 1",
      kind: "media",
      photos: [],
      birthdays: [],
      showUpcomingList: true,
      currentIndex: 0,
      showTitle: true,
      sourceLabel: "Worship Chat",
      isFrameVisible: false,
      alwaysOnTop: true
    )
  ]
  private var selectedSlotId: String = "default"

  var isFrameVisible: Bool {
    selectedSlot().isFrameVisible
  }

  var alwaysOnTop: Bool {
    selectedSlot().alwaysOnTop
  }

  private override init() {
    super.init()
  }

  func configure(hostWindow: NSWindow, eventsChannel: FlutterMethodChannel) {
    self.hostWindow = hostWindow
    self.eventsChannel = eventsChannel
    DispatchQueue.main.async { [weak self] in
      self?.ensureMenuBarItem()
    }
  }

  func updateConfig(
    rawPhotos: [[String: Any]],
    currentIndex: Int,
    showTitle: Bool,
    sourceLabel: String,
    desktopVisible: Bool,
    alwaysOnTop: Bool
  ) {
    let singleSlot: [String: Any] = [
      "slotId": defaultSlotId,
      "name": "Widget 1",
      "photos": rawPhotos,
      "currentIndex": currentIndex,
      "showTitle": showTitle,
      "sourceLabel": sourceLabel,
      "desktopWidgetVisible": desktopVisible,
      "desktopAlwaysOnTop": alwaysOnTop,
    ]
    updateMultiConfig(rawSlots: [singleSlot], selectedSlotId: defaultSlotId)
  }

  func updateMultiConfig(
    rawSlots: [[String: Any]],
    selectedSlotId: String?
  ) {
    var parsedSlots: [DesktopWidgetSlotState] = []
    for (idx, rawSlot) in rawSlots.enumerated() {
      let rawId = (rawSlot["slotId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let slotId = rawId.isEmpty ? (idx == 0 ? defaultSlotId : "slot_\(idx + 1)") : rawId
      let rawName = (rawSlot["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let slotName = rawName.isEmpty ? "Widget \(idx + 1)" : rawName
      let rawKind = (rawSlot["kind"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "media"
      let kind = rawKind == "birthday" ? "birthday" : "media"

      let rawPhotos = rawSlot["photos"] as? [[String: Any]] ?? []
      var parsedPhotos: [DesktopWidgetPhotoItem] = []
      for raw in rawPhotos {
        let path = (raw["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let videoPath = (raw["videoPath"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let mediaType = (raw["mediaType"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "image"
        let hasPath = !path.isEmpty && FileManager.default.fileExists(atPath: path)
        let hasVideo = !videoPath.isEmpty && FileManager.default.fileExists(atPath: videoPath)
        guard hasPath || hasVideo else { continue }
        parsedPhotos.append(
          DesktopWidgetPhotoItem(
            id: (raw["id"] as? String) ?? (hasPath ? path : videoPath),
            path: hasPath ? path : videoPath,
            mediaType: (mediaType == "video" || hasVideo) ? "video" : "image",
            videoPath: videoPath,
            title: (raw["title"] as? String) ?? "",
            subtitle: (raw["subtitle"] as? String) ?? "",
            groupId: (raw["groupId"] as? String) ?? "",
            groupName: (raw["groupName"] as? String) ?? ""
          )
        )
      }

      let rawBirthdays = rawSlot["birthdays"] as? [[String: Any]] ?? []
      var parsedBirthdays: [DesktopWidgetBirthdayItem] = []
      for rawB in rawBirthdays {
        let bId = (rawB["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let celebrant = (rawB["celebrantName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = (rawB["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !bId.isEmpty || !celebrant.isEmpty || !title.isEmpty else { continue }
        parsedBirthdays.append(
          DesktopWidgetBirthdayItem(
            id: bId,
            celebrantName: celebrant.isEmpty ? title : celebrant,
            title: title,
            month: (rawB["month"] as? NSNumber)?.intValue ?? 1,
            day: (rawB["day"] as? NSNumber)?.intValue ?? 1,
            year: (rawB["year"] as? NSNumber)?.intValue ?? Calendar.current.component(.year, from: Date()),
            isRecurring: (rawB["isRecurring"] as? Bool) ?? true,
            daysUntil: (rawB["daysUntil"] as? NSNumber)?.intValue ?? 0,
            groupId: (rawB["groupId"] as? String) ?? "",
            groupName: (rawB["groupName"] as? String) ?? "",
            avatarPath: (rawB["avatarPath"] as? String) ?? ""
          )
        )
      }
      if !parsedBirthdays.isEmpty {
        parsedBirthdays.sort { $0.computedDaysUntil() < $1.computedDaysUntil() }
      }

      let count = kind == "birthday" ? parsedBirthdays.count : parsedPhotos.count
      let rawIndex = (rawSlot["currentIndex"] as? NSNumber)?.intValue ?? 0
      let safeIndex = count == 0 ? 0 : ((rawIndex % count) + count) % count
      let showTitle = (rawSlot["showTitle"] as? Bool) ?? true
      let showCounter = (rawSlot["showCounter"] as? Bool) ?? true
      let showControls = (rawSlot["showControls"] as? Bool) ?? true
      let showVideoBadge = (rawSlot["showVideoBadge"] as? Bool) ?? true
      let showUpcomingList = (rawSlot["showUpcomingList"] as? Bool) ?? true
      let rawLabel = (rawSlot["sourceLabel"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let sourceLabel = rawLabel.isEmpty ? (kind == "birthday" ? "Birthdays" : "Worship Chat") : rawLabel
      let themePreset = ((rawSlot["themePreset"] as? String) ?? "obsidian").lowercased()
      let accentColorHex = (rawSlot["accentColorHex"] as? String) ?? "#FFFF2D78"
      let fitMode = ((rawSlot["fitMode"] as? String) ?? "cover").lowercased()
      let cornerRadius = max(0.0, min(36.0, (rawSlot["cornerRadius"] as? NSNumber)?.doubleValue ?? 20.0))
      let borderWidth = max(0.0, min(4.0, (rawSlot["borderWidth"] as? NSNumber)?.doubleValue ?? 1.2))
      let backgroundOpacity = max(0.25, min(1.0, (rawSlot["backgroundOpacity"] as? NSNumber)?.doubleValue ?? 1.0))
      let frameWidth = max(160.0, min(560.0, (rawSlot["frameWidth"] as? NSNumber)?.doubleValue ?? 260.0))
      let frameHeight = max(160.0, min(560.0, (rawSlot["frameHeight"] as? NSNumber)?.doubleValue ?? 320.0))
      let rawTapAction = (rawSlot["tapAction"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
      let tapAction: String
      if rawTapAction.isEmpty {
        tapAction = kind == "birthday" ? "open_birthdays" : (kind == "photo" ? "open_settings" : "open_gallery")
      } else if kind == "photo" && (rawTapAction == "open_gallery" || rawTapAction == "open_birthdays") {
        tapAction = "open_settings"
      } else {
        tapAction = rawTapAction
      }
      let visible = (rawSlot["desktopWidgetVisible"] as? Bool) ?? false
      let alwaysOnTop = (rawSlot["desktopAlwaysOnTop"] as? Bool) ?? true

      parsedSlots.append(
        DesktopWidgetSlotState(
          slotId: slotId,
          name: slotName,
          kind: kind,
          photos: parsedPhotos,
          birthdays: parsedBirthdays,
          showUpcomingList: showUpcomingList,
          currentIndex: safeIndex,
          showTitle: showTitle,
          showCounter: showCounter,
          showControls: showControls,
          showVideoBadge: showVideoBadge,
          sourceLabel: sourceLabel,
          themePreset: themePreset,
          accentColorHex: accentColorHex,
          fitMode: fitMode,
          cornerRadius: cornerRadius,
          borderWidth: borderWidth,
          backgroundOpacity: backgroundOpacity,
          frameWidth: frameWidth,
          frameHeight: frameHeight,
          tapAction: tapAction,
          isFrameVisible: visible,
          alwaysOnTop: alwaysOnTop
        )
      )
    }

    if parsedSlots.isEmpty {
      parsedSlots.append(
        DesktopWidgetSlotState(
          slotId: defaultSlotId,
          name: "Widget 1",
          kind: "media",
          photos: [],
          birthdays: [],
          showUpcomingList: true,
          currentIndex: 0,
          showTitle: true,
          sourceLabel: "Worship Chat",
          isFrameVisible: false,
          alwaysOnTop: true
        )
      )
    }

    let resolvedSelected: String = {
      if let candidate = selectedSlotId?.trimmingCharacters(in: .whitespacesAndNewlines),
         !candidate.isEmpty,
         parsedSlots.contains(where: { $0.slotId == candidate }) {
        return candidate
      }
      if parsedSlots.contains(where: { $0.slotId == self.selectedSlotId }) {
        return self.selectedSlotId
      }
      return parsedSlots[0].slotId
    }()

    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.slots = parsedSlots
      self.selectedSlotId = resolvedSelected
      self.refreshViews()
    }
  }

  func setDesktopOptions(slotId: String? = nil, visible: Bool?, alwaysOnTop: Bool?) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      let targetId = self.resolveSlotId(slotId)
      if let idx = self.slots.firstIndex(where: { $0.slotId == targetId }) {
        if let v = visible {
          self.slots[idx].isFrameVisible = v
        }
        if let pin = alwaysOnTop {
          self.slots[idx].alwaysOnTop = pin
        }
      }
      self.refreshViews()
    }
  }

  func statusSnapshot() -> [String: Any] {
    var slotIndexes: [String: Int] = [:]
    var slotVisible: [String: Bool] = [:]
    var slotPins: [String: Bool] = [:]
    var visibleCount = 0
    for s in slots {
      slotIndexes[s.slotId] = s.currentIndex
      slotVisible[s.slotId] = s.isFrameVisible
      slotPins[s.slotId] = s.alwaysOnTop
      if s.isFrameVisible { visibleCount += 1 }
    }
    let active = selectedSlot()
    return [
      "installedCount": visibleCount,
      "canPin": true,
      "currentIndex": active.currentIndex,
      "desktopSupported": true,
      "desktopVisible": active.isFrameVisible,
      "desktopAlwaysOnTop": active.alwaysOnTop,
      "slotIndexes": slotIndexes,
      "slotDesktopVisible": slotVisible,
      "slotDesktopAlwaysOnTop": slotPins,
    ]
  }

  // MARK: - Actions from Floating Cards or Menu Bar

  func emitAction(_ action: String, slotId: String? = nil) {
    let targetId = resolveSlotId(slotId)
    let slot = slotForId(targetId)
    var args: [String: Any] = [
      "action": action,
      "slotId": slot.slotId,
      "visible": slot.isFrameVisible,
      "alwaysOnTop": slot.alwaysOnTop,
    ]
    if action == "open_settings" {
      args["openSettings"] = true
    } else if action == "open_birthdays" {
      args["openBirthdays"] = true
    }
    if slot.isBirthdayWidget {
      let todayList = slot.todayBirthdays()
      if !todayList.isEmpty {
        let idx = max(0, slot.currentIndex) % todayList.count
        let bday = todayList[idx]
        args["photoId"] = bday.id
        args["groupId"] = bday.groupId
        args["groupName"] = bday.groupName
        args["title"] = bday.celebrantName
        if bday.groupId.isEmpty && action == "open_gallery" {
          args["action"] = "open_birthdays"
          args["openBirthdays"] = true
        }
      } else if slot.birthdays.isEmpty && (action == "open_gallery" || action == "open_settings") {
        args["action"] = "open_settings"
        args["openSettings"] = true
      } else if action == "open_gallery" || action == "open_birthdays" {
        args["action"] = "open_birthdays"
        args["openBirthdays"] = true
      }
    } else if let item = slot.activePhoto() {
      args["photoId"] = item.id
      args["groupId"] = item.groupId
      args["groupName"] = item.groupName
      args["title"] = item.title
      args["mediaType"] = item.mediaType
    } else if action == "open_gallery" || action == "open_settings" {
      args["action"] = "open_settings"
      args["openSettings"] = true
    }
    if action == "open_gallery" || action == "open_settings" || action == "open_birthdays" {
      popover?.performClose(nil)
      NSApp.activate(ignoringOtherApps: true)
      if hostWindow?.isMiniaturized == true {
        hostWindow?.deminiaturize(nil)
      }
      hostWindow?.makeKeyAndOrderFront(nil)
    }
    eventsChannel?.invokeMethod("onDesktopWidgetAction", arguments: args)
  }

  func toggleFrameFromPopover() {
    let targetId = resolveSlotId(nil)
    guard let idx = slots.firstIndex(where: { $0.slotId == targetId }) else { return }
    let nextVisible = !slots[idx].isFrameVisible
    slots[idx].isFrameVisible = nextVisible
    refreshViews()
    emitAction(nextVisible ? "show" : "closed", slotId: targetId)
  }

  func togglePinFromPopover(slotId: String? = nil) {
    let targetId = resolveSlotId(slotId)
    guard let idx = slots.firstIndex(where: { $0.slotId == targetId }) else { return }
    slots[idx].alwaysOnTop.toggle()
    refreshViews()
    emitAction("toggle_pin", slotId: targetId)
  }

  func cyclePopoverSlot(delta: Int) {
    guard slots.count > 1 else { return }
    let currentPos = slots.firstIndex(where: { $0.slotId == selectedSlotId }) ?? 0
    let nextPos = ((currentPos + delta) % slots.count + slots.count) % slots.count
    selectedSlotId = slots[nextPos].slotId
    refreshViews()
  }

  // MARK: - Internal UI Management

  private func resolveSlotId(_ explicit: String?) -> String {
    if let s = explicit?.trimmingCharacters(in: .whitespacesAndNewlines),
       !s.isEmpty,
       slots.contains(where: { $0.slotId == s }) {
      return s
    }
    if slots.contains(where: { $0.slotId == selectedSlotId }) {
      return selectedSlotId
    }
    return slots[0].slotId
  }

  private func slotForId(_ slotId: String) -> DesktopWidgetSlotState {
    return slots.first(where: { $0.slotId == slotId }) ?? slots[0]
  }

  func selectedSlot() -> DesktopWidgetSlotState {
    return slotForId(selectedSlotId)
  }

  private func ensureMenuBarItem() {
    if statusItem != nil { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let button = item.button {
      if #available(macOS 11.0, *) {
        button.image = NSImage(
          systemSymbolName: "photo.on.rectangle.angled",
          accessibilityDescription: "Worship Chat Widget"
        )
      }
      button.image?.isTemplate = true
      button.toolTip = "Worship Chat Desktop Widget"
      button.target = self
      button.action = #selector(togglePopover(_:))
    }
    self.statusItem = item

    let vc = DesktopWidgetPopoverController(manager: self)
    let pop = NSPopover()
    pop.behavior = .transient
    pop.contentViewController = vc
    pop.contentSize = NSSize(width: 264, height: 374)
    self.popover = pop
    self.popoverVC = vc
  }

  @objc private func togglePopover(_ sender: Any?) {
    guard let button = statusItem?.button, let pop = popover else { return }
    if pop.isShown {
      pop.performClose(sender)
    } else {
      refreshViews()
      pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
      NSApp.activate(ignoringOtherApps: true)
    }
  }

  private func originKeys(for slotId: String) -> (xKey: String, yKey: String) {
    if slotId == defaultSlotId {
      return (legacyDefaultsOriginXKey, legacyDefaultsOriginYKey)
    }
    return ("worship_desktop_widget_origin_x_\(slotId)", "worship_desktop_widget_origin_y_\(slotId)")
  }

  private func ensurePanel(for slot: DesktopWidgetSlotState, slotIndex: Int) -> (panel: DesktopFloatingWidgetPanel, cardView: DesktopWidgetCardView) {
    let targetSize = NSSize(
      width: CGFloat(max(160.0, min(560.0, slot.frameWidth))),
      height: CGFloat(max(160.0, min(560.0, slot.frameHeight)))
    )
    if let existing = panelsBySlotId[slot.slotId] {
      let currentFrame = existing.panel.frame
      if abs(currentFrame.width - targetSize.width) > 0.5 || abs(currentFrame.height - targetSize.height) > 0.5 {
        let topY = currentFrame.maxY
        let nextFrame = NSRect(
          x: currentFrame.origin.x,
          y: topY - targetSize.height,
          width: targetSize.width,
          height: targetSize.height
        )
        existing.panel.setFrame(nextFrame, display: true)
        existing.cardView.frame = NSRect(origin: .zero, size: targetSize)
      }
      return existing
    }
    let size = targetSize
    let keys = originKeys(for: slot.slotId)
    let savedX = UserDefaults.standard.object(forKey: keys.xKey) as? Double
    let savedY = UserDefaults.standard.object(forKey: keys.yKey) as? Double

    let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 100, y: 100, width: 1200, height: 800)
    let stagger = CGFloat((slotIndex % 5) * 34)
    var origin = NSPoint(
      x: max(visibleFrame.minX + 16, visibleFrame.maxX - size.width - 28 - stagger),
      y: max(visibleFrame.minY + 16, visibleFrame.maxY - size.height - 42 - stagger)
    )
    if let sx = savedX, let sy = savedY {
      let candidate = NSRect(x: sx, y: sy, width: size.width, height: size.height)
      if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(candidate) }) {
        origin = candidate.origin
      }
    }

    let p = DesktopFloatingWidgetPanel(
      contentRect: NSRect(origin: origin, size: size),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    p.isMovableByWindowBackground = false
    p.hidesOnDeactivate = false
    let slotId = slot.slotId
    p.onMovedOrigin = { pt in
      UserDefaults.standard.set(Double(pt.x), forKey: keys.xKey)
      UserDefaults.standard.set(Double(pt.y), forKey: keys.yKey)
    }

    let view = DesktopWidgetCardView(
      frame: NSRect(origin: .zero, size: size),
      manager: self,
      slotId: slotId,
      isPopoverMode: false
    )
    view.autoresizingMask = [.width, .height]
    p.contentView = view
    let entry = (panel: p, cardView: view)
    panelsBySlotId[slotId] = entry
    return entry
  }

  private func refreshViews() {
    let validSlotIds = Set(slots.map { $0.slotId })
    for (existingId, entry) in panelsBySlotId where !validSlotIds.contains(existingId) {
      entry.panel.orderOut(nil)
      panelsBySlotId.removeValue(forKey: existingId)
    }

    let selectedIdx = slots.firstIndex(where: { $0.slotId == selectedSlotId }) ?? 0
    let activeSlot = slots[selectedIdx]
    let todayCount = activeSlot.todayBirthdays().count
    let activeCounter = activeSlot.isBirthdayWidget
      ? (todayCount > 1 ? "\((max(0, activeSlot.currentIndex) % todayCount) + 1) / \(todayCount)" : "")
      : (activeSlot.itemCount > 1
          ? "\(activeSlot.currentIndex + 1) / \(activeSlot.itemCount)"
          : "")

    if let button = statusItem?.button {
      let label: String = {
        if activeSlot.isBirthdayWidget {
          let today = activeSlot.todayBirthdays()
          if !today.isEmpty {
            return today[max(0, activeSlot.currentIndex) % today.count].celebrantName
          }
          return "No Birthday Today"
        }
        let photoTitle = activeSlot.activePhoto()?.title ?? ""
        return photoTitle.isEmpty ? activeSlot.sourceLabel : photoTitle
      }()
      button.toolTip = activeSlot.itemCount > 0
        ? "Worship Chat • \(activeSlot.name): \(label)"
        : "Worship Chat Desktop Widget"
    }

    popoverVC?.applyState(
      slot: activeSlot,
      slotPositionText: slots.count > 1 ? "\(selectedIdx + 1)/\(slots.count)" : nil,
      counterText: activeCounter
    )

    for (idx, slot) in slots.enumerated() {
      if slot.isFrameVisible {
        let entry = ensurePanel(for: slot, slotIndex: idx)
        applyPanelWindowLevel(entry.panel, alwaysOnTop: slot.alwaysOnTop)
        let bdayTodayCount = slot.todayBirthdays().count
        let counter = slot.isBirthdayWidget
          ? (bdayTodayCount > 1 ? "\((max(0, slot.currentIndex) % bdayTodayCount) + 1) / \(bdayTodayCount)" : "")
          : (slot.itemCount > 1
              ? "\(slot.currentIndex + 1) / \(slot.itemCount)"
              : "")
        entry.cardView.applyState(
          slot: slot,
          counterText: counter
        )
        entry.panel.orderFrontRegardless()
      } else if let entry = panelsBySlotId[slot.slotId] {
        entry.cardView.stopVideo()
        entry.panel.orderOut(nil)
      }
    }
  }

  private func applyPanelWindowLevel(_ panel: DesktopFloatingWidgetPanel, alwaysOnTop: Bool) {
    if alwaysOnTop {
      panel.level = .floating
      panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    } else {
      let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
      panel.level = NSWindow.Level(rawValue: desktopLevel)
      panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]
    }
  }
}

// MARK: - Borderless Non-Activating Panel

private final class DesktopFloatingWidgetPanel: NSPanel {
  var onMovedOrigin: ((NSPoint) -> Void)?

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  override func setFrameOrigin(_ point: NSPoint) {
    super.setFrameOrigin(point)
    onMovedOrigin?(point)
  }

  override func mouseUp(with event: NSEvent) {
    super.mouseUp(with: event)
    onMovedOrigin?(frame.origin)
  }
}

// MARK: - Reusable Photo Card Surface (Used in both Floating Panel & Popover)

private final class DesktopWidgetCardView: NSView {
  private weak var manager: DesktopPhotoWidgetManager?
  private let isPopoverMode: Bool
  private var currentSlotId: String
  private var currentFitMode: String = "cover"
  private var currentTapAction: String = "open_settings"
  private var currentIsEmpty: Bool = false
  private var dragStartScreenPoint: NSPoint = .zero
  private var dragStartWindowOrigin: NSPoint = .zero
  private var didDragWindow: Bool = false
  private var isTrackingCardMouse: Bool = false

  private let imageView = NSImageView()
  private let videoContainer = NSView()
  private var videoPlayer: AVQueuePlayer?
  private var videoLooper: AVPlayerLooper?
  private var videoLayer: AVPlayerLayer?
  private var currentVideoPath: String?

  private let videoBadgeContainer = NSView()
  private let videoBadgeLabel = NSTextField(labelWithString: "▶ VIDEO")

  private let birthdayContainer = NSView()
  private let birthdayBadgeLabel = NSTextField(labelWithString: "BIRTHDAYS")
  private let birthdayAvatarView = NSImageView()
  private let birthdayNameLabel = NSTextField(labelWithString: "")
  private let birthdayDateLabel = NSTextField(labelWithString: "")
  private let birthdayUpcoming1 = NSTextField(labelWithString: "")
  private let birthdayUpcoming2 = NSTextField(labelWithString: "")

  private let emptyLabel = NSTextField(labelWithString: "No Photos Pinned\nClick to pick a photo or bookmark")
  private let scrimView = DesktopGradientView()
  private let titleLabel = NSTextField(labelWithString: "")
  private let subtitleLabel = NSTextField(labelWithString: "")

  private let prevButton = NSButton()
  private let shuffleButton = NSButton()
  private let nextButton = NSButton()
  private let pinButton = NSButton()
  private let closeButton = NSButton()
  private let controlsRow = NSStackView()
  private let topControlsRow = NSStackView()

  init(
    frame: NSRect,
    manager: DesktopPhotoWidgetManager,
    slotId: String = "default",
    isPopoverMode: Bool = false
  ) {
    self.manager = manager
    self.currentSlotId = slotId
    self.isPopoverMode = isPopoverMode
    super.init(frame: frame)
    setupUI()
  }

  deinit {
    stopVideo()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    videoLayer?.frame = videoContainer.bounds
    CATransaction.commit()
  }

  func stopVideo() {
    videoPlayer?.pause()
    videoLooper?.disableLooping()
    videoLooper = nil
    videoPlayer = nil
    videoLayer?.removeFromSuperlayer()
    videoLayer = nil
    currentVideoPath = nil
    videoContainer.isHidden = true
  }

  private func playVideoIfNeeded(path: String, fitMode: String) {
    guard !isPopoverMode, !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
      stopVideo()
      return
    }
    let gravity: AVLayerVideoGravity = fitMode == "contain" ? .resizeAspect : .resizeAspectFill
    if currentVideoPath == path && videoPlayer != nil {
      videoContainer.isHidden = false
      videoLayer?.videoGravity = gravity
      videoPlayer?.play()
      return
    }
    stopVideo()
    let item = AVPlayerItem(url: URL(fileURLWithPath: path))
    let queue = AVQueuePlayer(items: [item])
    queue.isMuted = true
    queue.volume = 0.0
    queue.actionAtItemEnd = .none
    let looper = AVPlayerLooper(player: queue, templateItem: item)
    let pLayer = AVPlayerLayer(player: queue)
    pLayer.videoGravity = gravity
    pLayer.frame = videoContainer.bounds
    videoContainer.layer?.addSublayer(pLayer)
    videoContainer.isHidden = false
    self.videoPlayer = queue
    self.videoLooper = looper
    self.videoLayer = pLayer
    self.currentVideoPath = path
    queue.play()
  }

  private func setupUI() {
    wantsLayer = true
    layer?.backgroundColor = NSColor(calibratedRed: 0.086, green: 0.078, blue: 0.149, alpha: 1.0).cgColor
    layer?.cornerRadius = isPopoverMode ? 14 : 20
    layer?.masksToBounds = true
    layer?.borderWidth = 1.2
    layer?.borderColor = NSColor(calibratedRed: 1.0, green: 0.176, blue: 0.471, alpha: 0.42).cgColor

    imageView.translatesAutoresizingMaskIntoConstraints = false
    imageView.imageScaling = .scaleNone
    imageView.wantsLayer = true
    imageView.layer?.contentsGravity = .resizeAspectFill
    imageView.layer?.masksToBounds = true
    addSubview(imageView)

    videoContainer.translatesAutoresizingMaskIntoConstraints = false
    videoContainer.wantsLayer = true
    videoContainer.layer?.masksToBounds = true
    videoContainer.isHidden = true
    addSubview(videoContainer)

    videoBadgeContainer.translatesAutoresizingMaskIntoConstraints = false
    videoBadgeContainer.wantsLayer = true
    videoBadgeContainer.layer?.backgroundColor = NSColor(calibratedRed: 0.059, green: 0.055, blue: 0.09, alpha: 0.82).cgColor
    videoBadgeContainer.layer?.cornerRadius = 8
    videoBadgeContainer.layer?.borderWidth = 0.8
    videoBadgeContainer.layer?.borderColor = NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 0.55).cgColor
    videoBadgeContainer.isHidden = true
    addSubview(videoBadgeContainer)

    videoBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
    videoBadgeLabel.textColor = NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 1.0)
    videoBadgeLabel.font = NSFont.systemFont(ofSize: 9.5, weight: .bold)
    videoBadgeContainer.addSubview(videoBadgeLabel)

    birthdayContainer.translatesAutoresizingMaskIntoConstraints = false
    birthdayContainer.wantsLayer = true
    birthdayContainer.layer?.backgroundColor = NSColor(calibratedRed: 0.086, green: 0.078, blue: 0.149, alpha: 1.0).cgColor
    birthdayContainer.isHidden = true
    addSubview(birthdayContainer)

    birthdayBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
    birthdayBadgeLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .bold)
    birthdayBadgeLabel.textColor = NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 1.0)
    birthdayBadgeLabel.lineBreakMode = .byTruncatingTail
    birthdayBadgeLabel.maximumNumberOfLines = 1
    birthdayContainer.addSubview(birthdayBadgeLabel)

    birthdayAvatarView.translatesAutoresizingMaskIntoConstraints = false
    birthdayAvatarView.imageScaling = .scaleNone
    birthdayAvatarView.wantsLayer = true
    birthdayAvatarView.layer?.contentsGravity = .resizeAspectFill
    birthdayAvatarView.layer?.cornerRadius = 16
    birthdayAvatarView.layer?.masksToBounds = true
    birthdayAvatarView.layer?.borderWidth = 1.5
    birthdayAvatarView.layer?.borderColor = NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 0.72).cgColor
    birthdayContainer.addSubview(birthdayAvatarView)

    birthdayNameLabel.translatesAutoresizingMaskIntoConstraints = false
    birthdayNameLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .bold)
    birthdayNameLabel.textColor = .white
    birthdayNameLabel.alignment = .center
    birthdayNameLabel.lineBreakMode = .byTruncatingTail
    birthdayNameLabel.maximumNumberOfLines = 2
    birthdayContainer.addSubview(birthdayNameLabel)

    birthdayDateLabel.translatesAutoresizingMaskIntoConstraints = false
    birthdayDateLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
    birthdayDateLabel.textColor = NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.616, alpha: 1.0)
    birthdayDateLabel.alignment = .center
    birthdayDateLabel.lineBreakMode = .byTruncatingTail
    birthdayDateLabel.maximumNumberOfLines = 1
    birthdayContainer.addSubview(birthdayDateLabel)

    for lbl in [birthdayUpcoming1, birthdayUpcoming2] {
      lbl.translatesAutoresizingMaskIntoConstraints = false
      lbl.font = NSFont.systemFont(ofSize: 10, weight: .medium)
      lbl.textColor = NSColor(white: 0.82, alpha: 1.0)
      lbl.lineBreakMode = .byTruncatingTail
      lbl.maximumNumberOfLines = 1
      birthdayContainer.addSubview(lbl)
    }

    if isPopoverMode {
      let cardClick = NSClickGestureRecognizer(target: self, action: #selector(handlePhotoClicked))
      addGestureRecognizer(cardClick)
    }

    emptyLabel.translatesAutoresizingMaskIntoConstraints = false
    emptyLabel.alignment = .center
    emptyLabel.maximumNumberOfLines = 3
    emptyLabel.textColor = NSColor(white: 0.78, alpha: 1.0)
    emptyLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)
    addSubview(emptyLabel)

    scrimView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(scrimView)

    titleLabel.translatesAutoresizingMaskIntoConstraints = false
    titleLabel.textColor = .white
    titleLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .bold)
    titleLabel.lineBreakMode = .byTruncatingTail
    titleLabel.maximumNumberOfLines = 1
    scrimView.addSubview(titleLabel)

    subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
    subtitleLabel.textColor = NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 1.0)
    subtitleLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
    subtitleLabel.lineBreakMode = .byTruncatingTail
    subtitleLabel.maximumNumberOfLines = 1
    scrimView.addSubview(subtitleLabel)

    configureCircleButton(prevButton, symbol: "chevron.left", tooltip: "Previous", action: #selector(onPrev))
    configureCircleButton(shuffleButton, symbol: "shuffle", tooltip: "Shuffle", action: #selector(onShuffle), tint: NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 1.0))
    configureCircleButton(nextButton, symbol: "chevron.right", tooltip: "Next", action: #selector(onNext))

    controlsRow.orientation = .horizontal
    controlsRow.spacing = 5
    controlsRow.translatesAutoresizingMaskIntoConstraints = false
    controlsRow.addArrangedSubview(prevButton)
    controlsRow.addArrangedSubview(shuffleButton)
    controlsRow.addArrangedSubview(nextButton)
    scrimView.addSubview(controlsRow)

    topControlsRow.orientation = .horizontal
    topControlsRow.spacing = 6
    topControlsRow.translatesAutoresizingMaskIntoConstraints = false
    if !isPopoverMode {
      configureCircleButton(pinButton, symbol: "pin.fill", tooltip: "Toggle Always on Top", action: #selector(onTogglePin))
      configureCircleButton(closeButton, symbol: "xmark", tooltip: "Hide Desktop Widget", action: #selector(onClose))
      topControlsRow.addArrangedSubview(pinButton)
      topControlsRow.addArrangedSubview(closeButton)
    }
    addSubview(topControlsRow)

    NSLayoutConstraint.activate([
      imageView.topAnchor.constraint(equalTo: topAnchor),
      imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
      imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
      imageView.trailingAnchor.constraint(equalTo: trailingAnchor),

      videoContainer.topAnchor.constraint(equalTo: topAnchor),
      videoContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
      videoContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      videoContainer.trailingAnchor.constraint(equalTo: trailingAnchor),

      videoBadgeContainer.topAnchor.constraint(equalTo: topAnchor, constant: 10),
      videoBadgeContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      videoBadgeLabel.topAnchor.constraint(equalTo: videoBadgeContainer.topAnchor, constant: 3),
      videoBadgeLabel.bottomAnchor.constraint(equalTo: videoBadgeContainer.bottomAnchor, constant: -3),
      videoBadgeLabel.leadingAnchor.constraint(equalTo: videoBadgeContainer.leadingAnchor, constant: 7),
      videoBadgeLabel.trailingAnchor.constraint(equalTo: videoBadgeContainer.trailingAnchor, constant: -7),

      birthdayContainer.topAnchor.constraint(equalTo: topAnchor),
      birthdayContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
      birthdayContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
      birthdayContainer.trailingAnchor.constraint(equalTo: trailingAnchor),

      birthdayBadgeLabel.topAnchor.constraint(equalTo: birthdayContainer.topAnchor, constant: 14),
      birthdayBadgeLabel.leadingAnchor.constraint(equalTo: birthdayContainer.leadingAnchor, constant: 12),
      birthdayBadgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: birthdayContainer.trailingAnchor, constant: -70),

      birthdayAvatarView.topAnchor.constraint(equalTo: birthdayBadgeLabel.bottomAnchor, constant: 10),
      birthdayAvatarView.centerXAnchor.constraint(equalTo: birthdayContainer.centerXAnchor),
      birthdayAvatarView.widthAnchor.constraint(equalToConstant: isPopoverMode ? 72 : 84),
      birthdayAvatarView.heightAnchor.constraint(equalToConstant: isPopoverMode ? 72 : 84),

      birthdayNameLabel.topAnchor.constraint(equalTo: birthdayAvatarView.bottomAnchor, constant: 8),
      birthdayNameLabel.leadingAnchor.constraint(equalTo: birthdayContainer.leadingAnchor, constant: 12),
      birthdayNameLabel.trailingAnchor.constraint(equalTo: birthdayContainer.trailingAnchor, constant: -12),

      birthdayDateLabel.topAnchor.constraint(equalTo: birthdayNameLabel.bottomAnchor, constant: 2),
      birthdayDateLabel.leadingAnchor.constraint(equalTo: birthdayContainer.leadingAnchor, constant: 12),
      birthdayDateLabel.trailingAnchor.constraint(equalTo: birthdayContainer.trailingAnchor, constant: -12),

      birthdayUpcoming1.topAnchor.constraint(equalTo: birthdayDateLabel.bottomAnchor, constant: 10),
      birthdayUpcoming1.leadingAnchor.constraint(equalTo: birthdayContainer.leadingAnchor, constant: 12),
      birthdayUpcoming1.trailingAnchor.constraint(equalTo: birthdayContainer.trailingAnchor, constant: -12),

      birthdayUpcoming2.topAnchor.constraint(equalTo: birthdayUpcoming1.bottomAnchor, constant: 3),
      birthdayUpcoming2.leadingAnchor.constraint(equalTo: birthdayContainer.leadingAnchor, constant: 12),
      birthdayUpcoming2.trailingAnchor.constraint(equalTo: birthdayContainer.trailingAnchor, constant: -12),

      emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
      emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
      emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
      emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),

      topControlsRow.topAnchor.constraint(equalTo: topAnchor, constant: 10),
      topControlsRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),

      scrimView.leadingAnchor.constraint(equalTo: leadingAnchor),
      scrimView.trailingAnchor.constraint(equalTo: trailingAnchor),
      scrimView.bottomAnchor.constraint(equalTo: bottomAnchor),

      controlsRow.trailingAnchor.constraint(equalTo: scrimView.trailingAnchor, constant: -10),
      controlsRow.bottomAnchor.constraint(equalTo: scrimView.bottomAnchor, constant: -10),
      controlsRow.topAnchor.constraint(greaterThanOrEqualTo: scrimView.topAnchor, constant: 18),

      titleLabel.leadingAnchor.constraint(equalTo: scrimView.leadingAnchor, constant: 12),
      titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: controlsRow.leadingAnchor, constant: -8),
      titleLabel.topAnchor.constraint(equalTo: scrimView.topAnchor, constant: 18),

      subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
      subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: controlsRow.leadingAnchor, constant: -8),
      subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 1),
      subtitleLabel.bottomAnchor.constraint(equalTo: scrimView.bottomAnchor, constant: -10),
    ])
  }

  private func configureCircleButton(
    _ btn: NSButton,
    symbol: String,
    tooltip: String,
    action: Selector,
    tint: NSColor = .white
  ) {
    btn.translatesAutoresizingMaskIntoConstraints = false
    btn.isBordered = false
    btn.wantsLayer = true
    btn.layer?.backgroundColor = NSColor(calibratedRed: 0.086, green: 0.078, blue: 0.149, alpha: 0.72).cgColor
    btn.layer?.cornerRadius = 13
    btn.layer?.borderWidth = 0.9
    btn.layer?.borderColor = NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 0.45).cgColor
    if #available(macOS 11.0, *) {
      let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
      btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?.withSymbolConfiguration(config)
    }
    btn.contentTintColor = tint
    btn.toolTip = tooltip
    btn.target = self
    btn.action = action
    NSLayoutConstraint.activate([
      btn.widthAnchor.constraint(equalToConstant: 26),
      btn.heightAnchor.constraint(equalToConstant: 26),
    ])
  }

  func applyState(
    slot: DesktopWidgetSlotState,
    counterText: String
  ) {
    self.currentSlotId = slot.slotId
    self.currentFitMode = slot.fitMode
    self.currentTapAction = slot.tapAction

    let accent = parseDesktopHexColor(
      slot.accentColorHex,
      fallback: NSColor(calibratedRed: 1.0, green: 0.176, blue: 0.471, alpha: 1.0)
    )
    let bgColor = desktopThemeBackgroundColor(preset: slot.themePreset, opacity: slot.backgroundOpacity)
    layer?.backgroundColor = bgColor.cgColor
    layer?.cornerRadius = isPopoverMode ? CGFloat(min(14.0, slot.cornerRadius)) : CGFloat(slot.cornerRadius)
    layer?.borderWidth = isPopoverMode ? min(1.2, CGFloat(slot.borderWidth)) : CGFloat(slot.borderWidth)
    layer?.borderColor = slot.borderWidth <= 0.05
      ? NSColor.clear.cgColor
      : accent.withAlphaComponent(0.65).cgColor
    birthdayContainer.layer?.backgroundColor = bgColor.cgColor

    for btn in [prevButton, nextButton, closeButton] {
      btn.layer?.borderColor = accent.withAlphaComponent(0.55).cgColor
    }
    shuffleButton.contentTintColor = accent
    shuffleButton.layer?.borderColor = accent.withAlphaComponent(0.65).cgColor
    subtitleLabel.textColor = accent
    birthdayAvatarView.layer?.borderColor = accent.withAlphaComponent(0.8).cgColor

    let alwaysOnTop = slot.alwaysOnTop
    if #available(macOS 11.0, *), !isPopoverMode {
      let sym = alwaysOnTop ? "pin.fill" : "pin.slash"
      let config = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
      pinButton.image = NSImage(systemSymbolName: sym, accessibilityDescription: "Pin Mode")?.withSymbolConfiguration(config)
      pinButton.contentTintColor = alwaysOnTop ? accent : NSColor(white: 0.75, alpha: 1.0)
      pinButton.toolTip = alwaysOnTop ? "Pinned Always on Top (click for Desktop layer)" : "Pinned to Desktop Layer (click for Always on Top)"
    }

    if slot.isBirthdayWidget {
      stopVideo()
      birthdayContainer.isHidden = true
      videoBadgeContainer.isHidden = true
      shuffleButton.isHidden = true

      let todayList = slot.todayBirthdays()
      guard !todayList.isEmpty else {
        currentIsEmpty = slot.birthdays.isEmpty
        imageView.isHidden = true
        imageView.image = nil
        imageView.layer?.contents = nil
        emptyLabel.isHidden = false
        emptyLabel.stringValue = "No Birthday Today"
        controlsRow.isHidden = true
        scrimView.isHidden = true
        titleLabel.isHidden = true
        subtitleLabel.isHidden = true
        return
      }

      currentIsEmpty = false
      let safeIdx = max(0, slot.currentIndex) % todayList.count
      let active = todayList[safeIdx]
      emptyLabel.isHidden = true
      imageView.isHidden = false
      imageView.layer?.contentsGravity = (slot.fitMode == "contain") ? .resizeAspect : .resizeAspectFill

      if !active.avatarPath.isEmpty,
         FileManager.default.fileExists(atPath: active.avatarPath),
         let img = NSImage(contentsOfFile: active.avatarPath) {
        imageView.image = img
        imageView.layer?.contents = img
      } else {
        imageView.image = NSApp.applicationIconImage
        imageView.layer?.contents = NSApp.applicationIconImage
      }

      let hasMultiple = todayList.count > 1 && slot.showControls
      controlsRow.isHidden = !hasMultiple
      let showBdayTitle = slot.showTitle
      let showBdayCounter = slot.showCounter && todayList.count > 1 && !counterText.isEmpty
      scrimView.isHidden = !hasMultiple && !showBdayTitle && !showBdayCounter
      titleLabel.isHidden = !showBdayTitle
      if showBdayTitle {
        titleLabel.stringValue = active.celebrantName.isEmpty ? slot.name : active.celebrantName
      }
      subtitleLabel.isHidden = !showBdayTitle && !showBdayCounter
      if showBdayTitle && showBdayCounter {
        subtitleLabel.stringValue = "🎂 Birthday Today • \(counterText)"
      } else if showBdayTitle {
        subtitleLabel.stringValue = "🎂 Birthday Today"
      } else if showBdayCounter {
        subtitleLabel.stringValue = counterText
      }
      return
    }

    birthdayContainer.isHidden = true
    shuffleButton.isHidden = false
    imageView.layer?.contentsGravity = (slot.fitMode == "contain") ? .resizeAspect : .resizeAspectFill
    let photo = slot.activePhoto()
    if let photo = photo, let img = NSImage(contentsOfFile: photo.path) {
      currentIsEmpty = false
      imageView.isHidden = false
      emptyLabel.isHidden = true
      imageView.image = img
      imageView.layer?.contents = img
      videoBadgeContainer.isHidden = !(photo.isVideo && slot.showVideoBadge)
      if photo.isVideo && !photo.videoPath.isEmpty {
        playVideoIfNeeded(path: photo.videoPath, fitMode: slot.fitMode)
      } else {
        stopVideo()
      }
    } else if let photo = photo, photo.isVideo, !photo.videoPath.isEmpty,
              FileManager.default.fileExists(atPath: photo.videoPath) {
      currentIsEmpty = false
      imageView.isHidden = true
      emptyLabel.isHidden = true
      imageView.image = nil
      imageView.layer?.contents = nil
      videoBadgeContainer.isHidden = !slot.showVideoBadge
      playVideoIfNeeded(path: photo.videoPath, fitMode: slot.fitMode)
    } else {
      currentIsEmpty = true
      stopVideo()
      imageView.isHidden = true
      videoBadgeContainer.isHidden = true
      emptyLabel.isHidden = false
      emptyLabel.stringValue = slot.isVideoWidget
        ? "\(slot.name)\nClick to add a single video"
        : "\(slot.name)\nClick to add photos, bookmark, or gallery"
      imageView.image = nil
      imageView.layer?.contents = nil
    }

    let hasMultiple = slot.photos.count > 1
    let showControls = slot.showControls && hasMultiple
    let showTitle = slot.showTitle
    let showCounter = slot.showCounter && !counterText.isEmpty
    controlsRow.isHidden = !showControls
    let hasPhoto = photo != nil
    scrimView.isHidden = !hasPhoto || (!showTitle && !showCounter && !showControls)

    if let photo = photo {
      if showTitle {
        titleLabel.isHidden = false
        titleLabel.stringValue = photo.title.isEmpty ? slot.sourceLabel : photo.title
      } else {
        titleLabel.isHidden = true
      }
      var subParts: [String] = []
      if showTitle && !photo.subtitle.isEmpty {
        subParts.append(photo.subtitle)
      }
      if showCounter && !counterText.isEmpty {
        subParts.append(counterText)
      }
      let sub = subParts.joined(separator: " • ")
      subtitleLabel.stringValue = sub
      subtitleLabel.isHidden = sub.isEmpty
    } else {
      titleLabel.isHidden = true
      subtitleLabel.isHidden = true
    }
  }

  override var mouseDownCanMoveWindow: Bool { false }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    if hit is NSButton { return hit }
    return self
  }

  override func mouseDown(with event: NSEvent) {
    if isPopoverMode {
      super.mouseDown(with: event)
      return
    }
    dragStartScreenPoint = NSEvent.mouseLocation
    dragStartWindowOrigin = window?.frame.origin ?? .zero
    didDragWindow = false
    isTrackingCardMouse = true
  }

  override func mouseDragged(with event: NSEvent) {
    if isPopoverMode || !isTrackingCardMouse {
      super.mouseDragged(with: event)
      return
    }
    let current = NSEvent.mouseLocation
    let dx = current.x - dragStartScreenPoint.x
    let dy = current.y - dragStartScreenPoint.y
    if !didDragWindow && hypot(dx, dy) > 4.0 {
      didDragWindow = true
    }
    if didDragWindow {
      window?.setFrameOrigin(
        NSPoint(
          x: dragStartWindowOrigin.x + dx,
          y: dragStartWindowOrigin.y + dy
        )
      )
    }
  }

  override func mouseUp(with event: NSEvent) {
    if isPopoverMode {
      super.mouseUp(with: event)
      return
    }
    let wasTracking = isTrackingCardMouse
    let dragged = didDragWindow
    isTrackingCardMouse = false
    didDragWindow = false
    if wasTracking && !dragged {
      handlePhotoClicked()
    }
  }

  @objc private func handlePhotoClicked() {
    if currentIsEmpty {
      manager?.emitAction("open_settings", slotId: currentSlotId)
      return
    }
    switch currentTapAction {
    case "none":
      return
    case "next_item":
      manager?.emitAction("next", slotId: currentSlotId)
    case "open_settings":
      manager?.emitAction("open_settings", slotId: currentSlotId)
    case "open_birthdays":
      manager?.emitAction("open_birthdays", slotId: currentSlotId)
    default:
      manager?.emitAction("open_gallery", slotId: currentSlotId)
    }
  }

  @objc private func onPrev() {
    manager?.emitAction("prev", slotId: currentSlotId)
  }

  @objc private func onShuffle() {
    manager?.emitAction("shuffle", slotId: currentSlotId)
  }

  @objc private func onNext() {
    manager?.emitAction("next", slotId: currentSlotId)
  }

  @objc private func onTogglePin() {
    manager?.togglePinFromPopover(slotId: currentSlotId)
  }

  @objc private func onClose() {
    manager?.setDesktopOptions(slotId: currentSlotId, visible: false, alwaysOnTop: nil)
    manager?.emitAction("closed", slotId: currentSlotId)
  }
}

private final class DesktopGradientView: NSView {
  private let gradientLayer = CAGradientLayer()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    gradientLayer.colors = [
      NSColor(calibratedRed: 0.059, green: 0.055, blue: 0.09, alpha: 0.0).cgColor,
      NSColor(calibratedRed: 0.059, green: 0.055, blue: 0.09, alpha: 0.75).cgColor,
      NSColor(calibratedRed: 0.059, green: 0.055, blue: 0.09, alpha: 0.94).cgColor,
    ]
    gradientLayer.locations = [0.0, 0.45, 1.0]
    layer?.addSublayer(gradientLayer)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layout() {
    super.layout()
    gradientLayer.frame = bounds
  }
}

// MARK: - Menu Bar Popover Controller

private final class DesktopWidgetPopoverController: NSViewController {
  private weak var manager: DesktopPhotoWidgetManager?
  private var cardView: DesktopWidgetCardView!
  private let slotBar = NSStackView()
  private let slotPrevBtn = NSButton()
  private let slotTitleLabel = NSTextField(labelWithString: "Widget 1")
  private let slotNextBtn = NSButton()
  private let frameToggleBtn = NSButton()
  private let pinToggleBtn = NSButton()
  private let openGalleryBtn = NSButton()

  init(manager: DesktopPhotoWidgetManager) {
    self.manager = manager
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func loadView() {
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 264, height: 374))
    container.wantsLayer = true
    container.layer?.backgroundColor = NSColor(calibratedRed: 0.067, green: 0.06, blue: 0.115, alpha: 1.0).cgColor

    slotPrevBtn.title = "‹"
    slotPrevBtn.bezelStyle = .rounded
    slotPrevBtn.target = self
    slotPrevBtn.action = #selector(onPrevSlot)

    slotNextBtn.title = "›"
    slotNextBtn.bezelStyle = .rounded
    slotNextBtn.target = self
    slotNextBtn.action = #selector(onNextSlot)

    slotTitleLabel.alignment = .center
    slotTitleLabel.textColor = .white
    slotTitleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .bold)

    slotBar.orientation = .horizontal
    slotBar.spacing = 6
    slotBar.translatesAutoresizingMaskIntoConstraints = false
    slotBar.addArrangedSubview(slotPrevBtn)
    slotBar.addArrangedSubview(slotTitleLabel)
    slotBar.addArrangedSubview(slotNextBtn)
    container.addSubview(slotBar)

    cardView = DesktopWidgetCardView(
      frame: NSRect(x: 12, y: 82, width: 240, height: 254),
      manager: manager!,
      isPopoverMode: true
    )
    cardView.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(cardView)

    let styleButton: (NSButton, String, Selector) -> Void = { btn, title, sel in
      btn.title = title
      btn.bezelStyle = .rounded
      btn.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
      btn.target = self
      btn.action = sel
      btn.translatesAutoresizingMaskIntoConstraints = false
    }

    styleButton(frameToggleBtn, "Show Desktop Frame", #selector(onToggleFrame))
    styleButton(pinToggleBtn, "On Top", #selector(onTogglePin))
    styleButton(openGalleryBtn, "Open Gallery", #selector(onOpenGallery))

    let topBtnRow = NSStackView(views: [frameToggleBtn, pinToggleBtn])
    topBtnRow.orientation = .horizontal
    topBtnRow.spacing = 6
    topBtnRow.distribution = .fillEqually
    topBtnRow.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(topBtnRow)
    container.addSubview(openGalleryBtn)

    NSLayoutConstraint.activate([
      slotBar.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
      slotBar.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
      slotBar.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
      slotBar.heightAnchor.constraint(equalToConstant: 24),

      cardView.topAnchor.constraint(equalTo: slotBar.bottomAnchor, constant: 6),
      cardView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
      cardView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
      cardView.bottomAnchor.constraint(equalTo: topBtnRow.topAnchor, constant: -10),

      topBtnRow.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
      topBtnRow.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
      topBtnRow.bottomAnchor.constraint(equalTo: openGalleryBtn.topAnchor, constant: -6),

      openGalleryBtn.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 12),
      openGalleryBtn.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
      openGalleryBtn.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12),
    ])

    self.view = container
  }

  func applyState(
    slot: DesktopWidgetSlotState,
    slotPositionText: String?,
    counterText: String
  ) {
    guard isViewLoaded else { return }
    let hasSwitcher = slotPositionText != nil
    slotBar.isHidden = !hasSwitcher
    slotTitleLabel.stringValue = hasSwitcher ? "\(slot.name) (\(slotPositionText!))" : slot.name
    cardView.applyState(
      slot: slot,
      counterText: counterText
    )
    frameToggleBtn.title = slot.isFrameVisible ? "Hide Frame" : "Show Frame"
    pinToggleBtn.title = slot.alwaysOnTop ? "On Top: ON" : "Desktop Pin"
    openGalleryBtn.title = slot.isBirthdayWidget
      ? "Open Celebration"
      : (slot.itemCount == 0
          ? "Configure Widget"
          : (slot.kind == "photo" ? "Widget Settings" : "Open Gallery"))
    openGalleryBtn.isEnabled = !slot.isBirthdayWidget || !slot.todayBirthdays().isEmpty || slot.birthdays.isEmpty
  }

  @objc private func onPrevSlot() {
    manager?.cyclePopoverSlot(delta: -1)
  }

  @objc private func onNextSlot() {
    manager?.cyclePopoverSlot(delta: 1)
  }

  @objc private func onToggleFrame() {
    manager?.toggleFrameFromPopover()
  }

  @objc private func onTogglePin() {
    manager?.togglePinFromPopover()
  }

  @objc private func onOpenGallery() {
    guard let manager = manager else { return }
    let active = manager.selectedSlot()
    manager.emitAction(
      active.kind == "photo" ? "open_settings" : "open_gallery",
      slotId: active.slotId
    )
  }
}
