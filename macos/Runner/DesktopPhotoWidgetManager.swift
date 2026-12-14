import Cocoa
import FlutterMacOS
import QuartzCore

struct DesktopWidgetPhotoItem {
  let id: String
  let path: String
  let title: String
  let subtitle: String
  let groupId: String
  let groupName: String
}

/// Manages the native macOS Floating Desktop Photo Widget (`NSPanel`) and
/// Top Menu Bar Quick Viewer (`NSStatusItem` + `NSPopover`), synchronized
/// bidirectionally with Flutter via [MethodChannel].
final class DesktopPhotoWidgetManager: NSObject {
  static let shared = DesktopPhotoWidgetManager()

  private let defaultsOriginXKey = "worship_desktop_widget_origin_x"
  private let defaultsOriginYKey = "worship_desktop_widget_origin_y"

  private weak var eventsChannel: FlutterMethodChannel?
  private weak var hostWindow: NSWindow?

  private var statusItem: NSStatusItem?
  private var popover: NSPopover?
  private var popoverVC: DesktopWidgetPopoverController?
  private var panel: DesktopFloatingWidgetPanel?
  private var cardView: DesktopWidgetCardView?

  private var photos: [DesktopWidgetPhotoItem] = []
  private var currentIndex: Int = 0
  private var showTitle: Bool = true
  private var sourceLabel: String = "Worship Chat"
  private(set) var isFrameVisible: Bool = false
  private(set) var alwaysOnTop: Bool = true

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
    var parsed: [DesktopWidgetPhotoItem] = []
    for raw in rawPhotos {
      let path = (raw["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { continue }
      parsed.append(
        DesktopWidgetPhotoItem(
          id: (raw["id"] as? String) ?? path,
          path: path,
          title: (raw["title"] as? String) ?? "",
          subtitle: (raw["subtitle"] as? String) ?? "",
          groupId: (raw["groupId"] as? String) ?? "",
          groupName: (raw["groupName"] as? String) ?? ""
        )
      )
    }

    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.photos = parsed
      if parsed.isEmpty {
        self.currentIndex = 0
      } else {
        self.currentIndex = ((currentIndex % parsed.count) + parsed.count) % parsed.count
      }
      self.showTitle = showTitle
      self.sourceLabel = sourceLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ? "Worship Chat"
        : sourceLabel
      self.alwaysOnTop = alwaysOnTop
      self.isFrameVisible = desktopVisible
      self.refreshViews()
    }
  }

  func setDesktopOptions(visible: Bool?, alwaysOnTop: Bool?) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      if let v = visible {
        self.isFrameVisible = v
      }
      if let pin = alwaysOnTop {
        self.alwaysOnTop = pin
      }
      self.refreshViews()
    }
  }

  func statusSnapshot() -> [String: Any] {
    return [
      "installedCount": isFrameVisible ? 1 : 0,
      "canPin": true,
      "currentIndex": currentIndex,
      "desktopSupported": true,
      "desktopVisible": isFrameVisible,
      "desktopAlwaysOnTop": alwaysOnTop,
    ]
  }

  // MARK: - Actions from Floating Card or Menu Bar

  func emitAction(_ action: String) {
    var args: [String: Any] = [
      "action": action,
      "visible": isFrameVisible,
      "alwaysOnTop": alwaysOnTop,
    ]
    if let item = activePhoto() {
      args["photoId"] = item.id
      args["groupId"] = item.groupId
      args["groupName"] = item.groupName
      args["title"] = item.title
    }
    if action == "open_gallery" {
      popover?.performClose(nil)
      NSApp.activate(ignoringOtherApps: true)
      hostWindow?.makeKeyAndOrderFront(nil)
    }
    eventsChannel?.invokeMethod("onDesktopWidgetAction", arguments: args)
  }

  func toggleFrameFromPopover() {
    let nextVisible = !isFrameVisible
    isFrameVisible = nextVisible
    refreshViews()
    emitAction(nextVisible ? "show" : "closed")
  }

  func togglePinFromPopover() {
    alwaysOnTop.toggle()
    refreshViews()
    emitAction("toggle_pin")
  }

  // MARK: - Internal UI Management

  func activePhoto() -> DesktopWidgetPhotoItem? {
    guard !photos.isEmpty else { return nil }
    let idx = max(0, min(currentIndex, photos.count - 1))
    return photos[idx]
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
    pop.contentSize = NSSize(width: 264, height: 348)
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

  private func ensurePanel() {
    if panel != nil { return }
    let size = NSSize(width: 260, height: 320)
    let savedX = UserDefaults.standard.object(forKey: defaultsOriginXKey) as? Double
    let savedY = UserDefaults.standard.object(forKey: defaultsOriginYKey) as? Double

    let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 100, y: 100, width: 1200, height: 800)
    var origin = NSPoint(
      x: visibleFrame.maxX - size.width - 28,
      y: visibleFrame.maxY - size.height - 42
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
    p.isMovableByWindowBackground = true
    p.hidesOnDeactivate = false
    p.onMovedOrigin = { [weak self] pt in
      guard let self = self else { return }
      UserDefaults.standard.set(Double(pt.x), forKey: self.defaultsOriginXKey)
      UserDefaults.standard.set(Double(pt.y), forKey: self.defaultsOriginYKey)
    }

    let view = DesktopWidgetCardView(frame: NSRect(origin: .zero, size: size), manager: self)
    p.contentView = view
    self.panel = p
    self.cardView = view
  }

  private func refreshViews() {
    let active = activePhoto()
    let counter = photos.count > 1 ? "\(currentIndex + 1) / \(photos.count)" : ""
    let hasMultiple = photos.count > 1

    if let button = statusItem?.button {
      let label = active?.title.isEmpty == false ? active!.title : sourceLabel
      button.toolTip = active != nil ? "Worship Chat • \(label)" : "Worship Chat Desktop Widget"
    }

    popoverVC?.applyState(
      photo: active,
      showTitle: showTitle,
      sourceLabel: sourceLabel,
      counterText: counter,
      hasMultiple: hasMultiple,
      isFrameVisible: isFrameVisible,
      alwaysOnTop: alwaysOnTop
    )

    if isFrameVisible {
      ensurePanel()
      applyPanelWindowLevel()
      cardView?.applyState(
        photo: active,
        showTitle: showTitle,
        sourceLabel: sourceLabel,
        counterText: counter,
        hasMultiple: hasMultiple,
        alwaysOnTop: alwaysOnTop
      )
      panel?.orderFrontRegardless()
    } else {
      panel?.orderOut(nil)
    }
  }

  private func applyPanelWindowLevel() {
    guard let p = panel else { return }
    if alwaysOnTop {
      p.level = .floating
      p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    } else {
      let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
      p.level = NSWindow.Level(rawValue: desktopLevel)
      p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]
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

  private let imageView = NSImageView()
  private let emptyLabel = NSTextField(labelWithString: "No Photos Pinned\nSync a collection in Widget Settings")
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

  init(frame: NSRect, manager: DesktopPhotoWidgetManager, isPopoverMode: Bool = false) {
    self.manager = manager
    self.isPopoverMode = isPopoverMode
    super.init(frame: frame)
    setupUI()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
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

    let clickGesture = NSClickGestureRecognizer(target: self, action: #selector(handlePhotoClicked))
    imageView.addGestureRecognizer(clickGesture)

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

    configureCircleButton(prevButton, symbol: "chevron.left", tooltip: "Previous photo", action: #selector(onPrev))
    configureCircleButton(shuffleButton, symbol: "shuffle", tooltip: "Shuffle photo", action: #selector(onShuffle), tint: NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 1.0))
    configureCircleButton(nextButton, symbol: "chevron.right", tooltip: "Next photo", action: #selector(onNext))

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
    photo: DesktopWidgetPhotoItem?,
    showTitle: Bool,
    sourceLabel: String,
    counterText: String,
    hasMultiple: Bool,
    alwaysOnTop: Bool
  ) {
    if let photo = photo, let img = NSImage(contentsOfFile: photo.path) {
      imageView.isHidden = false
      emptyLabel.isHidden = true
      imageView.image = img
      imageView.layer?.contents = img
    } else {
      imageView.isHidden = true
      emptyLabel.isHidden = false
      imageView.image = nil
      imageView.layer?.contents = nil
    }

    if #available(macOS 11.0, *), !isPopoverMode {
      let sym = alwaysOnTop ? "pin.fill" : "pin.slash"
      let config = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
      pinButton.image = NSImage(systemSymbolName: sym, accessibilityDescription: "Pin Mode")?.withSymbolConfiguration(config)
      pinButton.contentTintColor = alwaysOnTop
        ? NSColor(calibratedRed: 1.0, green: 0.843, blue: 0.0, alpha: 1.0)
        : NSColor(white: 0.75, alpha: 1.0)
      pinButton.toolTip = alwaysOnTop ? "Pinned Always on Top (click for Desktop layer)" : "Pinned to Desktop Layer (click for Always on Top)"
    }

    controlsRow.isHidden = !hasMultiple
    let hasPhoto = photo != nil
    scrimView.isHidden = !hasPhoto || (!showTitle && !hasMultiple)

    if showTitle, let photo = photo {
      titleLabel.isHidden = false
      titleLabel.stringValue = photo.title.isEmpty ? sourceLabel : photo.title
      var sub = photo.subtitle
      if !sub.isEmpty && !counterText.isEmpty {
        sub = "\(sub) • \(counterText)"
      } else if !counterText.isEmpty {
        sub = counterText
      }
      subtitleLabel.stringValue = sub
      subtitleLabel.isHidden = sub.isEmpty
    } else {
      titleLabel.isHidden = true
      subtitleLabel.isHidden = true
    }
  }

  @objc private func handlePhotoClicked() {
    manager?.emitAction("open_gallery")
  }

  @objc private func onPrev() {
    manager?.emitAction("prev")
  }

  @objc private func onShuffle() {
    manager?.emitAction("shuffle")
  }

  @objc private func onNext() {
    manager?.emitAction("next")
  }

  @objc private func onTogglePin() {
    manager?.togglePinFromPopover()
  }

  @objc private func onClose() {
    manager?.setDesktopOptions(visible: false, alwaysOnTop: nil)
    manager?.emitAction("closed")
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
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 264, height: 348))
    container.wantsLayer = true
    container.layer?.backgroundColor = NSColor(calibratedRed: 0.067, green: 0.06, blue: 0.115, alpha: 1.0).cgColor

    cardView = DesktopWidgetCardView(
      frame: NSRect(x: 12, y: 82, width: 240, height: 254),
      manager: manager!,
      isPopoverMode: true
    )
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
    photo: DesktopWidgetPhotoItem?,
    showTitle: Bool,
    sourceLabel: String,
    counterText: String,
    hasMultiple: Bool,
    isFrameVisible: Bool,
    alwaysOnTop: Bool
  ) {
    guard isViewLoaded else { return }
    cardView.applyState(
      photo: photo,
      showTitle: showTitle,
      sourceLabel: sourceLabel,
      counterText: counterText,
      hasMultiple: hasMultiple,
      alwaysOnTop: alwaysOnTop
    )
    frameToggleBtn.title = isFrameVisible ? "Hide Frame" : "Show Frame"
    pinToggleBtn.title = alwaysOnTop ? "On Top: ON" : "Desktop Pin"
    openGalleryBtn.isEnabled = photo != nil
  }

  @objc private func onToggleFrame() {
    manager?.toggleFrameFromPopover()
  }

  @objc private func onTogglePin() {
    manager?.togglePinFromPopover()
  }

  @objc private func onOpenGallery() {
    manager?.emitAction("open_gallery")
  }
}
