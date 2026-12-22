import AVFoundation
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  private var mediaChannel: FlutterMethodChannel?
  private var deviceChannel: FlutterMethodChannel?
  private var pasteListenerEnabled = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    var windowFrame = self.frame
    if windowFrame.size.width < 1120 || windowFrame.size.height < 720 {
      windowFrame.size = NSSize(width: 1280, height: 800)
    }
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 820, height: 580)
    self.center()
    self.title = "Worship Chat"

    RegisterGeneratedPlugins(registry: flutterViewController)
    setupDesktopMediaChannel(controller: flutterViewController)
    setupDeviceChannel(controller: flutterViewController)
    let widgetEventsChannel = FlutterMethodChannel(
      name: "worship_chat/home_widget_events",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    DesktopPhotoWidgetManager.shared.configure(
      hostWindow: self,
      eventsChannel: widgetEventsChannel
    )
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
        self.extractMediaPathsAsync(from: NSPasteboard.general) { paths in
          result(paths)
        }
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
      case "copyImageToClipboard":
        guard let args = call.arguments as? [String: Any],
              let rawPath = args["path"] as? String else {
          result(false)
          return
        }
        let cleanPath = rawPath
          .replacingOccurrences(of: "file://", with: "")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPath.isEmpty,
              FileManager.default.fileExists(atPath: cleanPath),
              let image = NSImage(contentsOfFile: cleanPath) else {
          result(false)
          return
        }
        var pngData: Data? = nil
        if let tiffData = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiffData) {
          pngData = rep.representation(using: .png, properties: [:])
        }
        DispatchQueue.main.async {
          let pb = NSPasteboard.general
          pb.clearContents()
          let item = NSPasteboardItem()
          var wroteAny = false
          if let png = pngData, item.setData(png, forType: .png) {
            wroteAny = true
          }
          if let tiff = image.tiffRepresentation, item.setData(tiff, forType: .tiff) {
            wroteAny = true
          }
          let fileUrlString = URL(fileURLWithPath: cleanPath).absoluteString
          item.setString(fileUrlString, forType: .fileURL)
          let ok = wroteAny ? pb.writeObjects([item]) : pb.writeObjects([image])
          result(ok)
        }
      case "printImage":
        guard let args = call.arguments as? [String: Any],
              let rawPath = args["path"] as? String else {
          result(false)
          return
        }
        let jobTitle = ((args["title"] as? String) ?? "Worship Chat Photo")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        self.printImageFile(
          path: rawPath,
          title: jobTitle.isEmpty ? "Worship Chat Photo" : jobTitle,
          result: result
        )
      case "updatePhotoWidget":
        let args = call.arguments as? [String: Any] ?? [:]
        if let rawSlots = args["slots"] as? [[String: Any]], !rawSlots.isEmpty {
          let selectedSlotId = args["selectedSlotId"] as? String
          DesktopPhotoWidgetManager.shared.updateMultiConfig(
            rawSlots: rawSlots,
            selectedSlotId: selectedSlotId
          )
        } else {
          let photos = args["photos"] as? [[String: Any]] ?? []
          let currentIndex = (args["currentIndex"] as? NSNumber)?.intValue ?? 0
          let showTitle = (args["showTitle"] as? Bool) ?? true
          let sourceLabel = (args["sourceLabel"] as? String) ?? "Worship Chat"
          let visible = (args["desktopWidgetVisible"] as? Bool) ?? DesktopPhotoWidgetManager.shared.isFrameVisible
          let alwaysOnTop = (args["desktopAlwaysOnTop"] as? Bool) ?? DesktopPhotoWidgetManager.shared.alwaysOnTop
          DesktopPhotoWidgetManager.shared.updateConfig(
            rawPhotos: photos,
            currentIndex: currentIndex,
            showTitle: showTitle,
            sourceLabel: sourceLabel,
            desktopVisible: visible,
            alwaysOnTop: alwaysOnTop
          )
        }
        result(true)
      case "setDesktopWidgetOptions":
        let args = call.arguments as? [String: Any] ?? [:]
        DesktopPhotoWidgetManager.shared.setDesktopOptions(
          slotId: args["slotId"] as? String,
          visible: args["visible"] as? Bool,
          alwaysOnTop: args["alwaysOnTop"] as? Bool
        )
        result(true)
      case "getPhotoWidgetInfo":
        result(DesktopPhotoWidgetManager.shared.statusSnapshot())
      case "requestPinPhotoWidget", "requestPinVideoWidget", "requestPinBirthdayWidget":
        let args = call.arguments as? [String: Any] ?? [:]
        DesktopPhotoWidgetManager.shared.setDesktopOptions(
          slotId: args["slotId"] as? String,
          visible: true,
          alwaysOnTop: nil
        )
        result(true)
      case "extractVideoThumbnail":
        guard let args = call.arguments as? [String: Any],
              let videoPath = args["videoPath"] as? String,
              let outputPath = args["outputPath"] as? String,
              !videoPath.isEmpty,
              !outputPath.isEmpty else {
          result(nil)
          return
        }
        self.extractVideoThumbnail(videoPath: videoPath, outputPath: outputPath, result: result)
      case "consumePendingWidgetLaunch":
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.deviceChannel = channel
  }

  private func extractVideoThumbnail(
    videoPath: String,
    outputPath: String,
    result: @escaping FlutterResult
  ) {
    let cleanVideoPath = videoPath.replacingOccurrences(of: "file://", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    let cleanOutPath = outputPath.replacingOccurrences(of: "file://", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard FileManager.default.fileExists(atPath: cleanVideoPath) else {
      result(nil)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: cleanVideoPath))
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      generator.maximumSize = CGSize(width: 820, height: 820)
      let times: [CMTime] = [
        CMTime(seconds: 1.0, preferredTimescale: 600),
        .zero,
      ]
      var cgImg: CGImage?
      for time in times {
        if let extracted = try? generator.copyCGImage(at: time, actualTime: nil) {
          cgImg = extracted
          break
        }
      }
      guard let imageRef = cgImg else {
        DispatchQueue.main.async { result(nil) }
        return
      }
      let rep = NSBitmapImageRep(cgImage: imageRef)
      guard let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else {
        DispatchQueue.main.async { result(nil) }
        return
      }
      let outURL = URL(fileURLWithPath: cleanOutPath)
      do {
        try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
        try jpegData.write(to: outURL, options: .atomic)
        DispatchQueue.main.async { result(outURL.path) }
      } catch {
        DispatchQueue.main.async { result(nil) }
      }
    }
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
    guard hasSupportedDragPayload(sender.draggingPasteboard) else {
      mediaChannel?.invokeMethod("onDragExited", arguments: nil)
      return false
    }
    extractMediaPathsAsync(from: sender.draggingPasteboard) { [weak self] paths in
      self?.mediaChannel?.invokeMethod("onDragExited", arguments: nil)
      guard !paths.isEmpty else { return }
      self?.mediaChannel?.invokeMethod("onFilesDropped", arguments: ["paths": paths])
    }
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

  private func extractMediaPathsAsync(
    from pasteboard: NSPasteboard,
    completion: @escaping ([String]) -> Void
  ) {
    if let urls = pasteboard.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]
    ) as? [URL] {
      let filePaths = urls.map { $0.path }.filter { !$0.isEmpty }
      if !filePaths.isEmpty {
        completion(filePaths)
        return
      }
    }

    enum PasteboardBlobKind {
      case jpeg
      case gif
      case png
      case tiff
    }

    var blobs: [(kind: PasteboardBlobKind, data: Data)] = []
    let jpegType = NSPasteboard.PasteboardType("public.jpeg")
    let gifType = NSPasteboard.PasteboardType("com.compuserve.gif")

    if let items = pasteboard.pasteboardItems {
      for item in items {
        if let jpgData = item.data(forType: jpegType) {
          blobs.append((.jpeg, jpgData))
        } else if let gifData = item.data(forType: gifType) {
          blobs.append((.gif, gifData))
        } else if let pngData = item.data(forType: .png) {
          blobs.append((.png, pngData))
        } else if let tiffData = item.data(forType: .tiff) {
          blobs.append((.tiff, tiffData))
        }
      }
    }

    if blobs.isEmpty {
      if let jpgData = pasteboard.data(forType: jpegType) {
        blobs.append((.jpeg, jpgData))
      } else if let gifData = pasteboard.data(forType: gifType) {
        blobs.append((.gif, gifData))
      } else if let pngData = pasteboard.data(forType: .png) {
        blobs.append((.png, pngData))
      } else if let tiffData = pasteboard.data(forType: .tiff) {
        blobs.append((.tiff, tiffData))
      } else if let image = NSImage(pasteboard: pasteboard),
                let tiffData = image.tiffRepresentation {
        blobs.append((.tiff, tiffData))
      }
    }

    guard !blobs.isEmpty else {
      completion([])
      return
    }

    DispatchQueue.global(qos: .userInitiated).async {
      var savedPaths: [String] = []
      for blob in blobs {
        switch blob.kind {
        case .jpeg:
          if let path = self.saveTempData(blob.data, ext: "jpg") {
            savedPaths.append(path)
          }
        case .gif:
          if let path = self.saveTempData(blob.data, ext: "gif") {
            savedPaths.append(path)
          }
        case .png:
          if blob.data.count <= 2_500_000 {
            if let path = self.saveTempData(blob.data, ext: "png") {
              savedPaths.append(path)
            }
          } else if let rep = NSBitmapImageRep(data: blob.data),
                    self.isOpaqueBitmap(rep),
                    let jpgData = rep.representation(
                      using: .jpeg,
                      properties: [.compressionFactor: 0.90]
                    ),
                    jpgData.count < blob.data.count,
                    let path = self.saveTempData(jpgData, ext: "jpg") {
            savedPaths.append(path)
          } else if let path = self.saveTempData(blob.data, ext: "png") {
            savedPaths.append(path)
          }
        case .tiff:
          if let rep = NSBitmapImageRep(data: blob.data) {
            if self.isOpaqueBitmap(rep),
               let jpgData = rep.representation(
                 using: .jpeg,
                 properties: [.compressionFactor: 0.90]
               ),
               let path = self.saveTempData(jpgData, ext: "jpg") {
              savedPaths.append(path)
            } else if let pngData = rep.representation(using: .png, properties: [:]),
                      let path = self.saveTempData(pngData, ext: "png") {
              savedPaths.append(path)
            }
          }
        }
      }

      DispatchQueue.main.async {
        completion(savedPaths)
      }
    }
  }

  private func isOpaqueBitmap(_ rep: NSBitmapImageRep) -> Bool {
    if !rep.hasAlpha {
      return true
    }
    guard let cg = rep.cgImage else {
      return false
    }
    let info = cg.alphaInfo
    if info == .none || info == .noneSkipFirst || info == .noneSkipLast {
      return true
    }
    var rgbaSamples = [UInt8](repeating: 255, count: 64 * 64 * 4)
    let sampled = rgbaSamples.withUnsafeMutableBytes { buf -> Bool in
      guard let ctx = CGContext(
        data: buf.baseAddress,
        width: 64,
        height: 64,
        bitsPerComponent: 8,
        bytesPerRow: 64 * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else {
        return false
      }
      ctx.interpolationQuality = .low
      ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 64, height: 64))
      return true
    }
    guard sampled else { return false }
    for idx in stride(from: 3, to: rgbaSamples.count, by: 4) {
      if rgbaSamples[idx] < 252 {
        return false
      }
    }
    return true
  }

  private func printImageFile(
    path rawPath: String,
    title: String,
    result: @escaping FlutterResult
  ) {
    let cleanPath = rawPath
      .replacingOccurrences(of: "file://", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleanPath.isEmpty,
          FileManager.default.fileExists(atPath: cleanPath),
          let image = NSImage(contentsOfFile: cleanPath) else {
      result(false)
      return
    }

    let imgSize = image.size
    guard imgSize.width > 0 && imgSize.height > 0 else {
      result(false)
      return
    }

    DispatchQueue.main.async {
      let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
      printInfo.orientation = imgSize.width > imgSize.height ? .landscape : .portrait
      printInfo.isHorizontallyCentered = true
      printInfo.isVerticallyCentered = true
      printInfo.horizontalPagination = .fit
      printInfo.verticalPagination = .fit
      printInfo.topMargin = 18
      printInfo.bottomMargin = 18
      printInfo.leftMargin = 18
      printInfo.rightMargin = 18

      let printableSize = NSSize(
        width: max(1, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin),
        height: max(1, printInfo.paperSize.height - printInfo.topMargin - printInfo.bottomMargin)
      )
      let scale = min(printableSize.width / imgSize.width, printableSize.height / imgSize.height)
      let frameSize = NSSize(
        width: max(1, imgSize.width * scale),
        height: max(1, imgSize.height * scale)
      )

      let imageView = NSImageView(frame: NSRect(origin: .zero, size: frameSize))
      imageView.image = image
      imageView.imageScaling = .scaleProportionallyUpOrDown
      imageView.imageAlignment = .alignCenter

      let printOp = NSPrintOperation(view: imageView, printInfo: printInfo)
      printOp.jobTitle = title
      printOp.showsPrintPanel = true
      printOp.showsProgressPanel = true
      printOp.runModal(for: self, delegate: nil, didRun: nil, contextInfo: nil)
      result(true)
    }
  }

  private func saveTempData(_ data: Data, ext: String) -> String? {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("worship_chat_intake", isDirectory: true)
    do {
      try FileManager.default.createDirectory(
        at: dir,
        withIntermediateDirectories: true,
        attributes: nil
      )
      let fileURL = dir.appendingPathComponent("media_\(UUID().uuidString).\(ext)")
      try data.write(to: fileURL, options: .atomic)
      return fileURL.path
    } catch {
      NSLog("Failed writing clipboard/dropped image: \(error)")
      return nil
    }
  }
}
