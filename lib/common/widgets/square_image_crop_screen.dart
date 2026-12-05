import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:worship_chat/colors.dart';

typedef CropImageScreen = SquareImageCropScreen;

Future<Map<String, dynamic>?> _decodeForCropIsolate(Uint8List rawBytes) async {
  try {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    final baked = img.bakeOrientation(decoded);
    // Re-encode only when EXIF orientation changed or image is not standard JPEG/PNG.
    final bakedBytes = identical(baked, decoded)
        ? rawBytes
        : Uint8List.fromList(img.encodeJpg(baked, quality: 95));
    return {
      'bytes': bakedBytes,
      'width': baked.width,
      'height': baked.height,
    };
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _cropSquareImageIsolate(Map<String, dynamic> params) async {
  try {
    final rawData = params['rawData'] as Uint8List;
    final left = (params['left'] as num).toDouble();
    final top = (params['top'] as num).toDouble();
    final width = (params['width'] as num).toDouble();
    final height = (params['height'] as num).toDouble();
    final quarterTurns = params['quarterTurns'] as int? ?? 0;

    var decoded = img.decodeImage(rawData);
    if (decoded == null) return null;

    final turns = ((quarterTurns % 4) + 4) % 4;
    if (turns != 0) {
      decoded = img.copyRotate(decoded, angle: turns * 90);
    }

    final x = left.round().clamp(0, decoded.width - 1);
    final y = top.round().clamp(0, decoded.height - 1);
    final w = width.round().clamp(1, decoded.width - x);
    final h = height.round().clamp(1, decoded.height - y);

    final cropped = img.copyCrop(decoded, x: x, y: y, width: w, height: h);
    return Uint8List.fromList(img.encodeJpg(cropped, quality: 92));
  } catch (_) {
    return null;
  }
}

/// Navigates to [SquareImageCropScreen] and returns the cropped JPG file, or `null` if cancelled.
Future<File?> cropImageToSquare(
  BuildContext context,
  File imageFile, {
  String title = 'Crop Profile Photo',
}) {
  return Navigator.of(context).push<File?>(
    MaterialPageRoute(
      builder: (_) => SquareImageCropScreen(
        imageFile: imageFile,
        title: title,
      ),
    ),
  );
}

/// Shared 1:1 square image cropper used when setting User or Group profile photos.
class SquareImageCropScreen extends StatefulWidget {
  final File imageFile;
  final String title;

  const SquareImageCropScreen({
    super.key,
    required this.imageFile,
    this.title = 'Crop Profile Photo',
  });

  @override
  State<SquareImageCropScreen> createState() => _SquareImageCropScreenState();
}

class _SquareImageCropScreenState extends State<SquareImageCropScreen> {
  final TransformationController _transformController =
      TransformationController();

  Uint8List? _bakedBytes;
  int _naturalWidth = 0;
  int _naturalHeight = 0;
  int _quarterTurns = 0;
  double? _lastCropSize;
  int? _lastResetTurns;
  bool _isLoadingImage = true;
  bool _isCropping = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    try {
      final rawBytes = await widget.imageFile.readAsBytes();
      final decoded = await compute(_decodeForCropIsolate, rawBytes);
      if (!mounted) return;
      if (decoded == null) {
        setState(() {
          _isLoadingImage = false;
          _loadError = 'Unable to read this image file.';
        });
        return;
      }
      setState(() {
        _bakedBytes = decoded['bytes'] as Uint8List;
        _naturalWidth = decoded['width'] as int;
        _naturalHeight = decoded['height'] as int;
        _isLoadingImage = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingImage = false;
        _loadError = 'Unable to load image for cropping.';
      });
    }
  }

  Size _displaySizeFor(double cropSize) {
    final isOddTurn = _quarterTurns.isOdd;
    final effectiveW =
        isOddTurn ? _naturalHeight.toDouble() : _naturalWidth.toDouble();
    final effectiveH =
        isOddTurn ? _naturalWidth.toDouble() : _naturalHeight.toDouble();
    if (effectiveW <= 0 || effectiveH <= 0) {
      return Size.square(cropSize);
    }
    final coverScale = math.max(cropSize / effectiveW, cropSize / effectiveH);
    return Size(effectiveW * coverScale, effectiveH * coverScale);
  }

  void _resetTransformFor(double cropSize) {
    final displaySize = _displaySizeFor(cropSize);
    final dx = (cropSize - displaySize.width) / 2.0;
    final dy = (cropSize - displaySize.height) / 2.0;
    _transformController.value = Matrix4.translationValues(dx, dy, 0);
    _lastCropSize = cropSize;
    _lastResetTurns = _quarterTurns;
  }

  void _rotateRight() {
    if (_isCropping || _isLoadingImage) return;
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
      if (_lastCropSize != null) {
        _resetTransformFor(_lastCropSize!);
      }
    });
  }

  Future<void> _applyCrop() async {
    if (_isCropping || _bakedBytes == null || _lastCropSize == null) return;
    final cropSize = _lastCropSize!;
    final displaySize = _displaySizeFor(cropSize);
    final isOddTurn = _quarterTurns.isOdd;
    final effectiveW =
        isOddTurn ? _naturalHeight.toDouble() : _naturalWidth.toDouble();
    final effectiveH =
        isOddTurn ? _naturalWidth.toDouble() : _naturalHeight.toDouble();

    final inv = Matrix4.inverted(_transformController.value);
    final topLeft = MatrixUtils.transformPoint(inv, Offset.zero);
    final bottomRight = MatrixUtils.transformPoint(
      inv,
      Offset(cropSize, cropSize),
    );

    final scaleX = effectiveW / displaySize.width;
    final scaleY = effectiveH / displaySize.height;

    setState(() => _isCropping = true);
    try {
      final croppedData = await compute(_cropSquareImageIsolate, {
        'rawData': _bakedBytes!,
        'left': topLeft.dx * scaleX,
        'top': topLeft.dy * scaleY,
        'width': (bottomRight.dx - topLeft.dx) * scaleX,
        'height': (bottomRight.dy - topLeft.dy) * scaleY,
        'quarterTurns': _quarterTurns,
      });

      if (!mounted || croppedData == null) return;

      final tempDir = await getTemporaryDirectory();
      final outFile = File(
        '${tempDir.path}/cropped_profile_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await outFile.writeAsBytes(croppedData);
      if (mounted) {
        Navigator.pop(context, outFile);
      }
    } finally {
      if (mounted) {
        setState(() => _isCropping = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0E17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161426),
        elevation: 0,
        title: Text(
          widget.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.rotate_right_rounded, color: Colors.white70),
            tooltip: 'Rotate',
            onPressed: (_isCropping || _isLoadingImage) ? null : _rotateRight,
          ),
          IconButton(
            icon: _isCropping
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tabColor,
                    ),
                  )
                : const Icon(Icons.check_rounded, color: tabColor),
            tooltip: 'Apply crop',
            onPressed: (_isCropping || _isLoadingImage || _bakedBytes == null)
                ? null
                : _applyCrop,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoadingImage) {
      return const Center(
        child: CircularProgressIndicator(color: tabColor),
      );
    }

    if (_loadError != null || _bakedBytes == null) {
      return Center(
        child: Text(
          _loadError ?? 'Unable to crop image.',
          style: const TextStyle(color: Colors.white70),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cropSize = math
            .min(constraints.maxWidth - 48, constraints.maxHeight - 130)
            .clamp(160.0, 420.0);
        if (_lastCropSize != cropSize || _lastResetTurns != _quarterTurns) {
          _resetTransformFor(cropSize);
        }
        final displaySize = _displaySizeFor(cropSize);

        return Stack(
          children: [
            Center(
              child: SizedBox(
                width: cropSize,
                height: cropSize,
                child: InteractiveViewer(
                  transformationController: _transformController,
                  constrained: false,
                  clipBehavior: Clip.none,
                  minScale: 0.75,
                  maxScale: 5.0,
                  boundaryMargin: EdgeInsets.all(cropSize * 0.75),
                  child: SizedBox(
                    width: displaySize.width,
                    height: displaySize.height,
                    child: RotatedBox(
                      quarterTurns: _quarterTurns,
                      child: Image.memory(
                        _bakedBytes!,
                        fit: BoxFit.fill,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SquareCropOverlayPainter(cropSize: cropSize),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF161426).withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: tabColor.withValues(alpha: 0.35),
                          width: 0.8,
                        ),
                      ),
                      child: const Text(
                        'Drag or pinch to frame square profile photo',
                        style: TextStyle(color: Colors.white, fontSize: 12.5),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SquareCropOverlayPainter extends CustomPainter {
  final double cropSize;

  const _SquareCropOverlayPainter({required this.cropSize});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCenter(
      center: center,
      width: cropSize,
      height: cropSize,
    );

    final fullPath = Path()..addRect(Offset.zero & size);
    final cutoutPath = Path()..addRect(rect);
    final overlayPath = Path.combine(
      PathOperation.difference,
      fullPath,
      cutoutPath,
    );

    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.58),
    );

    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRect(rect, borderPaint);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (int i = 1; i <= 2; i++) {
      final dx = rect.left + rect.width * (i / 3);
      final dy = rect.top + rect.height * (i / 3);
      canvas.drawLine(Offset(dx, rect.top), Offset(dx, rect.bottom), gridPaint);
      canvas.drawLine(Offset(rect.left, dy), Offset(rect.right, dy), gridPaint);
    }

    const cornerLen = 22.0;
    final cornerPaint = Paint()
      ..color = tabColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.square;

    // Top-left
    canvas.drawLine(rect.topLeft, rect.topLeft + const Offset(cornerLen, 0), cornerPaint);
    canvas.drawLine(rect.topLeft, rect.topLeft + const Offset(0, cornerLen), cornerPaint);
    // Top-right
    canvas.drawLine(rect.topRight, rect.topRight + const Offset(-cornerLen, 0), cornerPaint);
    canvas.drawLine(rect.topRight, rect.topRight + const Offset(0, cornerLen), cornerPaint);
    // Bottom-left
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + const Offset(cornerLen, 0), cornerPaint);
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + const Offset(0, -cornerLen), cornerPaint);
    // Bottom-right
    canvas.drawLine(rect.bottomRight, rect.bottomRight + const Offset(-cornerLen, 0), cornerPaint);
    canvas.drawLine(rect.bottomRight, rect.bottomRight + const Offset(0, -cornerLen), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant _SquareCropOverlayPainter oldDelegate) =>
      oldDelegate.cropSize != cropSize;
}
