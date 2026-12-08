import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' hide ProgressCallback;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:worship_chat/common/screens/google_lens_screen.dart';
import 'package:worship_chat/common/utils/google_lens_service.dart';
import 'package:worship_chat/features/chat/widgets/display_messages.dart';
import 'package:worship_chat/features/chat/widgets/message_reaction_dialog.dart';
import 'package:worship_chat/features/group/screens/folder_gallery_screen.dart';

class _FakeWebViewPlatform extends WebViewPlatform {
  final List<_FakePlatformWebViewController> controllers = [];

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    final controller = _FakePlatformWebViewController(params);
    controllers.add(controller);
    return controller;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) {
    return _FakePlatformNavigationDelegate(params);
  }

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) {
    return _FakePlatformWebViewWidget(params);
  }
}

class _FakePlatformWebViewController extends PlatformWebViewController {
  _FakePlatformWebViewController(super.params) : super.implementation();

  final List<String> loadedUrls = [];
  final List<String> history = [];
  int historyIndex = -1;
  _FakePlatformNavigationDelegate? delegate;
  bool goBackCalled = false;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setUserAgent(String? userAgent) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {
    delegate = handler as _FakePlatformNavigationDelegate;
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    final url = params.uri.toString();
    loadedUrls.add(url);
    if (historyIndex < history.length - 1) {
      history.removeRange(historyIndex + 1, history.length);
    }
    history.add(url);
    historyIndex = history.length - 1;
    delegate?.onPageStarted?.call(url);
    delegate?.onProgress?.call(100);
    delegate?.onPageFinished?.call(url);
  }

  @override
  Future<String?> getTitle() async => 'Google Lens Results';

  @override
  Future<bool> canGoBack() async => historyIndex > 0;

  @override
  Future<bool> canGoForward() async =>
      historyIndex >= 0 && historyIndex < history.length - 1;

  @override
  Future<void> goBack() async {
    goBackCalled = true;
    if (historyIndex > 0) {
      historyIndex--;
      final url = history[historyIndex];
      delegate?.onUrlChange?.call(UrlChange(url: url));
    }
  }

  @override
  Future<void> goForward() async {
    if (historyIndex < history.length - 1) {
      historyIndex++;
      final url = history[historyIndex];
      delegate?.onUrlChange?.call(UrlChange(url: url));
    }
  }

  @override
  Future<void> reload() async {
    if (historyIndex >= 0 && historyIndex < history.length) {
      final url = history[historyIndex];
      delegate?.onPageStarted?.call(url);
      delegate?.onPageFinished?.call(url);
    }
  }
}

class _FakePlatformNavigationDelegate extends PlatformNavigationDelegate {
  _FakePlatformNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageStarted;
  PageEventCallback? onPageFinished;
  ProgressCallback? onProgress;
  WebResourceErrorCallback? onWebResourceError;
  UrlChangeCallback? onUrlChange;

  @override
  Future<void> setOnNavigationRequest(
    NavigationRequestCallback onNavigationRequest,
  ) async {
    this.onNavigationRequest = onNavigationRequest;
  }

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {
    this.onPageStarted = onPageStarted;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    this.onPageFinished = onPageFinished;
  }

  @override
  Future<void> setOnProgress(ProgressCallback onProgress) async {
    this.onProgress = onProgress;
  }

  @override
  Future<void> setOnWebResourceError(
    WebResourceErrorCallback onWebResourceError,
  ) async {
    this.onWebResourceError = onWebResourceError;
  }

  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async {
    this.onUrlChange = onUrlChange;
  }

  @override
  Future<void> setOnHttpAuthRequest(
    HttpAuthRequestCallback onHttpAuthRequest,
  ) async {}

  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback onHttpError) async {}

  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback onSslAuthError) async {}
}

class _FakePlatformWebViewWidget extends PlatformWebViewWidget {
  _FakePlatformWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      key: Key('fake_lens_webview'),
      child: Center(child: Text('Fake WebView')),
    );
  }
}

class _MockLensUploadAdapter implements HttpClientAdapter {
  _MockLensUploadAdapter({
    required this.statusCode,
    this.locationHeader,
    this.onRequest,
  });

  final int statusCode;
  final String? locationHeader;
  final void Function(RequestOptions options)? onRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    onRequest?.call(options);
    if (requestStream != null) {
      await requestStream.drain<void>();
    }
    return ResponseBody.fromBytes(
      utf8.encode(''),
      statusCode,
      headers: {
        if (locationHeader != null) 'location': [locationHeader!],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GoogleLensService tests', () {
    test('buildLensWebUrl builds encoded HTTPS URL cleanly', () {
      const imageUrl =
          'http://res.cloudinary.com/worship/image/upload/f_auto,q_auto/v1/temple.jpg';
      final lensUrl = GoogleLensService.buildLensWebUrl(imageUrl);
      expect(lensUrl, startsWith('https://lens.google.com/uploadbyurl?url='));
      expect(
        lensUrl,
        contains(
          Uri.encodeComponent(
            'https://res.cloudinary.com/worship/image/upload/v1/temple.jpg',
          ),
        ),
      );
    });

    test('classifyNavigationUrl keeps web results in-app and blocks external schemes', () {
      final httpsResult = GoogleLensService.classifyNavigationUrl(
        'https://lens.google.com/search?vsrid=abc',
      );
      expect(httpsResult.allowInWebView, isTrue);
      expect(httpsResult.fallbackWebUrl, isNull);

      final appSchemeResult = GoogleLensService.classifyNavigationUrl(
        'googleapp://lens?url=abc',
      );
      expect(appSchemeResult.allowInWebView, isFalse);
      expect(appSchemeResult.fallbackWebUrl, isNull);

      final intentWithFallback = GoogleLensService.classifyNavigationUrl(
        'intent://www.google.com/search#Intent;scheme=https;package=com.google.android.googlequicksearchbox;S.browser_fallback_url=https%3A%2F%2Fwww.google.com%2Fsearch%3Fq%3Dtemple;end',
      );
      expect(intentWithFallback.allowInWebView, isFalse);
      expect(
        intentWithFallback.fallbackWebUrl,
        'https://www.google.com/search?q=temple',
      );
    });

    test('uploadLocalImageForLensUrl posts file and resolves redirect location', () async {
      final tempDir = Directory.systemTemp.createTempSync('lens_upload_test_');
      final imageFile = File('${tempDir.path}/sample.jpg')
        ..writeAsBytesSync([255, 216, 255, 217]);

      RequestOptions? capturedOptions;
      final dio = Dio()
        ..httpClientAdapter = _MockLensUploadAdapter(
          statusCode: 303,
          locationHeader:
              'https://www.google.com/search?vsrid=test123&udm=26&source=lns.web.ukn',
          onRequest: (options) => capturedOptions = options,
        );

      final result = await GoogleLensService.uploadLocalImageForLensUrl(
        imageFile.path,
        dio: dio,
      );

      expect(
        result,
        'https://www.google.com/search?vsrid=test123&udm=26&source=lns.web.ukn',
      );
      expect(capturedOptions?.uri.toString(), 'https://lens.google.com/v3/upload');
      expect(capturedOptions?.followRedirects, isFalse);

      final missingResult = await GoogleLensService.uploadLocalImageForLensUrl(
        '${tempDir.path}/missing.jpg',
        dio: dio,
      );
      expect(missingResult, isNull);

      tempDir.deleteSync(recursive: true);
    });

    test('search uploads local image and launches browser fallback when WebView is unavailable', () async {
      final tempDir = Directory.systemTemp.createTempSync('lens_desktop_fb_');
      final imageFile = File('${tempDir.path}/local_desktop.jpg')
        ..writeAsBytesSync([255, 216, 255, 217]);

      Uri? launchedUri;
      final ok = await GoogleLensService.search(
        localPath: imageFile.path,
        allowInAppWebViewOverride: false,
        showFeedback: false,
        localUploadHandlerOverride: (_) async =>
            'https://lens.google.com/search?vsrid=desktop999',
        launchUrlOverride: (uri, _) async {
          launchedUri = uri;
          return true;
        },
      );

      expect(ok, isTrue);
      expect(
        launchedUri?.toString(),
        'https://lens.google.com/search?vsrid=desktop999',
      );
      tempDir.deleteSync(recursive: true);
    });

    testWidgets('GoogleLensIcon renders correctly in multi-color and monochrome', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                GoogleLensIcon(size: 24),
                GoogleLensIcon(size: 32, color: Colors.white, useGoogleColors: false),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(GoogleLensIcon), findsNWidgets(2));
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('search returns false when no valid url or local file exists', (tester) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () async {
                    result = await GoogleLensService.search(
                      context: context,
                      imageUrl: '',
                      localPath: '/non/existent/path.jpg',
                      showFeedback: false,
                    );
                  },
                  child: const Text('Search Lens'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Search Lens'));
      await tester.pumpAndSettle();

      expect(result, isFalse);
    });

    testWidgets(
      'search opens GoogleLensScreen inside app for remote image URL',
      (tester) async {
        final fakePlatform = _FakeWebViewPlatform();
        WebViewPlatform.instance = fakePlatform;

        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () async {
                      result = await GoogleLensService.search(
                        context: context,
                        imageUrl: 'http://res.cloudinary.com/demo/image/upload/v1/devi.jpg',
                      );
                    },
                    child: const Text('Open Lens'),
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Lens'));
        await tester.pumpAndSettle();

        expect(result, isTrue);
        expect(find.byType(GoogleLensScreen), findsOneWidget);
        expect(find.byKey(const Key('fake_lens_webview')), findsOneWidget);
        expect(find.text('Google Lens'), findsOneWidget);
        expect(fakePlatform.controllers, hasLength(1));
        expect(
          fakePlatform.controllers.single.loadedUrls.single,
          GoogleLensService.buildLensWebUrl(
            'https://res.cloudinary.com/demo/image/upload/v1/devi.jpg',
          ),
        );
      },
    );

    testWidgets(
      'search opens GoogleLensScreen inside app for local-only photo and uploads to Lens',
      (tester) async {
        final fakePlatform = _FakeWebViewPlatform();
        WebViewPlatform.instance = fakePlatform;

        final tempDir = Directory.systemTemp.createTempSync('lens_local_flow_');
        final photo = File('${tempDir.path}/local_photo.jpg')
          ..writeAsBytesSync([255, 216, 255, 217]);

        String? uploadedPath;
        bool? result;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () async {
                      result = await GoogleLensService.search(
                        context: context,
                        localPath: photo.path,
                        localUploadHandlerOverride: (path) async {
                          uploadedPath = path;
                          return 'https://www.google.com/search?vsrid=local123';
                        },
                      );
                    },
                    child: const Text('Open Local Lens'),
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Local Lens'));
        await tester.pumpAndSettle();

        expect(result, isTrue);
        expect(uploadedPath, photo.path);
        expect(find.byType(GoogleLensScreen), findsOneWidget);
        expect(
          fakePlatform.controllers.single.loadedUrls.single,
          'https://www.google.com/search?vsrid=local123',
        );

        tempDir.deleteSync(recursive: true);
      },
    );

    testWidgets(
      'GoogleLensScreen renders gracefully on 360px phone when upload fails',
      (tester) async {
        tester.view.physicalSize = const Size(360, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakePlatform = _FakeWebViewPlatform();
        WebViewPlatform.instance = fakePlatform;

        await tester.pumpWidget(
          MaterialApp(
            home: GoogleLensScreen(
              localImagePath: '/tmp/offline_photo.jpg',
              localUploadHandler: (_) async => null,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Try Again'), findsOneWidget);
        expect(find.text('Open Externally'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'GoogleLensScreen Web Back button steps back inside in-app WebView history',
      (tester) async {
        final fakePlatform = _FakeWebViewPlatform();
        WebViewPlatform.instance = fakePlatform;

        await tester.pumpWidget(
          const MaterialApp(
            home: GoogleLensScreen(
              initialUrl: 'https://lens.google.com/uploadbyurl?url=https%3A%2F%2Fexample.com%2Fa.jpg',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final controller = fakePlatform.controllers.single;
        await controller.loadRequest(
          LoadRequestParams(uri: Uri.parse('https://example.com/result-page')),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Web Back'), findsOneWidget);
        await tester.tap(find.byTooltip('Web Back'));
        await tester.pumpAndSettle();

        expect(controller.goBackCalled, isTrue);
        expect(find.byType(GoogleLensScreen), findsOneWidget);
      },
    );
  });

  group('Chats integration tests', () {
    testWidgets('MediaPreviewWidget displays Google Lens action button for images', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaPreviewWidget(
            mediaType: 'image',
            mediaUrl: 'https://example.com/test_image.jpg',
            showAppBar: true,
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byTooltip('Search with Google Lens'), findsOneWidget);
      expect(find.byType(GoogleLensIcon), findsOneWidget);
    });

    testWidgets('MessageReactionDialog shows Lens action when onGoogleLens callback is provided', (tester) async {
      bool lensTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    MessageReactionDialog.show(
                      context: context,
                      targetRect: const Rect.fromLTWH(100, 100, 200, 60),
                      currentUserId: 'user1',
                      reactions: {},
                      onReactionSelected: (_) {},
                      onGoogleLens: () {
                        lensTapped = true;
                      },
                    );
                  },
                  child: const Text('Show Menu'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Menu'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Lens'), findsOneWidget);
      expect(find.byType(GoogleLensIcon), findsOneWidget);

      await tester.tap(find.byTooltip('Lens'));
      await tester.pumpAndSettle();

      expect(lensTapped, isTrue);
    });
  });

  group('Gallery and Slideshow integration tests', () {
    testWidgets('FolderGalleryScreen fullscreen viewer displays Google Lens button', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('lens_test_dir_');
      final testPhoto = File('${tempDir.path}/goddess.jpg');
      testPhoto.writeAsBytesSync([255, 216, 255, 217]);

      await tester.pumpWidget(
        MaterialApp(
          home: ProviderScope(
            child: FolderGalleryScreen(
              initialFolderPath: tempDir.path,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(ValueKey('grid_photo_${testPhoto.path}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byTooltip('Search with Google Lens'), findsOneWidget);
      expect(find.byType(GoogleLensIcon), findsOneWidget);

      tempDir.deleteSync(recursive: true);
    });

    test('search uploads local image and launches browser fallback when WebView is unavailable', () async {
      final tempDir = Directory.systemTemp.createTempSync('lens_desktop_fb_');
      final imageFile = File('${tempDir.path}/local_desktop.jpg')
        ..writeAsBytesSync([255, 216, 255, 217]);

      Uri? launchedUri;
      final ok = await GoogleLensService.search(
        localPath: imageFile.path,
        allowInAppWebViewOverride: false,
        showFeedback: false,
        localUploadHandlerOverride: (_) async =>
            'https://lens.google.com/search?vsrid=desktop999',
        launchUrlOverride: (uri, _) async {
          launchedUri = uri;
          return true;
        },
      );

      expect(ok, isTrue);
      expect(
        launchedUri?.toString(),
        'https://lens.google.com/search?vsrid=desktop999',
      );
      tempDir.deleteSync(recursive: true);
    });
  });
}
