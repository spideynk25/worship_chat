import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/ai_companion_bottom_sheet.dart';
import 'package:worship_chat/features/assistant/models/ai_assistant_models.dart';
import 'package:worship_chat/features/assistant/providers/ai_assistant_providers.dart';

class _FakeAiSettingsNotifier extends AiAssistantSettingsNotifier {
  final AiAssistantSettings initial;

  _FakeAiSettingsNotifier(this.initial);

  @override
  AiAssistantSettings build() => initial;
}

Future<void> _pumpSheetHost(
  WidgetTester tester, {
  required VoidCallback Function(BuildContext context) onOpen,
  AiAssistantSettings? scopedSettings,
  Size viewportSize = const Size(400, 800),
  EdgeInsets viewInsets = EdgeInsets.zero,
}) async {
  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewInsets = FakeViewPadding(
    left: viewInsets.left,
    top: viewInsets.top,
    right: viewInsets.right,
    bottom: viewInsets.bottom,
  );
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);

  final app = MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: onOpen(context),
            child: const Text('Open Sheet'),
          ),
        ),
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    aiCompanionEnabledNotifier.value = true;
    aiCompanionCharacterNotifier.value = AiCharacterId.sakura;
  });

  group('AiCompanionBottomSheet & showAiModalBottomSheet', () {
    for (final character in AiCharacterId.values) {
      testWidgets(
        'renders ${character.name} companion avatar, Queen Fuck Toy badge, and speech cue cleanly',
        (tester) async {
          aiCompanionCharacterNotifier.value = character;
          final profile = aiCharacterById(character);

          await _pumpSheetHost(
            tester,
            scopedSettings: AiAssistantSettings(
              enabled: true,
              character: character,
            ),
            onOpen: (ctx) => () {
              showAiModalBottomSheet<void>(
                context: ctx,
                cueHint: 'organising your sanctuary actions',
                scrollable: true,
                builder: (_) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    ListTile(
                      title: Text(
                        'Sample Sheet Option',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              );
            },
          );

          await tester.tap(find.text('Open Sheet'));
          await tester.pumpAndSettle();

          expect(
            find.byKey(Key('app_sheet_ai_card_${character.name}')),
            findsOneWidget,
          );
          expect(
            find.byKey(Key('app_sheet_ai_avatar_${character.name}')),
            findsOneWidget,
          );
          expect(
            find.textContaining('🖤 ${profile.shortName}'),
            findsOneWidget,
          );
          expect(find.text(profile.sanctuaryRole), findsOneWidget);
          expect(find.text('Sample Sheet Option'), findsOneWidget);

          for (final forbidden in const ['🌸', '🍊', '🦊', '💜']) {
            expect(find.textContaining(forbidden), findsNothing);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'falls back cleanly to neutral dark sheet when AI is disabled and updates live when toggled',
      (tester) async {
        aiCompanionEnabledNotifier.value = false;
        aiCompanionCharacterNotifier.value = AiCharacterId.nami;

        await _pumpSheetHost(
          tester,
          onOpen: (ctx) => () {
            showAiModalBottomSheet<void>(
              context: ctx,
              cueHint: 'picking media to share',
              builder: (_) => const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Share Options Body',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            );
          },
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('app_sheet_neutral_card')), findsOneWidget);
        expect(find.byKey(const Key('app_sheet_ai_avatar_nami')), findsNothing);
        expect(find.text('Share Options Body'), findsOneWidget);

        // Live-toggle AI on -> switches immediately to Nami's companion sheet.
        aiCompanionEnabledNotifier.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const Key('app_sheet_ai_card_nami')), findsOneWidget);
        expect(find.byKey(const Key('app_sheet_ai_avatar_nami')), findsOneWidget);
        expect(find.text('Fuck Toy of Queen Pooja'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'scrolls cleanly without pixel overflow on compact 320x568 viewport with raised keyboard',
      (tester) async {
        await _pumpSheetHost(
          tester,
          viewportSize: const Size(320, 568),
          viewInsets: const EdgeInsets.only(bottom: 240),
          scopedSettings: const AiAssistantSettings(
            enabled: true,
            character: AiCharacterId.makima,
          ),
          onOpen: (ctx) => () {
            showAiModalBottomSheet<void>(
              context: ctx,
              avoidKeyboard: true,
              scrollable: true,
              cueHint: 'adding a shared task',
              contentPadding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              builder: (_) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 6; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                        decoration: InputDecoration(
                          labelText: 'Field $i',
                        ),
                      ),
                    ),
                  ElevatedButton(
                    onPressed: () {},
                    child: const Text('Submit Task'),
                  ),
                ],
              ),
            );
          },
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('app_sheet_ai_card_makima')),
          findsOneWidget,
        );
        expect(find.text('Fuck Toy of Queen Rashmika'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'works seamlessly inside DraggableScrollableSheet with AiCompanionBottomSheetHeader',
      (tester) async {
        aiCompanionCharacterNotifier.value = AiCharacterId.hinata;

        await _pumpSheetHost(
          tester,
          onOpen: (ctx) => () {
            showModalBottomSheet<void>(
              context: ctx,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => DraggableScrollableSheet(
                initialChildSize: 0.55,
                minChildSize: 0.35,
                maxChildSize: 0.9,
                expand: false,
                builder: (_, scrollController) => AiCompanionBottomSheet(
                  expandChild: true,
                  badgeIcon: Icons.visibility_rounded,
                  cueHint: 'showing who viewed this status',
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: 20,
                    itemBuilder: (_, idx) => ListTile(
                      title: Text(
                        'Viewer $idx',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );

        await tester.tap(find.text('Open Sheet'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('app_sheet_ai_card_hinata')),
          findsOneWidget,
        );
        expect(find.text('Fuck Toy of Queen Priyanka'), findsOneWidget);
        expect(find.text('Viewer 0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
