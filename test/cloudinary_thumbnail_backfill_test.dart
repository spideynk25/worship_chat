import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/background_task_service.dart';
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/cloudinary_thumbnail_backfill_service.dart';
import 'package:worship_chat/common/utils/file_messages.dart';
import 'package:worship_chat/models/bookmark_model.dart';
import 'package:worship_chat/models/group_gallery_image.dart';

// ignore: subtype_of_sealed_class, must_be_immutable
class _FakeDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final String docPath;
  Map<String, dynamic>? lastUpdate;

  _FakeDocRef(this.docPath);

  @override
  Future<void> update(Map<Object, Object?> data) async {
    lastUpdate = {
      for (final entry in data.entries) entry.key.toString(): entry.value,
    };
  }
}

// ignore: subtype_of_sealed_class, must_be_immutable
class _QuotaFailingDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  final String docPath;

  _QuotaFailingDocRef(this.docPath);

  @override
  Future<void> update(Map<Object, Object?> data) async {
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'resource-exhausted',
      message: 'Quota exceeded.',
    );
  }
}

class _FakeBinaryWriter extends Fake implements BinaryWriter {
  final List<dynamic> _tokens = [];

  List<dynamic> get tokens => List<dynamic>.unmodifiable(_tokens);

  @override
  void writeByte(int byte) => _tokens.add(byte);

  @override
  void write<T>(T value, {bool withTypeId = true}) => _tokens.add(value);
}

class _FakeBinaryReader extends Fake implements BinaryReader {
  final List<dynamic> _tokens;
  int _cursor = 0;

  _FakeBinaryReader(this._tokens);

  @override
  int readByte() => _tokens[_cursor++] as int;

  @override
  dynamic read([int? typeId]) => _tokens[_cursor++];
}

Uint8List _createLargePngBytes({int width = 1200, int height = 900}) {
  final canvas = img.Image(width: width, height: height);
  var seed = 0x12345678;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
      final r = (seed >> 16) & 0xFF;
      final g = (seed >> 8) & 0xFF;
      final b = seed & 0xFF;
      canvas.setPixelRgb(x, y, r, g, b);
    }
  }
  return Uint8List.fromList(img.encodePng(canvas));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('extractCloudinaryCloudName', () {
    test('detects both configured accounts accurately and rejects unknown hosts', () {
      expect(
        extractCloudinaryCloudName(
          'https://res.cloudinary.com/debeuo9x0/image/upload/v123/photo.jpg',
        ),
        CloudinaryStorageConfig.priyankaPoojaCloudName,
      );
      expect(
        extractCloudinaryCloudName(
          'http://res.cloudinary.com/djr22nlx9/image/upload/v456/sub/pic.png',
        ),
        CloudinaryStorageConfig.anuRashmikaCloudName,
      );
      expect(
        extractCloudinaryCloudName(
          'https://res.cloudinary.com/unknowncloud/image/upload/v1/pic.jpg',
        ),
        isNull,
      );
      expect(
        extractCloudinaryCloudName('https://example.com/debeuo9x0/photo.jpg'),
        isNull,
      );
      expect(extractCloudinaryCloudName(''), isNull);
    });
  });

  group('generateThumbnailBytes', () {
    test('resizes large photos to <= 420px JPEG', () {
      final raw = _createLargePngBytes(width: 1200, height: 900);
      final thumb = generateThumbnailBytes(raw);
      expect(thumb, isNotNull);
      expect(thumb!.length, lessThan(raw.length));

      final decoded = img.decodeImage(thumb);
      expect(decoded, isNotNull);
      expect(decoded!.width, equals(420));
      expect(decoded.height, equals(315));
    });

    test('skips GIF headers and already-tiny images', () {
      final gifBytes = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0, 0]);
      expect(generateThumbnailBytes(gifBytes), isNull);

      final tiny = img.Image(width: 200, height: 200);
      final tinyBytes = Uint8List.fromList(img.encodeJpg(tiny, quality: 75));
      expect(generateThumbnailBytes(tinyBytes), isNull);
    });
  });

  group('Media model thumbnailUrl serialization', () {
    test('GroupGalleryImage preserves thumbnailUrl and falls back cleanly', () {
      final withThumb = GroupGalleryImage(
        imageId: 'i1',
        groupId: 'g1',
        imageUrl: 'https://res.cloudinary.com/debeuo9x0/image/upload/full.jpg',
        uploadedBy: 'u1',
        uploadedByName: 'Tester',
        uploadedAt: DateTime(2026, 12, 28),
        thumbnailUrl: 'https://res.cloudinary.com/debeuo9x0/image/upload/thumb.jpg',
      );
      expect(
        withThumb.effectiveThumbnailUrl,
        'https://res.cloudinary.com/debeuo9x0/image/upload/thumb.jpg',
      );
      final decoded = GroupGalleryImage.fromMap(withThumb.toMap());
      expect(decoded.thumbnailUrl, withThumb.thumbnailUrl);

      final withoutThumb = GroupGalleryImage.fromMap({
        'imageId': 'i2',
        'groupId': 'g1',
        'imageUrl': 'https://res.cloudinary.com/djr22nlx9/image/upload/full2.jpg',
        'uploadedBy': 'u1',
        'uploadedByName': 'Tester',
        'uploadedAt': DateTime(2026, 12, 28).millisecondsSinceEpoch,
      });
      expect(withoutThumb.thumbnailUrl, isNull);
      expect(withoutThumb.effectiveThumbnailUrl, withoutThumb.imageUrl);
    });

    test('BookmarkModel preserves thumbnailUrl and falls back cleanly', () {
      final bm = BookmarkModel(
        bookmarkId: 'b1',
        userId: 'u1',
        userName: 'Tester',
        userProfilePic: '',
        imageUrl: 'https://res.cloudinary.com/djr22nlx9/image/upload/full.jpg',
        groupId: 'g1',
        groupName: 'G1',
        bookmarkedAt: DateTime(2026, 12, 28),
        thumbnailUrl: 'https://res.cloudinary.com/djr22nlx9/image/upload/thumb.jpg',
      );
      expect(bm.effectiveThumbnailUrl, bm.thumbnailUrl);
      expect(BookmarkModel.fromMap(bm.toMap()).thumbnailUrl, bm.thumbnailUrl);

      final legacy = BookmarkModel.fromMap({
        'bookmarkId': 'b2',
        'userId': 'u1',
        'userName': 'Tester',
        'userProfilePic': '',
        'imageUrl': 'https://res.cloudinary.com/debeuo9x0/image/upload/full.jpg',
        'groupId': 'g1',
        'groupName': 'G1',
        'bookmarkedAt': 1000,
      });
      expect(legacy.effectiveThumbnailUrl, legacy.imageUrl);
    });

    test('Hive GroupGalleryImageAdapter reads legacy 8-field records and writes 9-field records', () {
      final adapter = GroupGalleryImageAdapter();
      final legacyWriter = _FakeBinaryWriter()
        ..writeByte(8)
        ..writeByte(0)
        ..write('legacy_1')
        ..writeByte(1)
        ..write('grp_1')
        ..writeByte(2)
        ..write('https://res.cloudinary.com/debeuo9x0/image/upload/old.jpg')
        ..writeByte(3)
        ..write('u1')
        ..writeByte(4)
        ..write('User')
        ..writeByte(5)
        ..write(DateTime(2026, 12, 28))
        ..writeByte(6)
        ..write('cap')
        ..writeByte(7)
        ..write('image');
      final legacyDecoded = adapter.read(_FakeBinaryReader(legacyWriter.tokens));
      expect(legacyDecoded.imageId, 'legacy_1');
      expect(legacyDecoded.thumbnailUrl, isNull);
      expect(legacyDecoded.effectiveThumbnailUrl, legacyDecoded.imageUrl);

      final modern = legacyDecoded.copyWith(
        thumbnailUrl: 'https://res.cloudinary.com/debeuo9x0/image/upload/old_thumb.jpg',
      );
      final modernWriter = _FakeBinaryWriter();
      adapter.write(modernWriter, modern);
      final modernDecoded = adapter.read(_FakeBinaryReader(modernWriter.tokens));
      expect(modernDecoded.thumbnailUrl, modern.thumbnailUrl);
    });
  });

  group('CloudinaryThumbnailBackfillService', () {
    test('uploads each photo thumbnail to its matching Cloudinary cloud and reuses known thumbnails', () async {
      final uploadedTargets = <String, String>{};
      final downloadedUrls = <String>[];

      final service = CloudinaryThumbnailBackfillService(
        downloader: (url) async {
          downloadedUrls.add(url);
          return Uint8List.fromList([1, 2, 3, 4]);
        },
        generator: (raw) async => Uint8List.fromList([9, 8, 7]),
        uploader: (bytes, {required targetCloudName, required filename}) async {
          final outUrl =
              'https://res.cloudinary.com/$targetCloudName/image/upload/$filename';
          uploadedTargets[filename] = outUrl;
          return outUrl;
        },
      );

      final refPriyaGallery = _FakeDocRef('groups/g1/gallery/p1');
      final refPriyaBookmark = _FakeDocRef('bookmarks/b1');
      final refAnuGallery = _FakeDocRef('groups/g2/gallery/a1');
      final refReusedBookmark = _FakeDocRef('bookmarks/b2');

      final urlPriya =
          'https://res.cloudinary.com/debeuo9x0/image/upload/v1/priya.jpg';
      final urlAnu =
          'https://res.cloudinary.com/djr22nlx9/image/upload/v2/anu.jpg';
      final urlAlready =
          'https://res.cloudinary.com/debeuo9x0/image/upload/v3/existing.jpg';
      final existingThumb =
          'https://res.cloudinary.com/debeuo9x0/image/upload/v3/existing_thumb.jpg';

      final scan = ThumbnailBackfillScanResult(
        items: [
          ThumbnailBackfillItem(
            imageUrl: urlPriya,
            cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
            docRefs: [refPriyaGallery, refPriyaBookmark],
          ),
          ThumbnailBackfillItem(
            imageUrl: urlAnu,
            cloudName: CloudinaryStorageConfig.anuRashmikaCloudName,
            docRefs: [refAnuGallery],
          ),
          ThumbnailBackfillItem(
            imageUrl: urlAlready,
            cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
            docRefs: [refReusedBookmark],
          ),
        ],
        alreadyDoneCount: 1,
        pendingByCloud: const {
          CloudinaryStorageConfig.priyankaPoojaCloudName: 1,
          CloudinaryStorageConfig.anuRashmikaCloudName: 1,
        },
        knownThumbsByUrl: {urlAlready: existingThumb},
      );

      final progress = await service.runBackfill(scanResult: scan);

      expect(progress.uploaded, 2);
      expect(progress.reused, 1);
      expect(progress.failed, 0);
      expect(downloadedUrls.toSet(), {urlPriya, urlAnu});
      expect(uploadedTargets.length, 2);

      // Priya gallery & bookmark share the exact same debeuo9x0 thumbnail URL.
      final priyaThumb = refPriyaGallery.lastUpdate?['thumbnailUrl'] as String?;
      expect(priyaThumb, contains('/debeuo9x0/'));
      expect(refPriyaBookmark.lastUpdate?['thumbnailUrl'], equals(priyaThumb));

      // Anu gallery thumbnail goes straight to djr22nlx9.
      final anuThumb = refAnuGallery.lastUpdate?['thumbnailUrl'] as String?;
      expect(anuThumb, contains('/djr22nlx9/'));

      // Known thumbnail reused with zero download or upload!
      expect(refReusedBookmark.lastUpdate?['thumbnailUrl'], existingThumb);
    });

    test('respects maxImages batch limit', () async {
      var uploads = 0;
      final service = CloudinaryThumbnailBackfillService(
        downloader: (_) async => Uint8List.fromList([1, 2]),
        generator: (_) async => Uint8List.fromList([3, 4]),
        uploader: (_, {required targetCloudName, required filename}) async {
          uploads++;
          return 'https://res.cloudinary.com/$targetCloudName/image/upload/$filename';
        },
      );

      final refs = List.generate(5, (i) => _FakeDocRef('groups/g1/gallery/$i'));
      final scan = ThumbnailBackfillScanResult(
        items: [
          for (var i = 0; i < 5; i++)
            ThumbnailBackfillItem(
              imageUrl:
                  'https://res.cloudinary.com/debeuo9x0/image/upload/v1/p$i.jpg',
              cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
              docRefs: [refs[i]],
            ),
        ],
        alreadyDoneCount: 0,
        pendingByCloud: const {
          CloudinaryStorageConfig.priyankaPoojaCloudName: 5,
        },
      );

      final result = await service.runBackfill(maxImages: 2, scanResult: scan);
      expect(result.processed, 2);
      expect(result.uploaded, 2);
      expect(uploads, 2);
      expect(refs[2].lastUpdate, isNull);
    });

    test('runs inside BackgroundTaskService and ignores overlapping runs', () async {
      BackgroundTaskService.instance.resetForTests();
      final enteredDownloader = Completer<void>();
      final gate = Completer<void>();
      var taskStartedActive = false;
      var downloadCalls = 0;

      final service = CloudinaryThumbnailBackfillService(
        downloader: (_) async {
          downloadCalls++;
          taskStartedActive = BackgroundTaskService.instance.hasActiveTasks;
          if (!enteredDownloader.isCompleted) enteredDownloader.complete();
          await gate.future;
          return Uint8List.fromList([1, 2]);
        },
        generator: (_) async => Uint8List.fromList([3, 4]),
        uploader: (_, {required targetCloudName, required filename}) async =>
            'https://res.cloudinary.com/$targetCloudName/image/upload/$filename',
      );

      final scan = ThumbnailBackfillScanResult(
        items: [
          ThumbnailBackfillItem(
            imageUrl:
                'https://res.cloudinary.com/debeuo9x0/image/upload/v1/bg.jpg',
            cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
            docRefs: [_FakeDocRef('groups/g1/gallery/bg1')],
          ),
        ],
        alreadyDoneCount: 0,
        pendingByCloud: const {
          CloudinaryStorageConfig.priyankaPoojaCloudName: 1,
        },
      );

      final firstRun = service.runBackfill(scanResult: scan);
      await enteredDownloader.future;
      expect(BackgroundTaskService.instance.hasActiveTasks, isTrue);

      // Concurrent trigger must be ignored
      await service.runBackfill(scanResult: scan);
      expect(downloadCalls, 1);

      gate.complete();
      final result = await firstRun;
      expect(result.uploaded, 1);
      expect(taskStartedActive, isTrue);
      expect(BackgroundTaskService.instance.hasActiveTasks, isFalse);
      BackgroundTaskService.instance.resetForTests();
    });

    test('distinguishes decode failures from already-small skips without poisoning skipped cache', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = CloudinaryThumbnailBackfillService(
        downloader: (_) async => Uint8List.fromList([1, 2, 3]),
        resultGenerator: (raw) async => const ThumbnailGenerationResult(
          skipReason: ThumbnailSkipReason.decodeFailed,
        ),
        uploader: (_, {required targetCloudName, required filename}) async =>
            null,
      );

      final scan = ThumbnailBackfillScanResult(
        items: [
          ThumbnailBackfillItem(
            imageUrl:
                'https://res.cloudinary.com/debeuo9x0/image/upload/v1/webp.webp',
            cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
            docRefs: [_FakeDocRef('groups/g1/gallery/w1')],
          ),
        ],
        alreadyDoneCount: 0,
        pendingByCloud: const {
          CloudinaryStorageConfig.priyankaPoojaCloudName: 1,
        },
      );

      final result = await service.runBackfill(scanResult: scan);
      expect(result.skipped, 1);
      expect(result.skippedUnsupported, 1);
      expect(result.skippedAlreadySmall, 0);
      expect(result.statusMessage, contains('1 unsupported'));
      expect(
        prefs.getStringList('cloudinary_thumb_backfill_skipped_v2'),
        isEmpty,
      );
      // Unsupported item stays eligible on retry instead of disappearing.
      expect(result.lastScan?.totalPending, 1);
    });

    test('pauses cleanly on Firestore resource-exhausted and caches uploaded thumbUrl for reuse', () async {
      var uploads = 0;
      final service = CloudinaryThumbnailBackfillService(
        downloader: (_) async => Uint8List.fromList([1, 2, 3]),
        resultGenerator: (_) async => ThumbnailGenerationResult(
          bytes: Uint8List.fromList([9, 8, 7]),
        ),
        uploader: (_, {required targetCloudName, required filename}) async {
          uploads++;
          return 'https://res.cloudinary.com/$targetCloudName/image/upload/$filename';
        },
      );

      final quotaRef = _QuotaFailingDocRef('groups/g1/gallery/q1');
      final secondRef = _FakeDocRef('groups/g1/gallery/q2');
      final url1 =
          'https://res.cloudinary.com/debeuo9x0/image/upload/v1/q1.jpg';
      final url2 =
          'https://res.cloudinary.com/debeuo9x0/image/upload/v1/q2.jpg';

      final scan = ThumbnailBackfillScanResult(
        items: [
          ThumbnailBackfillItem(
            imageUrl: url1,
            cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
            docRefs: [quotaRef],
          ),
          ThumbnailBackfillItem(
            imageUrl: url2,
            cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
            docRefs: [secondRef],
          ),
        ],
        alreadyDoneCount: 0,
        pendingByCloud: const {
          CloudinaryStorageConfig.priyankaPoojaCloudName: 2,
        },
      );

      final paused = await service.runBackfill(scanResult: scan);
      expect(paused.pausedByQuota, isTrue);
      expect(paused.processed, 1);
      expect(uploads, 1); // Stopped immediately without wasting bandwidth on item 2
      expect(paused.statusMessage, contains('Firestore quota'));

      // Re-running after quota resets reuses the cached thumbUrl for item 1.
      final recoveredRef = _FakeDocRef('groups/g1/gallery/q1');
      final resumed = await service.runBackfill(
        scanResult: ThumbnailBackfillScanResult(
          items: [
            ThumbnailBackfillItem(
              imageUrl: url1,
              cloudName: CloudinaryStorageConfig.priyankaPoojaCloudName,
              docRefs: [recoveredRef],
            ),
          ],
          alreadyDoneCount: 0,
          pendingByCloud: const {
            CloudinaryStorageConfig.priyankaPoojaCloudName: 1,
          },
        ),
      );
      expect(resumed.reused, 1);
      expect(uploads, 1); // Zero re-upload!
      expect(recoveredRef.lastUpdate?['thumbnailUrl'], isNotNull);
    });
  });
}
