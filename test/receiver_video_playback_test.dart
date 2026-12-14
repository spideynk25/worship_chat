import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:worship_chat/common/utils/chat_video_loader.dart';
import 'package:worship_chat/common/utils/media_cache_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/chat/widgets/display_messages.dart';
import 'package:worship_chat/features/chat/widgets/sender_message_card.dart';

class _FakeDio extends Fake implements Dio {
  int downloadCalls = 0;
  Future<Response<dynamic>> Function(String urlPath, String savePath)?
      onDownload;

  @override
  Future<Response<dynamic>> download(
    String urlPath,
    dynamic savePath, {
    ProgressCallback? onReceiveProgress,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
    bool deleteOnError = true,
    FileAccessMode fileAccessMode = FileAccessMode.write,
    String lengthHeader = Headers.contentLengthHeader,
    Object? data,
    Options? options,
  }) async {
    downloadCalls++;
    final path = savePath as String;
    if (onDownload != null) {
      return onDownload!(urlPath, path);
    }
    await File(path).writeAsBytes(const [0, 0, 0, 24, 102, 116, 121, 112]);
    return Response<dynamic>(
      requestOptions: RequestOptions(path: urlPath),
      statusCode: 200,
      headers: Headers.fromMap({
        'content-type': ['video/mp4'],
      }),
    );
  }
}

class _FakeVideoPlayerController extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  _FakeVideoPlayerController({
    required this.shouldThrowOnInit,
    this.duration = const Duration(seconds: 25),
  }) : super(const VideoPlayerValue(duration: Duration.zero));

  final bool shouldThrowOnInit;
  final Duration duration;
  bool disposed = false;

  @override
  int get playerId => VideoPlayerController.kUninitializedPlayerId;

  @override
  String get dataSource => '';

  @override
  DataSourceType get dataSourceType => DataSourceType.network;

  @override
  Future<void> initialize() async {
    if (shouldThrowOnInit) {
      throw StateError('Simulated codec or network failure');
    }
    value = value.copyWith(
      isInitialized: true,
      duration: duration,
      size: const Size(720, 1280),
    );
  }

  @override
  Future<void> setVolume(double volume) async {
    value = value.copyWith(volume: volume);
  }

  @override
  Future<void> pause() async {
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> play() async {
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> setLooping(bool looping) async {
    value = value.copyWith(isLooping: looping);
  }

  @override
  Future<void> seekTo(Duration position) async {
    value = value.copyWith(position: position);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    super.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late MediaCacheService cache;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('receiver_video_test_');
    cache = MediaCacheService();
    cache.clearMemoryCacheForTests();
    cache.cacheDirForTests = tempDir.path;
    ChatVideoLoader.resetForTests();
  });

  tearDown(() async {
    ChatVideoLoader.resetForTests();
    cache.dioForTests = null;
    cache.cacheDirForTests = null;
    cache.clearMemoryCacheForTests();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Video URL and Cloudinary compatibility helpers', () {
    test('extractMediaUrlOrRaw normalizes JSON wrappers and http Cloudinary URLs', () {
      expect(
        extractMediaUrlOrRaw(
          ' {"url": "http://res.cloudinary.com/demo/video/upload/v1/rec.mp4", "groupId": "g1"} ',
        ),
        'https://res.cloudinary.com/demo/video/upload/v1/rec.mp4',
      );
      expect(extractMediaUrlOrRaw('  null  '), isNull);
      expect(extractMediaUrlOrRaw('   '), isNull);
    });

    test('getCompatibleCloudinaryVideoUrl adds H.264/MP4 transform and normalizes container', () {
      expect(
        getCompatibleCloudinaryVideoUrl(
          'https://res.cloudinary.com/debeuo9x0/video/upload/v1734/xrecorder_video.mkv?t=1',
        ),
        'https://res.cloudinary.com/debeuo9x0/video/upload/f_mp4,vc_h264/v1734/xrecorder_video.mp4?t=1',
      );
      expect(
        getCompatibleCloudinaryVideoUrl(
          'https://res.cloudinary.com/debeuo9x0/video/upload/f_mp4,vc_h264/v1734/clip.mp4',
        ),
        isNull,
      );
      expect(
        getCompatibleCloudinaryVideoUrl('https://example.com/clip.mp4'),
        isNull,
      );
    });
  });

  group('MediaCacheService atomic caching & deduplication tests', () {
    test('deduplicates concurrent video downloads and uses .mp4 extension when URL has no extension', () async {
      final fakeDio = _FakeDio();
      final completer = Completer<void>();
      fakeDio.onDownload = (urlPath, savePath) async {
        await completer.future;
        await File(savePath).writeAsBytes(const [1, 2, 3, 4]);
        return Response<dynamic>(
          requestOptions: RequestOptions(path: urlPath),
          statusCode: 200,
          headers: Headers.fromMap({
            'content-type': ['video/mp4'],
          }),
        );
      };
      cache.dioForTests = fakeDio;

      const url = 'https://res.cloudinary.com/demo/video/upload/v1/stream_clip';
      final f1 = cache.getMediaPath(url, defaultExtension: 'mp4');
      final f2 = cache.getMediaPath(url, defaultExtension: 'mp4');
      completer.complete();

      final results = await Future.wait([f1, f2]);
      expect(fakeDio.downloadCalls, 1);
      expect(results[0], isNotNull);
      expect(results[0], results[1]);
      expect(results[0]!.endsWith('.mp4'), isTrue);
      expect(File(results[0]!).existsSync(), isTrue);
    });

    test('failed download or HTML error page cleans up temp files without polluting cache', () async {
      final fakeDio = _FakeDio();
      fakeDio.onDownload = (urlPath, savePath) async {
        await File(savePath).writeAsString('<html>Error</html>');
        return Response<dynamic>(
          requestOptions: RequestOptions(path: urlPath),
          statusCode: 200,
          headers: Headers.fromMap({
            'content-type': ['text/html; charset=utf-8'],
          }),
        );
      };
      cache.dioForTests = fakeDio;

      final res = await cache.getMediaPath(
        'https://res.cloudinary.com/demo/video/upload/v1/bad.mp4',
        defaultExtension: 'mp4',
      );
      expect(res, isNull);
      expect(tempDir.listSync(), isEmpty);
    });
  });

  group('ChatVideoLoader fallback resilience tests', () {
    test('streams via networkUrl even when cache download times out or returns null', () async {
      final fakeDio = _FakeDio()
        ..onDownload = (_, _) async => throw DioException(
              requestOptions: RequestOptions(path: ''),
              type: DioExceptionType.receiveTimeout,
            );
      cache.dioForTests = fakeDio;

      final attemptedNetworkUris = <String>[];
      ChatVideoLoader.networkControllerFactoryForTests = (uri) {
        attemptedNetworkUris.add(uri.toString());
        return _FakeVideoPlayerController(shouldThrowOnInit: false);
      };

      const url =
          'https://res.cloudinary.com/debeuo9x0/video/upload/v1/xrecorder.mp4';
      final loaded = await ChatVideoLoader.loadVideo(
        rawMediaData: url,
        useCachedMedia: true,
        cacheService: cache,
      );

      expect(loaded, isNotNull);
      expect(loaded!.resolvedUrl, url);
      expect(attemptedNetworkUris, [url]);
      await loaded.controller.dispose();
    });

    test('evicts corrupt cached file and falls back to networkUrl cleanly', () async {
      final fakeDio = _FakeDio();
      cache.dioForTests = fakeDio;

      // Seed corrupt cache file first via normal download
      const url =
          'https://res.cloudinary.com/debeuo9x0/video/upload/v1/corrupt.mp4';
      final cachedPath = await cache.getMediaPath(url, defaultExtension: 'mp4');
      expect(cachedPath, isNotNull);
      expect(File(cachedPath!).existsSync(), isTrue);

      var fileAttempts = 0;
      var networkAttempts = 0;
      ChatVideoLoader.fileControllerFactoryForTests = (_) {
        fileAttempts++;
        return _FakeVideoPlayerController(shouldThrowOnInit: true);
      };
      ChatVideoLoader.networkControllerFactoryForTests = (_) {
        networkAttempts++;
        return _FakeVideoPlayerController(shouldThrowOnInit: false);
      };

      final loaded = await ChatVideoLoader.loadVideo(
        rawMediaData: url,
        useCachedMedia: true,
        cacheService: cache,
      );

      expect(fileAttempts, 1);
      expect(networkAttempts, 1);
      expect(loaded, isNotNull);
      expect(File(cachedPath).existsSync(), isFalse);
      await loaded!.controller.dispose();
    });

    test('falls back to Cloudinary H.264/MP4 URL when raw stream fails decoder', () async {
      final fakeDio = _FakeDio()
        ..onDownload = (_, _) async => throw StateError('no cache');
      cache.dioForTests = fakeDio;

      final attemptedUris = <String>[];
      ChatVideoLoader.networkControllerFactoryForTests = (uri) {
        final str = uri.toString();
        attemptedUris.add(str);
        return _FakeVideoPlayerController(
          shouldThrowOnInit: !str.contains('f_mp4,vc_h264'),
        );
      };

      const rawUrl =
          'https://res.cloudinary.com/debeuo9x0/video/upload/v99/XRecorder_123.mkv';
      final loaded = await ChatVideoLoader.loadVideo(
        rawMediaData: rawUrl,
        useCachedMedia: true,
        cacheService: cache,
      );

      expect(loaded, isNotNull);
      expect(
        attemptedUris,
        [
          rawUrl,
          'https://res.cloudinary.com/debeuo9x0/video/upload/f_mp4,vc_h264/v99/XRecorder_123.mp4',
        ],
      );
      expect(
        loaded!.resolvedUrl,
        'https://res.cloudinary.com/debeuo9x0/video/upload/f_mp4,vc_h264/v99/XRecorder_123.mp4',
      );
      await loaded.controller.dispose();
    });
  });

  group('Receiver SenderMessageCard video widget tests', () {
    late Duration prevUpdateInterval;

    setUp(() {
      prevUpdateInterval = VisibilityDetectorController.instance.updateInterval;
      VisibilityDetectorController.instance.updateInterval = Duration.zero;
    });

    tearDown(() {
      VisibilityDetectorController.instance.updateInterval = prevUpdateInterval;
    });

    testWidgets('received video with caption renders playable controls via network stream without full upfront cache', (tester) async {
      final fakeDio = _FakeDio()
        ..onDownload = (_, _) async => throw DioException(
              requestOptions: RequestOptions(path: ''),
              type: DioExceptionType.receiveTimeout,
            );
      cache.dioForTests = fakeDio;

      ChatVideoLoader.networkControllerFactoryForTests = (_) =>
          _FakeVideoPlayerController(
            shouldThrowOnInit: false,
            duration: const Duration(seconds: 25),
          );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SenderMessageCard(
                message:
                    'Recorded by XRecorder: https://play.google.com/store/apps/details?id=videoeditor.videorecorder.screenrecorder',
                date: '1:19 PM',
                messageType: 'video',
                fileMessageData:
                    'https://res.cloudinary.com/debeuo9x0/video/upload/v1/xrecorder.mp4',
                onRightSwipe: () {},
                repliedText: '',
                username: 'Priyanka Pooja',
                repliedMessageType: 'text',
                messageId: 'msg_recv_1',
              ),
            ),
          ),
        ),
      );

      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Failed to load video'), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.text('00:25'), findsOneWidget);
      expect(find.textContaining('Recorded by XRecorder:'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('received video shows Tap to retry when all sources fail and recovers on tap', (tester) async {
      final fakeDio = _FakeDio()
        ..onDownload = (_, _) async => throw StateError('offline');
      cache.dioForTests = fakeDio;

      var failPlayback = true;
      ChatVideoLoader.networkControllerFactoryForTests = (_) =>
          _FakeVideoPlayerController(shouldThrowOnInit: failPlayback);

      Future<void> pumpUntil(Finder finder) async {
        for (var i = 0; i < 30; i++) {
          await tester.pump();
          if (finder.evaluate().isNotEmpty) return;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DisplayMessages(
              message: 'Recorded by XRecorder',
              messageType: 'video',
              fileMessageData:
                  'https://res.cloudinary.com/debeuo9x0/video/upload/v1/retry.mp4',
              isPreviewable: true,
              useCachedMedia: true,
              messageId: 'msg_retry_1',
            ),
          ),
        ),
      );

      await pumpUntil(find.text('Failed to load video'));

      expect(find.text('Failed to load video'), findsOneWidget);
      expect(find.text('Tap to retry'), findsOneWidget);

      failPlayback = false;
      await tester.tap(find.text('Tap to retry'));
      await pumpUntil(find.byIcon(Icons.play_arrow_rounded));

      expect(find.text('Failed to load video'), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
