import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/providers/message_reply_provider.dart';
import 'package:worship_chat/features/chat/controller/chat_controller.dart';
import 'package:worship_chat/features/chat/widgets/message_reply_preview.dart';
import 'package:worship_chat/features/chat/widgets/my_message_card.dart';
import 'package:worship_chat/features/chat/widgets/one_to_one_bottom_chat_field_widget.dart';
import 'package:worship_chat/features/chat/widgets/sender_message_card.dart';
import 'package:worship_chat/features/chat/widgets/smooth_swipe_to_reply.dart';

class _FakeChatController extends Fake implements ChatController {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SmoothSwipeToReply physics & gestures', () {
    testWidgets(
      'Slow progressive finger drag tracks bubble, reveals reply icon, and triggers once on release',
      (tester) async {
        int leftCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SmoothSwipeToReply(
                  onLeftSwipe: () => leftCount++,
                  child: const SizedBox(
                    width: 280,
                    height: 56,
                    child: Text('Sent message bubble'),
                  ),
                ),
              ),
            ),
          ),
        );

        final center = tester.getCenter(find.text('Sent message bubble'));
        final gesture = await tester.startGesture(center);

        // Move past horizontal slop first
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump();
        expect(find.byIcon(Icons.reply_rounded), findsOneWidget);
        expect(leftCount, 0);

        // Continue slowly in small deltas (would never trigger SwipeTo delta > 8 gate)
        for (int i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(-5, 0));
          await tester.pump();
        }
        // Callback should wait for finger release rather than firing repeatedly mid-drag
        expect(leftCount, 0);

        // Releasing triggers callback immediately once and springs back
        await gesture.up();
        await tester.pump();
        expect(leftCount, 1);

        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.reply_rounded), findsNothing);
      },
    );

    testWidgets(
      'Partial slow drag below threshold cancels cleanly without triggering reply',
      (tester) async {
        int rightCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SmoothSwipeToReply(
                  onRightSwipe: () => rightCount++,
                  child: const SizedBox(
                    width: 280,
                    height: 56,
                    child: Text('Incoming message'),
                  ),
                ),
              ),
            ),
          ),
        );

        final center = tester.getCenter(find.text('Incoming message'));
        final gesture = await tester.startGesture(center);
        await gesture.moveBy(const Offset(24, 0));
        await tester.pump();
        expect(find.byIcon(Icons.reply_rounded), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();

        expect(rightCount, 0);
        expect(find.byIcon(Icons.reply_rounded), findsNothing);
      },
    );

    testWidgets(
      'Ignores disallowed swipe direction and yields vertical drags to ListView',
      (tester) async {
        int leftCount = 0;
        final controller = ScrollController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView.builder(
                controller: controller,
                itemCount: 30,
                itemBuilder: (_, idx) => SizedBox(
                  height: 60,
                  child: SmoothSwipeToReply(
                    onLeftSwipe: () => leftCount++,
                    child: Text('Message row $idx'),
                  ),
                ),
              ),
            ),
          ),
        );

        // Dragging right when only onLeftSwipe is provided should not trigger or show icon
        final rowCenter = tester.getCenter(find.text('Message row 1'));
        final rightGesture = await tester.startGesture(rowCenter);
        await rightGesture.moveBy(const Offset(70, 0));
        await tester.pump();
        expect(find.byIcon(Icons.reply_rounded), findsNothing);
        await rightGesture.up();
        await tester.pumpAndSettle();
        expect(leftCount, 0);

        // Vertical scroll inside ListView should scroll cleanly
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(controller.offset, greaterThan(100));
        expect(leftCount, 0);
      },
    );
  });

  group('Chat message card swipe & reply preview focus', () {
    testWidgets(
      'MyMessageCard & SenderMessageCard swipe smoothly except when deleted',
      (tester) async {
        int myReplies = 0;
        int senderReplies = 0;
        int deletedReplies = 0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    MyMessageCard(
                      message: 'My bubble',
                      date: '7:30 PM',
                      messageType: 'text',
                      repliedText: '',
                      username: '',
                      repliedMessageType: '',
                      isSeen: true,
                      onLeftSwipe: () => myReplies++,
                    ),
                    SenderMessageCard(
                      message: 'Sender bubble',
                      date: '7:31 PM',
                      messageType: 'text',
                      repliedText: '',
                      username: '',
                      repliedMessageType: '',
                      onRightSwipe: () => senderReplies++,
                    ),
                    MyMessageCard(
                      message: 'Deleted',
                      date: '7:32 PM',
                      messageType: 'text',
                      repliedText: '',
                      username: '',
                      repliedMessageType: '',
                      isSeen: true,
                      isDeleted: true,
                      onLeftSwipe: () => deletedReplies++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.timedDrag(
          find.text('My bubble'),
          const Offset(-85, 0),
          const Duration(milliseconds: 220),
        );
        await tester.pumpAndSettle();
        expect(myReplies, 1);

        await tester.timedDrag(
          find.text('Sender bubble'),
          const Offset(85, 0),
          const Duration(milliseconds: 220),
        );
        await tester.pumpAndSettle();
        expect(senderReplies, 1);

        await tester.timedDrag(
          find.byType(MyMessageCard).last,
          const Offset(-85, 0),
          const Duration(milliseconds: 220),
        );
        await tester.pumpAndSettle();
        expect(deletedReplies, 0);
      },
    );

    testWidgets(
      'Triggering reply shows MessageReplyPreview and focuses chat input',
      (tester) async {
        late WidgetRef capturedRef;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              chatControllerProvider.overrideWithValue(_FakeChatController()),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    capturedRef = ref;
                    return const Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OneToOneBottomChatFieldWidget(
                          receiverUserId: 'peer_1',
                          fcmToken: '',
                          unseenCount: false,
                          chatBackgroundUrl: null,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(MessageReplyPreview), findsNothing);

        capturedRef.read(messageReplyProvider.notifier).set(
              MessageReply(
                message: 'Meet me at the sanctum',
                isMe: false,
                messageType: 'text',
                fileMessageData: '',
              ),
            );
        await tester.pumpAndSettle();

        expect(find.byType(MessageReplyPreview), findsOneWidget);
        expect(find.text('Meet me at the sanctum'), findsOneWidget);
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.focusNode.hasFocus, isTrue);
      },
    );
  });
}
