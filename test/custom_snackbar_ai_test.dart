import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';

class _FakeAiSettingsNotifier extends AiAssistantSettingsNotifier {
  final AiAssistantSettings initial;

  _FakeAiSettingsNotifier(this.initial);

  @override
  AiAssistantSettings build() => initial;
}

Future<void> _pumpSnackBarHarness(
  WidgetTester tester, {
  AiAssistantSettings? scopedSettings,
  void Function(BuildContext context)? onTrigger,
  Size viewportSize = const Size(400, 800),
}) async {
  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  late BuildContext capturedContext;

  final app = MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) {
          capturedContext = context;
          return Center(
            child: ElevatedButton(
              onPressed: () {
                if (onTrigger != null) {
                  onTrigger(context);
                } else {
                  AppSnackBar.success(context, 'Task copied');
                }
              },
              child: const Text('Trigger'),
            ),
          );
        },
      ),
    ),
  );

  if (scopedSettings != null) {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiAssistantSettingsProvider.overrideWith(
            () => _FakeAiSettingsNotifier(scopedSettings),
          ),
        ],
        child: app,
      ),
    );
  } else {
    await tester.pumpWidget(app);
  }
  await tester.pump();
  expect(capturedContext.mounted, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    sakuraAiEnabledNotifier.value = true;
    sakuraAiCharacterNotifier.value = AiCharacterId.sakura;
  });

  tearDown(() {
    sakuraAiEnabledNotifier.value = true;
    sakuraAiCharacterNotifier.value = AiCharacterId.sakura;
  });

  group('AppSnackBar AI companion voice & avatar', () {
    testWidgets('renders each AI companion with her avatar, persona voice, and exact message', (
      tester,
    ) async {
      final expectations = <AiCharacterId, String>{
        AiCharacterId.sakura: '🖤 Sakura says • All set!',
        AiCharacterId.hinata: '🖤 Hinata says • All done for you...',
        AiCharacterId.nami: '🖤 Nami says • Handled smoothly!',
        AiCharacterId.makima: '🖤 Makima says • Taken care of.',
      };

      for (final entry in expectations.entries) {
        final characterId = entry.key;
        final expectedHeader = entry.value;
        final profile = aiCharacterById(characterId);

        sakuraAiCharacterNotifier.value = characterId;
        await _pumpSnackBarHarness(tester);

        await tester.tap(find.text('Trigger'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(Key('app_snackbar_ai_card_${characterId.name}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('app_snackbar_ai_avatar_${characterId.name}')),
          findsOneWidget,
        );
        expect(find.text(expectedHeader), findsOneWidget);
        expect(find.text(profile.sanctuaryRole), findsOneWidget);
        expect(find.text('Task copied'), findsOneWidget);
        expect(find.textContaining('🌸'), findsNothing);
        expect(find.textContaining('🍊'), findsNothing);
        expect(find.textContaining('🦊'), findsNothing);
        expect(find.textContaining('💜'), findsNothing);

        final imageWidget = tester.widget<Image>(
          find.byKey(ValueKey('snackbar_${profile.assetPath}')),
        );
        final imageProvider = imageWidget.image;
        final resolvedAsset = imageProvider is ResizeImage
            ? imageProvider.imageProvider as AssetImage
            : imageProvider as AssetImage;
        expect(resolvedAsset.assetName, profile.assetPath);
      }
    });

    testWidgets('updates live when character changes or AI companion is disabled', (
      tester,
    ) async {
      await _pumpSnackBarHarness(tester);
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('app_snackbar_ai_card_sakura')), findsOneWidget);
      expect(find.text('🖤 Sakura says • All set!'), findsOneWidget);

      sakuraAiCharacterNotifier.value = AiCharacterId.hinata;
      await tester.pump();
      expect(find.byKey(const Key('app_snackbar_ai_card_hinata')), findsOneWidget);
      expect(find.text('🖤 Hinata says • All done for you...'), findsOneWidget);

      sakuraAiEnabledNotifier.value = false;
      await tester.pump();
      expect(find.byKey(const Key('app_snackbar_neutral_card')), findsOneWidget);
      expect(find.text('Task copied'), findsOneWidget);
      expect(find.textContaining('says'), findsNothing);
    });

    testWidgets('respects ProviderScope aiAssistantSettingsProvider overrides', (
      tester,
    ) async {
      await _pumpSnackBarHarness(
        tester,
        scopedSettings: const AiAssistantSettings(
          enabled: true,
          character: AiCharacterId.makima,
        ),
        onTrigger: (ctx) {
          AppSnackBar.error(ctx, 'Failed to sync backup');
        },
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('app_snackbar_ai_card_makima')), findsOneWidget);
      expect(
        find.text('🖤 Makima says • Needs your attention.'),
        findsOneWidget,
      );
      expect(find.text('Fuck Toy of Queen Rashmika'), findsOneWidget);
      expect(find.text('Failed to sync backup'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpSnackBarHarness(
        tester,
        scopedSettings: const AiAssistantSettings(
          enabled: false,
          character: AiCharacterId.makima,
        ),
      );
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('app_snackbar_neutral_card')), findsOneWidget);
    });

    testWidgets('preserves explicit title, action callback, showSnackBar utility, and tight 320px width', (
      tester,
    ) async {
      sakuraAiCharacterNotifier.value = AiCharacterId.nami;
      var actionPressed = false;

      await _pumpSnackBarHarness(
        tester,
        viewportSize: const Size(320, 568),
        onTrigger: (ctx) {
          showSnackBar(
            context: ctx,
            content: 'Delivered a rather long royal status confirmation message to the chat room.',
            title: 'Wallpaper Updated',
            actionLabel: 'View Chat',
            onAction: () => actionPressed = true,
          );
        },
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);
      expect(find.text('🖤 Nami says'), findsOneWidget);
      expect(find.text('Fuck Toy of Queen Pooja'), findsOneWidget);
      expect(find.text('Wallpaper Updated'), findsOneWidget);
      expect(
        find.text(
          'Delivered a rather long royal status confirmation message to the chat room.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('View Chat'));
      await tester.pump();
      expect(actionPressed, isTrue);
    });
  });
}
