import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  private var mediaChannel: FlutterMethodChannel?
  private var deviceChannel: FlutterMethodChannel?
  private var pasteListenerEnabled = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.title = "Worship Chat"

    RegisterGeneratedPlugins(registry: flutterViewController)
    setupDesktopMediaChannel(controller: flutterViewController)
    setupDeviceChannel(controller: flutterViewController)
    registerForDraggedTypes([
      .fileURL,
      .png,
      .tiff,
    ])

    super.awakeFromNib()
  }

  private func setupDesktopMediaChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "worship_chat/desktop_media_intake",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "WINDOW_DEALLOCATED", message: nil, details: nil))
        return
      }
      switch call.method {
      case "getClipboardMedia":
        result(self.extractMediaPaths(from: NSPasteboard.general))
      case "setPasteEnabled":
        self.pasteListenerEnabled = (call.arguments as? Bool) ?? false
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.mediaChannel = channel
  }

  private func setupDeviceChannel(controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "worship_chat/device",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "WINDOW_DEALLOCATED", message: nil, details: nil))
        return
      }
      switch call.method {
      case "isTablet":
        result(false)
      case "disableNotifications":
        result(nil)
      case "setDesktopWallpaper":
        guard let args = call.arguments as? [String: Any],
              let rawPath = args["path"] as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing wallpaper path.", details: nil))
          return
        }
        let style = (args["style"] as? String) ?? "fill"
        self.applyDesktopWallpaper(path: rawPath, style: style, result: result)
      case "revealInFileManager":
        guard let args = call.arguments as? [String: Any],
              let rawPath = args["path"] as? String else {
          result(false)
          return
        }
        let cleanPath = rawPath.replacingOccurrences(of: "file://", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        var isDirectory: ObjCBool = false
        guard !cleanPath.isEmpty, FileManager.default.fileExists(atPath: cleanPath, isDirectory: &isDirectory) else {
          result(false)
          return
        }
        let fileURL = URL(fileURLWithPath: cleanPath, isDirectory: isDirectory.boolValue)
        DispatchQueue.main.async {
          if isDirectory.boolValue {
            NSWorkspace.shared.open(fileURL)
          } else {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
          }
          result(true)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.deviceChannel = channel
  }

  private func applyDesktopWallpaper(path: String, style: String, result: @escaping FlutterResult) {
    let cleanPath = path.replacingOccurrences(of: "file://", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    let sourceURL = URL(fileURLWithPath: cleanPath)
    guard FileManager.default.fileExists(atPath: sourceURL.path) else {
      result(FlutterError(code: "FILE_NOT_FOUND", message: "Wallpaper source file does not exist.", details: nil))
      return
    }

    do {
      let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        ?? FileManager.default.temporaryDirectory
      let wallpaperDir = appSupport
        .appendingPathComponent("worship_chat", isDirectory: true)
        .appendingPathComponent("wallpaper", isDirectory: true)
      try FileManager.default.createDirectory(at: wallpaperDir, withIntermediateDirectories: true, attributes: nil)

      // Clean old copies so disk usage stays constant while avoiding macOS same-URL cache stalls.
      if let existing = try? FileManager.default.contentsOfDirectory(at: wallpaperDir, includingPropertiesForKeys: nil) {
        for oldURL in existing where oldURL.lastPathComponent.hasPrefix("desktop_wallpaper_") {
          try? FileManager.default.removeItem(at: oldURL)
        }
      }

      let ext = sourceURL.pathExtension.isEmpty ? "png" : sourceURL.pathExtension
      let destURL = wallpaperDir.appendingPathComponent("desktop_wallpaper_\(Int(Date().timeIntervalSince1970 * 1000)).\(ext)")
      try FileManager.default.copyItem(at: sourceURL, to: destURL)

      var options: [NSWorkspace.DesktopImageOptionKey: Any] = [
        .fillColor: NSColor.black
      ]
      switch style.lowercased() {
      case "fit":
        options[.imageScaling] = NSImageScaling.scaleProportionallyUpOrDown.rawValue
        options[.allowClipping] = false
      case "stretch":
        options[.imageScaling] = NSImageScaling.scaleAxesIndependently.rawValue
        options[.allowClipping] = true
      case "center":
        options[.imageScaling] = NSImageScaling.scaleNone.rawValue
        options[.allowClipping] = false
      default: // fill
        options[.imageScaling] = NSImageScaling.scaleProportionallyUpOrDown.rawValue
        options[.allowClipping] = true
      }

      DispatchQueue.main.async {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
          result(false)
          return
        }
        do {
          for screen in screens {
            try NSWorkspace.shared.setDesktopImageURL(destURL, for: screen, options: options)
          }
          result(true)
        } catch {
          result(FlutterError(code: "SET_WALLPAPER_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    } catch {
      result(FlutterError(code: "COPY_WALLPAPER_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  // MARK: - Drag and Drop (NSDraggingDestination)

  func wantsPeriodicDraggingUpdates() -> Bool {
    return false
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    guard hasSupportedDragPayload(sender.draggingPasteboard) else {
      return []
    }
    mediaChannel?.invokeMethod("onDragEntered", arguments: nil)
    return .copy
  }

  func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    return hasSupportedDragPayload(sender.draggingPasteboard) ? .copy : []
  }

  func draggingExited(_ sender: NSDraggingInfo?) {
    mediaChannel?.invokeMethod("onDragExited", arguments: nil)
  }

  func draggingEnded(_ sender: NSDraggingInfo) {
    mediaChannel?.invokeMethod("onDragExited", arguments: nil)
  }

  func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
    return hasSupportedDragPayload(sender.draggingPasteboard)
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let paths = extractMediaPaths(from: sender.draggingPasteboard)
    mediaChannel?.invokeMethod("onDragExited", arguments: nil)
    guard !paths.isEmpty else {
      return false
    }
    mediaChannel?.invokeMethod("onFilesDropped", arguments: ["paths": paths])
    return true
  }

  func concludeDragOperation(_ sender: NSDraggingInfo?) {
    mediaChannel?.invokeMethod("onDragExited", arguments: nil)
  }

  // MARK: - Edit -> Paste / Cmd+V menu forwarding

  override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem.action == #selector(paste(_:)) {
      return pasteListenerEnabled && !isTextInputFirstResponder()
    }
    return super.validateMenuItem(menuItem)
  }

  @objc func paste(_ sender: Any?) {
    guard pasteListenerEnabled, !isTextInputFirstResponder() else {
      return
    }
    mediaChannel?.invokeMethod("onPasteTriggered", arguments: nil)
  }

  private func isTextInputFirstResponder() -> Bool {
    guard let responder = self.firstResponder else { return false }
    if responder is NSText || responder is NSTextView {
      return true
    }
    let className = NSStringFromClass(type(of: responder))
    return className.contains("TextInput") || className.contains("TextField")
  }

  // MARK: - Pasteboard Helpers

  private func hasSupportedDragPayload(_ pasteboard: NSPasteboard) -> Bool {
    if let urls = pasteboard.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]
    ) as? [URL], !urls.isEmpty {
      return true
    }
    return pasteboard.canReadObject(forClasses: [NSImage.self], options: nil)
      || pasteboard.availableType(from: [.png, .tiff]) != nil
  }

  private func extractMediaPaths(from pasteboard: NSPasteboard) -> [String] {
    if let urls = pasteboard.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]
    ) as? [URL] {
      let filePaths = urls.map { $0.path }.filter { !$0.isEmpty }
      if !filePaths.isEmpty {
        return filePaths
      }
    }

    if let pngData = pasteboard.data(forType: .png),
       let savedPath = saveTempPngData(pngData) {
      return [savedPath]
    }

    if let tiffData = pasteboard.data(forType: .tiff),
       let rep = NSBitmapImageRep(data: tiffData),
       let pngData = rep.representation(using: .png, properties: [:]),
       let savedPath = saveTempPngData(pngData) {
      return [savedPath]
    }

    if let image = NSImage(pasteboard: pasteboard),
       let tiffData = image.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiffData),
       let pngData = rep.representation(using: .png, properties: [:]),
       let savedPath = saveTempPngData(pngData) {
      return [savedPath]
    }

    return []
  }

  private func saveTempPngData(_ data: Data) -> String? {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("worship_chat_intake", isDirectory: true)
    do {
      try FileManager.default.createDirectory(
        at: dir,
        withIntermediateDirectories: true,
        attributes: nil
      )
      let fileURL = dir.appendingPathComponent("media_\(UUID().uuidString).png")
      try data.write(to: fileURL, options: .atomic)
      return fileURL.path
    } catch {
      NSLog("Failed writing clipboard/dropped image: \(error)")
      return nil
    }
  }
}
