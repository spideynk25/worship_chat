import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/wallpaper_export_service.dart';
import 'package:worship_chat/common/widgets/wallpaper_widget_sheet.dart';

Uint8List _makeSamplePortraitJpg() {
  final image = img.Image(width: 120, height: 200);
  img.fill(image, color: img.ColorRgb8(180, 90, 140));
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WallpaperExportService', () {
    test('renderWallpaperBytes outputs exact 1900x1080 and 3840x2160 dimensions across all fit modes', () {
      final src = _makeSamplePortraitJpg();

      for (final fit in WallpaperExportFit.values) {
        final hdBytes = renderWallpaperBytes(
          WallpaperRenderRequest(
            sourceBytes: src,
            targetWidth: WallpaperExportResolution.hd1900.width,
            targetHeight: WallpaperExportResolution.hd1900.height,
            fit: fit,
          ),
        );
        expect(hdBytes, isNotNull);
        final hdDecoded = img.decodeImage(hdBytes!);
        expect(hdDecoded, isNotNull);
        expect(hdDecoded!.width, 1900);
        expect(hdDecoded.height, 1080);
      }

      final uhdBytes = renderWallpaperBytes(
        WallpaperRenderRequest(
          sourceBytes: src,
          targetWidth: WallpaperExportResolution.uhd4k.width,
          targetHeight: WallpaperExportResolution.uhd4k.height,
          fit: WallpaperExportFit.blurFill,
        ),
      );
      expect(uhdBytes, isNotNull);
      final uhdDecoded = img.decodeImage(uhdBytes!);
      expect(uhdDecoded, isNotNull);
      expect(uhdDecoded!.width, 3840);
      expect(uhdDecoded.height, 2160);
    });

    test('exportAndDownload saves desktop wallpaper with resolution suffix and handles cancel', () async {
      final tempDir = await Directory.systemTemp.createTemp('wp_export_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final srcFile = File('${tempDir.path}/src.jpg')
        ..writeAsBytesSync(_makeSamplePortraitJpg());

      String? savedName;
      Uint8List? savedBytes;
      final desktopSvc = WallpaperExportService(
        resolverOverride: ({imageUrl, localPath}) async => srcFile,
        isDesktopOverride: true,
        saveDesktopOverride: (fileName, bytes) async {
          savedName = fileName;
          savedBytes = bytes;
          return Uri.file('${tempDir.path}/$fileName');
        },
      );

      final result = await desktopSvc.exportAndDownload(
        imageUrl: 'https://example.com/photo.jpg',
        baseName: 'Queen Pooja Portrait',
        resolution: WallpaperExportResolution.hd1900,
        fit: WallpaperExportFit.cover,
      );
      expect(result.success, isTrue);
      expect(savedName, 'queen_pooja_portrait_1900x1080.jpg');
      expect(savedBytes, isNotNull);
      final decoded = img.decodeImage(savedBytes!);
      expect(decoded!.width, 1900);
      expect(decoded.height, 1080);

      final cancelSvc = WallpaperExportService(
        resolverOverride: ({imageUrl, localPath}) async => srcFile,
        isDesktopOverride: true,
        saveDesktopOverride: (_, _) async => null,
      );
      final cancelResult = await cancelSvc.exportAndDownload(
        imageUrl: 'https://example.com/photo.jpg',
        baseName: 'Cancel Test',
        resolution: WallpaperExportResolution.uhd4k,
        fit: WallpaperExportFit.contain,
      );
      expect(cancelResult.success, isFalse);
      expect(cancelResult.cancelled, isTrue);
    });

    test('exportAndDownload saves mobile wallpaper and cleans up temp file', () async {
      final tempDir = await Directory.systemTemp.createTemp('wp_mob_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final srcFile = File('${tempDir.path}/src.jpg')
        ..writeAsBytesSync(_makeSamplePortraitJpg());

      String? mobPath;
      int? mobWidth;
      int? mobHeight;
      final mobileSvc = WallpaperExportService(
        resolverOverride: ({imageUrl, localPath}) async => srcFile,
        isDesktopOverride: false,
        tempDirOverride: () async => tempDir,
        saveMobileOverride: (filePath) async {
          mobPath = filePath;
          final decoded = img.decodeImage(File(filePath).readAsBytesSync());
          mobWidth = decoded?.width;
          mobHeight = decoded?.height;
          return true;
        },
      );

      final result = await mobileSvc.exportAndDownload(
        imageUrl: 'https://example.com/photo.jpg',
        baseName: 'Recent Photo',
        resolution: WallpaperExportResolution.hd1900,
        fit: WallpaperExportFit.blurFill,
      );
      expect(result.success, isTrue);
      expect(mobPath, endsWith('recent_photo_1900x1080.jpg'));
      expect(mobWidth, 1900);
      expect(mobHeight, 1080);
      expect(File(mobPath!).existsSync(), isFalse);
    });

    testWidgets('WallpaperAndWidgetSheet shows 1900x1080 and 3840x2160 download options for photos and hides for videos', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WallpaperAndWidgetSheet(
              photoId: 'gal_1',
              imageUrl: 'https://example.com/photo.jpg',
              title: 'Sample Photo',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('DOWNLOAD AS WALLPAPER'), findsOneWidget);
      expect(find.text('Ambient Blur'), findsOneWidget);
      expect(find.text('Fill / Crop'), findsOneWidget);
      expect(find.text('Fit Dark'), findsOneWidget);
      expect(find.text('Download 1900 × 1080'), findsOneWidget);
      expect(find.text('Download 3840 × 2160'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WallpaperAndWidgetSheet(
              photoId: 'vid_1',
              imageUrl: 'https://example.com/video.mp4',
              isVideo: true,
              title: 'Sample Video',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('DOWNLOAD AS WALLPAPER'), findsNothing);
      expect(find.text('Download 1900 × 1080'), findsNothing);
      expect(find.text('Download 3840 × 2160'), findsNothing);
    });
  });
}
