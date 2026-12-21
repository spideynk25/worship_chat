import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/common/utils/app_capabilities.dart';
import 'package:worship_chat/features/assistant/providers/ai_live_progress.dart';
import 'package:worship_chat/common/widgets/chat_unavailable_screen.dart';
import 'package:worship_chat/common/widgets/error_screen.dart';
import 'package:worship_chat/features/auth/screens/forget_password_screen.dart';
import 'package:worship_chat/features/auth/screens/login_screen.dart';
import 'package:worship_chat/features/auth/screens/register_screen.dart';
import 'package:worship_chat/features/auth/screens/user_information_screen.dart';
import 'package:worship_chat/features/chat/screens/one_to_one_chat_screen.dart';
import 'package:worship_chat/features/chat/widgets/all_user_screen.dart';
import 'package:worship_chat/features/group/screens/create_group_screen.dart';
import 'package:worship_chat/features/group/screens/duplicate_finder_screen.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/models/group_gallery_image.dart';
import 'package:worship_chat/features/home/screens/photo_count_screen.dart';
import 'package:worship_chat/features/status/screens/confirm_status_screen.dart';
import 'package:worship_chat/features/status/screens/view_status_screen.dart';
import 'package:worship_chat/features/dashboard/widgets/todo_page.dart';
import 'package:worship_chat/features/dashboard/screens/event_calender_page.dart';
import 'package:worship_chat/features/assistant/screens/ai_assistant_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';
import 'package:worship_chat/features/settings/screens/cloudinary_storage_screen.dart';
import 'package:worship_chat/features/settings/screens/development_screen.dart';
import 'package:worship_chat/features/settings/screens/display_settings_screen.dart';
import 'package:worship_chat/features/settings/screens/home_widget_settings_screen.dart';
import 'package:worship_chat/features/settings/screens/queendom_management_screen.dart';

Route<dynamic> generateRoute(RouteSettings settings) {
  MaterialPageRoute<dynamic> page(WidgetBuilder builder) =>
      MaterialPageRoute<dynamic>(settings: settings, builder: builder);

  const phoneOnlyRoutes = {
    AllUserScreen.routeName,
    OneToOneChatScreen.routeName,
    CreateGroupScreen.routeName,
  };
  if (!AppCapabilities.current.chatEnabled && phoneOnlyRoutes.contains(settings.name)) {
    return page((_) => const ChatUnavailableScreen());
  }
  switch (settings.name) {
    case LoginScreen.routeName:
      return page((context) => const LoginScreen());

    case RegisterScreen.routeName:
      return page((context) => const RegisterScreen());

    case ForgetPasswordScreen.routeName:
      return page((context) => const ForgetPasswordScreen());

    case UserInformationScreen.routeName:
      return page((context) => const UserInformationScreen());

    case AllUserScreen.routeName:
      return page((context) => AllUserScreen());

    case ConfirmStatusScreen.routeName:
      return page((context) => const ConfirmStatusScreen());

    case ViewStatusesScreen.routeName:
      final arguments = settings.arguments as Map<String, dynamic>;
      return page(
        (context) => ViewStatusesScreen(
          statuses: List<Map<String, dynamic>>.from(arguments['statuses']),
          initialIndex: arguments['initialIndex'] as int? ?? 0,
        ),
      );

    // ── Notification tap navigates here via senderUid data ────────────────
    case OneToOneChatScreen.routeName:
      final args = settings.arguments as Map<String, dynamic>;
      return page(
        (context) => OneToOneChatScreen(
          name: args['name'] as String,
          uid: args['uid'] as String,
          fcmToken: args['fcmToken'] as String? ?? '',
          profilePic: args['profilePic'] as String?,
          unseenCount: args['unseenCount'] as bool? ?? true,
          chatBackgroundUrl: args['chatBackgroundUrl'] as String?,
        ),
      );

    case CreateGroupScreen.routeName:
      return page((context) => const CreateGroupScreen());

    case TodoPage.routeName:
      return page((context) => const TodoPage());

    case EventsCalendarPage.routeName:
      final args = settings.arguments;
      DateTime? initialDate;
      if (args is DateTime) {
        initialDate = args;
      } else if (args is Map<String, dynamic> && args['initialDate'] is DateTime) {
        initialDate = args['initialDate'] as DateTime;
      }
      return page(
        (context) => EventsCalendarPage(initialSelectedDay: initialDate),
      );

    case SettingsScreen.routeName:
      return page((context) => const SettingsScreen());

    case DisplaySettingsScreen.routeName:
      return page((context) => const DisplaySettingsScreen());

    case CloudinaryStorageScreen.routeName:
      return page((context) => const CloudinaryStorageScreen());

    case HomeWidgetSettingsScreen.routeName:
      return page((context) => const HomeWidgetSettingsScreen());

    case QueendomManagementScreen.routeName:
      return page((context) => const QueendomManagementScreen());

    case DevelopmentScreen.routeName:
      return page((context) => const DevelopmentScreen());

    case GalleryHomeScreen.routeName:
      return page((context) => const GalleryHomeScreen());

    case PhotoCountScreen.routeName:
      return page((context) => const PhotoCountScreen());

    case DuplicateFinderScreen.routeName:
      final args = settings.arguments as Map<String, dynamic>?;
      return page(
        (context) => DuplicateFinderScreen(
          initialImages: args?['initialImages'] as List<GroupGalleryImage>?,
          groupId: args?['groupId'] as String?,
          groupName: args?['groupName'] as String?,
          accentColor: (args?['accentColor'] as Color?) ?? Colors.amber,
        ),
      );

    case AiAssistantScreen.routeName:
      if (!AiLiveTaskController.instance.isAiAccessAllowed) {
        return page((context) => const LoginScreen());
      }
      return page((context) => const AiAssistantScreen());

    default:
      return page(
        (context) => const Scaffold(
          body: ErrorScreen(error: 'This page doesn\'t exist'),
        ),
      );
  }
}
