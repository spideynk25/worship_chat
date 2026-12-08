import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

Uint8List? _convertRasterBytesToPng(Uint8List rawBytes) {
  try {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final baked = img.bakeOrientation(decoded);
    return Uint8List.fromList(img.encodePng(baked));
  } catch (_) {
    return null;
  }
}

/// Classified local media items dropped or pasted into a desktop gallery.
class DesktopMediaBatch {
  final List<File> imageFiles;
  final List<File> videoFiles;
  final int unsupportedCount;

  const DesktopMediaBatch({
    required this.imageFiles,
    required this.videoFiles,
    this.unsupportedCount = 0,
  });

  bool get isEmpty => imageFiles.isEmpty && videoFiles.isEmpty;
  bool get isNotEmpty => !isEmpty;
  int get totalCount => imageFiles.length + videoFiles.length;
}

/// Bridges native macOS & Windows drag-and-drop and clipboard image/video
/// intake into Flutter desktop galleries.
class DesktopMediaIntakeService {
  DesktopMediaIntakeService._() {
    _ensureChannelHandlerRegistered();
  }

  static final DesktopMediaIntakeService instance = DesktopMediaIntakeService._();

  static const String channelName = 'worship_chat/desktop_media_intake';
  static const MethodChannel _channel = MethodChannel(channelName);

  static const Set<String> imageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.bmp',
    '.tif',
    '.tiff',
    '.heic',
    '.heif',
    '.avif',
  };

  static const Set<String> videoExtensions = {
    '.mp4',
    '.mov',
    '.avi',
    '.mkv',
    '.webm',
    '.3gp',
    '.flv',
    '.wmv',
    '.m4v',
  };

  static const Set<String> _convertibleImageExtensions = {
    '.bmp',
    '.tif',
    '.tiff',
  };

  final StreamController<bool> _dragHoverController =
      StreamController<bool>.broadcast();
  final StreamController<List<String>> _droppedPathsController =
      StreamController<List<String>>.broadcast();
  final StreamController<void> _pasteTriggerController =
      StreamController<void>.broadcast();

  bool _handlerRegistered = false;
  int _activePasteListeners = 0;

  @visibleForTesting
  Future<List<String>> Function()? debugClipboardPathsOverride;

  @visibleForTesting
  Future<Directory> Function()? debugTempDirProvider;

  Stream<bool> get dragHoverStream => _dragHoverController.stream;
  Stream<List<String>> get droppedPathsStream =>
      _droppedPathsController.stream;
  Stream<void> get pasteTriggerStream => _pasteTriggerController.stream;

  void _ensureChannelHandlerRegistered() {
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onDragEntered':
          if (!_dragHoverController.isClosed) {
            _dragHoverController.add(true);
          }
          break;
        case 'onDragExited':
          if (!_dragHoverController.isClosed) {
            _dragHoverController.add(false);
          }
          break;
        case 'onFilesDropped':
          if (!_dragHoverController.isClosed) {
            _dragHoverController.add(false);
          }
          final rawArgs = call.arguments;
          List<dynamic>? rawPaths;
          if (rawArgs is Map) {
            rawPaths = rawArgs['paths'] as List<dynamic>?;
          } else if (rawArgs is List) {
            rawPaths = rawArgs;
          }
          final paths = rawPaths
                  ?.whereType<String>()
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList() ??
              const <String>[];
          if (paths.isNotEmpty && !_droppedPathsController.isClosed) {
            _droppedPathsController.add(paths);
          }
          break;
        case 'onPasteTriggered':
          if (!_pasteTriggerController.isClosed) {
            _pasteTriggerController.add(null);
          }
          break;
      }
      return null;
    });
  }

  /// Registers an active desktop gallery listener for native menu `Edit -> Paste`.
  Future<void> acquireNativePaste() async {
    _activePasteListeners++;
    if (_activePasteListeners == 1) {
      await _setNativePasteEnabled(true);
    }
  }

  /// Unregisters an active desktop gallery listener.
  Future<void> releaseNativePaste() async {
    if (_activePasteListeners > 0) {
      _activePasteListeners--;
    }
    if (_activePasteListeners == 0) {
      await _setNativePasteEnabled(false);
    }
  }

  Future<void> _setNativePasteEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setPasteEnabled', enabled);
    } catch (_) {
      // Non-desktop platforms or widget tests without native runner.
    }
  }

  /// Reads image or video file paths from the desktop OS clipboard, saving raw
  /// clipboard image bitmaps to temporary files when needed.
  Future<List<String>> readClipboardMediaPaths() async {
    if (debugClipboardPathsOverride != null) {
      return await debugClipboardPathsOverride!();
    }

    try {
      final result = await _channel.invokeListMethod<String>('getClipboardMedia');
      final clean = result
              ?.map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList() ??
          const <String>[];
      if (clean.isNotEmpty) return clean;
    } catch (e) {
      log('DesktopMediaIntakeService.readClipboardMediaPaths channel error: $e');
    }

    // Fallback: handle plain-text local file paths or file:// URIs copied with Cmd+Opt+C / Copy Path.
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final rawText = data?.text?.trim();
      if (rawText == null || rawText.isEmpty) return const <String>[];

      final candidates = <String>[];
      for (final line in rawText.split(RegExp(r'[\r\n]+'))) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final unquoted = (trimmed.startsWith('"') && trimmed.endsWith('"')) ||
                (trimmed.startsWith("'") && trimmed.endsWith("'"))
            ? trimmed.substring(1, trimmed.length - 1).trim()
            : trimmed;
        String resolvedPath = unquoted;
        if (unquoted.startsWith('file://')) {
          final uri = Uri.tryParse(unquoted);
          if (uri != null && uri.scheme == 'file') {
            resolvedPath = uri.toFilePath();
          }
        }
        final ext = p.extension(resolvedPath).toLowerCase();
        if ((isImageExtension(ext) || isVideoExtension(ext)) &&
            File(resolvedPath).existsSync()) {
          candidates.add(resolvedPath);
        }
      }
      return candidates;
    } catch (_) {
      return const <String>[];
    }
  }

  static bool isImageExtension(String ext) =>
      imageExtensions.contains(ext.toLowerCase());

  static bool isVideoExtension(String ext) =>
      videoExtensions.contains(ext.toLowerCase());

  /// Expands any dropped directories, filters out non-existent/unsupported files,
  /// converts raster-only clipboard formats (`.bmp`/`.tiff`) to `.png`, and
  /// classifies results into photos & videos.
  Future<DesktopMediaBatch> classifyPaths(List<String> rawPaths) async {
    final seenPaths = <String>{};
    final expandedFilePaths = <String>[];
    int unsupportedCount = 0;

    void addCandidateFile(String filePath) {
      final normalized = p.normalize(filePath);
      if (seenPaths.add(normalized)) {
        expandedFilePaths.add(normalized);
      }
    }

    void scanDirectory(Directory dir, int depth) {
      if (depth > 2 || expandedFilePaths.length >= 200) return;
      try {
        for (final entity in dir.listSync(followLinks: false)) {
          if (expandedFilePaths.length >= 200) break;
          final base = p.basename(entity.path);
          if (base.startsWith('.')) continue;
          if (entity is File) {
            final ext = p.extension(entity.path).toLowerCase();
            if (isImageExtension(ext) || isVideoExtension(ext)) {
              addCandidateFile(entity.path);
            }
          } else if (entity is Directory && depth < 2) {
            scanDirectory(entity, depth + 1);
          }
        }
      } catch (e) {
        log('Error scanning dropped directory ${dir.path}: $e');
      }
    }

    for (final raw in rawPaths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final filePath = trimmed.startsWith('file://')
          ? (Uri.tryParse(trimmed)?.toFilePath() ?? trimmed)
          : trimmed;

      if (FileSystemEntity.isDirectorySync(filePath)) {
        scanDirectory(Directory(filePath), 0);
      } else if (File(filePath).existsSync()) {
        addCandidateFile(filePath);
      }
    }

    final images = <File>[];
    final videos = <File>[];
    Directory? intakeTempDir;

    for (final path in expandedFilePaths) {
      final ext = p.extension(path).toLowerCase();
      if (isVideoExtension(ext)) {
        videos.add(File(path));
      } else if (isImageExtension(ext)) {
        if (_convertibleImageExtensions.contains(ext)) {
          try {
            final rawBytes = await File(path).readAsBytes();
            final pngBytes = await compute(_convertRasterBytesToPng, rawBytes);
            if (pngBytes != null && pngBytes.isNotEmpty) {
              intakeTempDir ??= await _resolveIntakeTempDir();
              final pngFile = File(
                p.join(intakeTempDir.path, 'media_${const Uuid().v4()}.png'),
              );
              await pngFile.writeAsBytes(pngBytes, flush: true);
              images.add(pngFile);
              continue;
            }
          } catch (e) {
            log('Failed converting $path to PNG, falling back to original: $e');
          }
        }
        images.add(File(path));
      } else {
        unsupportedCount++;
      }
    }

    return DesktopMediaBatch(
      imageFiles: images,
      videoFiles: videos,
      unsupportedCount: unsupportedCount,
    );
  }

  /// Copies [files] into [targetDir] with collision-safe filenames while
  /// skipping files already inside [targetDir].
  Future<({List<File> copiedFiles, int skippedExistingCount, int failedCount})>
      copyMediaFilesToDirectory({
    required List<File> files,
    required Directory targetDir,
  }) async {
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final canonicalTarget = p.canonicalize(targetDir.path);
    final copied = <File>[];
    var skippedExisting = 0;
    var failed = 0;

    for (final src in files) {
      try {
        if (!await src.exists()) {
          failed++;
          continue;
        }
        final canonicalParent = p.canonicalize(src.parent.path);
        if (canonicalParent == canonicalTarget) {
          skippedExisting++;
          continue;
        }

        final ext = p.extension(src.path);
        final stem = p.basenameWithoutExtension(src.path).trim().isEmpty
            ? 'imported_media'
            : p.basenameWithoutExtension(src.path);
        var candidate = File(p.join(targetDir.path, '$stem$ext'));
        var suffix = 1;
        while (await candidate.exists()) {
          candidate = File(p.join(targetDir.path, '${stem}_$suffix$ext'));
          suffix++;
        }

        final destFile = await src.copy(candidate.path);
        copied.add(destFile);
      } catch (e) {
        log('DesktopMediaIntakeService.copyMediaFilesToDirectory error: $e');
        failed++;
      }
    }

    return (
      copiedFiles: copied,
      skippedExistingCount: skippedExisting,
      failedCount: failed,
    );
  }

  Future<Directory> _resolveIntakeTempDir() async {
    final base = debugTempDirProvider != null
        ? await debugTempDirProvider!()
        : await getTemporaryDirectory();
    final dir = Directory(p.join(base.path, 'worship_chat_intake'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @visibleForTesting
  void debugEmitDragHover(bool hovering) {
    if (!_dragHoverController.isClosed) {
      _dragHoverController.add(hovering);
    }
  }

  @visibleForTesting
  void debugEmitDroppedPaths(List<String> paths) {
    if (!_dragHoverController.isClosed) {
      _dragHoverController.add(false);
    }
    if (!_droppedPathsController.isClosed) {
      _droppedPathsController.add(paths);
    }
  }

  @visibleForTesting
  void debugEmitPasteTrigger() {
    if (!_pasteTriggerController.isClosed) {
      _pasteTriggerController.add(null);
    }
  }

  @visibleForTesting
  void debugReset() {
    debugClipboardPathsOverride = null;
    debugTempDirProvider = null;
    _activePasteListeners = 0;
  }
}
