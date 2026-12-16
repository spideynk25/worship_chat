import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:worship_chat/common/utils/home_widget_service.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/widgets/today_birthdays_slideshow_widget.dart';
import 'package:worship_chat/features/home/screens/gallery_home_screen.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';

/// Builds native/offline widget descriptors for all birthday [events],
/// resolving connected group avatars and bundled fallback portraits.
List<HomeWidgetBirthdayInput> buildBirthdayWidgetInputs({
  required List<Event> events,
  List<GroupModel> groups = const [],
}) {
  final groupsById = <String, GroupModel>{
    for (final g in groups)
      if (g.groupId.isNotEmpty) g.groupId: g,
  };

  final seenKeys = <String>{};
  final inputs = <HomeWidgetBirthdayInput>[];
  for (final ev in events) {
    if (!TodayBirthdaysSlideshowWidget.isBirthday(ev)) continue;

    final matchedGroup = (ev.connectedGroupId != null &&
            ev.connectedGroupId!.isNotEmpty)
        ? (groupsById[ev.connectedGroupId!] ??
            TodayBirthdaysSlideshowWidget.findCachedGroupById(
              ev.connectedGroupId,
            ))
        : null;

    final formattedTitle =
        TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(ev);
    final celebrantName = TodayBirthdaysSlideshowWidget.extractCelebrantName(
      formattedTitle,
      connectedGroupName: matchedGroup?.nameWithPosition.isNotEmpty == true
          ? matchedGroup!.nameWithPosition
          : TodayBirthdaysSlideshowWidget.resolveConnectedGroupName(
              connectedGroupName: ev.connectedGroupName,
              connectedGroupId: ev.connectedGroupId,
              description: ev.description,
            ),
    );
    final dedupKey = ev.id.isNotEmpty
        ? ev.id
        : '${celebrantName.toLowerCase()}_${ev.date.month}_${ev.date.day}';
    if (!seenKeys.add(dedupKey)) continue;

    final directPic = TodayBirthdaysSlideshowWidget.resolveConnectedGroupPic(ev);
    final groupPic = matchedGroup?.groupPic.trim() ?? '';
    final candidateUrl = (groupPic.isNotEmpty ? groupPic : (directPic ?? ''))
        .trim();

    String? avatarUrl;
    String? fallbackAsset;
    if (candidateUrl.startsWith('http://') ||
        candidateUrl.startsWith('https://')) {
      avatarUrl = candidateUrl;
    } else if (candidateUrl.startsWith('assets/')) {
      fallbackAsset = candidateUrl;
    }

    if (fallbackAsset == null) {
      for (final fb in TodayBirthdaysSlideshowWidget.buildFallbackPhotos(ev)) {
        if (fb.startsWith('http://') || fb.startsWith('https://')) {
          avatarUrl ??= fb;
        } else if (fb.startsWith('assets/')) {
          fallbackAsset ??= fb;
        }
      }
    }

    inputs.add(
      HomeWidgetBirthdayInput(
        id: dedupKey,
        celebrantName: celebrantName,
        title: formattedTitle,
        month: ev.date.month,
        day: ev.date.day,
        year: ev.date.year,
        isRecurring: ev.isRecurring,
        groupId: ev.connectedGroupId ?? matchedGroup?.groupId ?? '',
        groupName: matchedGroup?.nameWithPosition.isNotEmpty == true
            ? matchedGroup!.nameWithPosition
            : (ev.connectedGroupName ?? celebrantName),
        queendom: matchedGroup?.queendom ?? ev.connectedQueendom ?? '',
        avatarUrl: avatarUrl,
        fallbackAssetPath: fallbackAsset,
      ),
    );
  }
  return inputs;
}

/// Syncs app birthday [events] into existing Birthday Home Widget slots
/// (or creates one when [createIfNone] is true).
Future<int> syncAppBirthdaysToWidgets({
  required List<Event> events,
  List<GroupModel> groups = const [],
  String? slotId,
  bool createIfNone = false,
  String? slotName,
  String? filter,
}) async {
  final cfg = HomeWidgetService.instance.currentConfig;
  final hasBirthdaySlot =
      slotId != null || cfg.effectiveSlots.any((s) => s.isBirthdayWidget);
  if (!createIfNone && !hasBirthdaySlot) {
    return 0;
  }

  final entries = buildBirthdayWidgetInputs(events: events, groups: groups);
  return HomeWidgetService.instance.syncBirthdayEntries(
    entries: entries,
    slotId: slotId,
    createIfNone: createIfNone,
    slotName: slotName,
    filter: filter,
  );
}

/// Loads calendar events if needed and pushes latest birthdays to Home/Desktop
/// Birthday widgets.
Future<int> syncBirthdaysFromWidgetRef(
  WidgetRef ref, {
  String? slotId,
  bool createIfNone = false,
  String? slotName,
  String? filter,
}) async {
  var eventState = ref.read(eventControllerProvider);
  if (eventState.events.isEmpty && !eventState.isLoading) {
    await ref.read(eventControllerProvider.notifier).loadEvents();
    eventState = ref.read(eventControllerProvider);
  }
  final allEvents =
      eventState.events.values.expand((list) => list).toSet().toList();
  final groups = ref.read(galleryGroupsProvider).value ?? const <GroupModel>[];
  return syncAppBirthdaysToWidgets(
    events: allEvents,
    groups: groups,
    slotId: slotId,
    createIfNone: createIfNone,
    slotName: slotName,
    filter: filter,
  );
}
