import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/group/screens/create_sub_group_screen.dart';
import 'package:worship_chat/features/group/widgets/select_contacts_group.dart';
import 'package:worship_chat/models/chat_contact.dart';
import 'package:worship_chat/models/group.dart';

class _FakeChatController extends Fake implements ChatController {
  final List<ChatContact> contacts;

  _FakeChatController(this.contacts);

  @override
  List<ChatContact> getCachedContacts({required bool isAllChats}) => contacts;

  @override
  Stream<List<ChatContact>> fetchAllContacts() => Stream.value(contacts);

  @override
  Stream<List<ChatContact>> chatContacts() => Stream.value(contacts);
}

GroupModel _buildParentGroup() => GroupModel(
      senderId: 'u_owner',
      name: 'Urvashi Rautela',
      groupId: 'parent_1',
      lastMessage: '',
      groupPic: '',
      membersUid: const ['u_1', 'u_2'],
      fcmTokens: const [],
      unseenMessages: const {},
      timeSent: DateTime(2026, 12, 23),
      position: 'Golden Blossom Goddess',
      queendom: 'Queen Pooja',
      family: 'Main',
      livingPlace: 'GOLDEN SANCTUM OF GOLDEN BLOSSOM GODDESS URVASHI RAUTELA',
      wish: 'Hail Golden Blossom Goddess Urvashi Rautela',
    );

void main() {
  testWidgets(
    'SelectContactsGroup and CreateSubGroupScreen handle long parent names without overflow on narrow screens',
    (tester) async {
      final contacts = [
        ChatContact(
          name: 'Anu Rashmika',
          profilePic: '',
          uid: 'u_1',
          timeSent: DateTime(2026, 12, 23),
          lastMessage: '',
          fcmToken: null,
          unseenCount: false,
          chatBackgroundUrl: null,
        ),
        ChatContact(
          name: 'Priyanka Pooja With A Very Long Display Name',
          profilePic: '',
          uid: 'u_2',
          timeSent: DateTime(2026, 12, 23),
          lastMessage: '',
          fcmToken: null,
          unseenCount: false,
          chatBackgroundUrl: null,
        ),
      ];

      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final subGroupType in const ['wife', 'fuckToy']) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatControllerProvider.overrideWithValue(
                _FakeChatController(contacts),
              ),
            ],
            child: MaterialApp(
              home: CreateSubGroupScreen(
                parentGroup: _buildParentGroup(),
                initialSubGroupType: subGroupType,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          tester.takeException(),
          isNull,
          reason: 'Unexpected overflow for $subGroupType sub-group screen',
        );

        final quickSelectText = find.text(
          'Select All Golden Blossom Goddess Urvashi Rautela Members',
        );
        expect(quickSelectText, findsOneWidget);
        final textWidget = tester.widget<Text>(quickSelectText);
        expect(textWidget.maxLines, equals(1));
        expect(textWidget.overflow, equals(TextOverflow.ellipsis));

        expect(find.byType(SelectContactsGroup), findsOneWidget);
      }
    },
  );
}
