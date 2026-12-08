import 'dart:developer';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/app_media_picker_sheet.dart';
import 'package:worship_chat/common/widgets/square_image_crop_screen.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/dashboard/controller/event_controller.dart';
import 'package:worship_chat/features/dashboard/repositories/event_repository.dart';
import 'package:worship_chat/features/dashboard/widgets/today_birthdays_slideshow_widget.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/utils/group_template_helper.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/queendom_family_dropdown_field.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';
import 'package:worship_chat/models/event.dart';
import 'package:worship_chat/models/group.dart';

class EditGroupScreen extends ConsumerStatefulWidget {
  static const String routeName = '/edit-group';
  final GroupModel group;
  final String type;
  const EditGroupScreen({super.key, required this.group, required this.type});

  @override
  ConsumerState<EditGroupScreen> createState() => _EditGroupScreenState();
}

class _EditGroupScreenState extends ConsumerState<EditGroupScreen> {
  // Dropdown values
  late String selectedQueendom;
  late String selectedFamily;
  late String selectedPosition;

  final List<String> queendom = ['Queen Pooja', 'Queen Rashmika'];
  List<String> get families => ref.watch(queendomCustomizationProvider).allFamilies;
  List<String> get positions => ref.watch(queendomCustomizationProvider).allPositions;

  late TextEditingController nameController;
  late TextEditingController livingPlaceController;
  late TextEditingController wishController;
  late TextEditingController priorityController;

  List<int> _takenPriorities = [];
  bool _isLoadingPriorities = false;

  bool _positionHasOtherFamilies(String position) {
    if (position == 'None' || position.isEmpty) return false;
    final customization = ref.read(queendomCustomizationProvider);
    if (customization.getCategoryByPosition(position) != null) {
      return customization.categoryHasOtherFamilies(position);
    }
    return GroupTemplateHelper.categoryHasOtherFamilies(position);
  }

  bool get _requiresPriority =>
      selectedPosition != 'None' && !_positionHasOtherFamilies(selectedPosition);

  bool get _showFamilyDropdown => GroupTemplateHelper.allowsFamilySelection(
        selectedPosition,
        hasOtherFamiliesOverride: _positionHasOtherFamilies(selectedPosition),
      );

  // Birthday connection state
  late TextEditingController birthdayTitleController;
  String? _lastAutoBirthdayTitle;
  DateTime? birthdayDate;
  bool isRecurringBirthday = true;
  Event? originalConnectedEvent;
  Event? selectedBirthdayEvent;
  bool isNewBirthday = false;
  bool isBirthdayDisconnected = false;
  bool isLoadingBirthday = true;

  File? image;
  String? selectedImageUrl;
  bool imageChanged = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    // Initialize with existing group data
    final existingLivingPlace = widget.group.livingPlace?.trim() ?? '';
    final existingName = widget.group.name.trim();

    if (existingLivingPlace.isNotEmpty) {
      nameController = TextEditingController(text: existingName);
      livingPlaceController = TextEditingController(text: existingLivingPlace);
    } else {
      livingPlaceController = TextEditingController(text: widget.group.effectiveLivingPlace);
      nameController = TextEditingController(text: existingName);
    }

    wishController = TextEditingController(text: widget.group.wish ?? '');
    priorityController = TextEditingController(
      text: (widget.group.priority ?? widget.group.order)?.toString() ?? '',
    );
    selectedQueendom = (widget.group.queendom != null &&
            widget.group.queendom != 'None' &&
            queendom.contains(widget.group.queendom))
        ? widget.group.queendom!
        : 'Queen Pooja';
    final rawFamily = widget.group.family?.trim() ?? '';
    selectedFamily = rawFamily.isEmpty ? 'None' : rawFamily;
    var rawPosition = widget.group.position?.trim() ?? '';
    if (rawPosition.isEmpty || rawPosition == 'None') {
      final parsedPos = GroupTemplateHelper.parseLivingPlace(
        widget.group.effectiveLivingPlace,
      ).position;
      if (parsedPos != null && parsedPos.isNotEmpty) {
        rawPosition = GroupTemplateHelper.isAuraElixiriaPosition(parsedPos)
            ? 'Aura Elixiria'
            : parsedPos;
      }
    }
    selectedPosition = rawPosition.isEmpty ? 'None' : rawPosition;

    _lastAutoBirthdayTitle = _currentDefaultBirthdayTitle();
    birthdayTitleController = TextEditingController(text: _lastAutoBirthdayTitle);
    _loadConnectedBirthday();

    if (_requiresPriority) {
      _fetchTakenPriorities();
    }
  }

  String _currentDisplayName() {
    final name = nameController.text.trim();
    final livingPlace = livingPlaceController.text.trim();
    final fullGroupName = GroupTemplateHelper.getNameWithPosition(
      name: name,
      position: selectedPosition,
      family: selectedFamily,
      isSubGroup: widget.group.isSubGroup,
      parentGroupName: widget.group.parentGroupName,
      subGroupType: widget.group.subGroupType,
    );
    if (livingPlace.isNotEmpty) return livingPlace;
    if (fullGroupName.isNotEmpty) return fullGroupName;
    if (name.isNotEmpty) return name;
    return widget.group.effectiveLivingPlace;
  }

  String _currentDefaultBirthdayTitle() {
    return GroupTemplateHelper.buildDefaultBirthdayTitle(
      name: nameController.text.trim(),
      position: selectedPosition,
      family: selectedFamily,
      livingPlace: livingPlaceController.text.trim(),
      fallbackQueendom: selectedQueendom != 'None' ? selectedQueendom : null,
      isSubGroup: widget.group.isSubGroup,
      parentGroupName: widget.group.parentGroupName,
      subGroupType: widget.group.subGroupType,
    );
  }

  void _syncBirthdayTitleIfAuto() {
    final current = birthdayTitleController.text.trim();
    final queenKey = TodayBirthdaysSlideshowWidget.genericQueenTitleKey(current);
    final isStaleQueenPlaceholder = queenKey != null &&
        !TodayBirthdaysSlideshowWidget.isQueenSelfIdentity(
          _currentDisplayName(),
          queenKey,
        );
    if (current.isEmpty ||
        current == _lastAutoBirthdayTitle ||
        isStaleQueenPlaceholder) {
      final nextTitle = _currentDefaultBirthdayTitle();
      _lastAutoBirthdayTitle = nextTitle;
      birthdayTitleController.text = nextTitle;
    }
  }

  void _initDraftBirthdayEvent() {
    final defaultTitle = _currentDefaultBirthdayTitle();
    final displayName = _currentDisplayName();
    final updatedPic =
        (selectedImageUrl != null && selectedImageUrl!.trim().isNotEmpty)
            ? selectedImageUrl!
            : widget.group.groupPic;

    isBirthdayDisconnected = false;
    isNewBirthday = true;
    birthdayDate = DateTime.now();
    _lastAutoBirthdayTitle = defaultTitle;
    birthdayTitleController.text = defaultTitle;
    selectedBirthdayEvent = Event(
      id: '',
      title: defaultTitle,
      description: displayName.isNotEmpty ? 'Celebration for $displayName' : '',
      date: birthdayDate!,
      time: const TimeOfDay(hour: 0, minute: 0),
      createdBy: 'Admin',
      userId: '',
      isRecurring: true,
      connectedGroupId: widget.group.groupId,
      connectedGroupName: displayName,
      connectedGroupPic: updatedPic,
      connectedQueendom: selectedQueendom,
    );
  }

  void _onCategoryOrQueendomChanged() {
    if (!_showFamilyDropdown) {
      selectedFamily = 'None';
    }
    if (_requiresPriority) {
      _fetchTakenPriorities();
    } else {
      _takenPriorities = [];
    }
    _syncBirthdayTitleIfAuto();
  }

  Future<void> _fetchTakenPriorities() async {
    if (selectedPosition == 'None') {
      if (mounted) setState(() => _takenPriorities = []);
      return;
    }
    if (mounted) setState(() => _isLoadingPriorities = true);
    final taken = await ref.read(groupControllerProvider).getTakenPriorities(
          queendom: selectedQueendom,
          position: selectedPosition,
          excludeGroupId: widget.group.groupId,
        );
    if (mounted) {
      setState(() {
        _takenPriorities = taken;
        _isLoadingPriorities = false;
        if (priorityController.text.trim().isEmpty) {
          int next = 1;
          while (_takenPriorities.contains(next)) {
            next++;
          }
          priorityController.text = next.toString();
        }
      });
    }
  }

  void _autoFillTemplates() {
    final result = GroupTemplateHelper.generateTemplate(
      position: selectedPosition,
      name: nameController.text.trim(),
      family: selectedFamily,
    );
    if (result.livingPlace.isNotEmpty) {
      livingPlaceController.text = result.livingPlace;
    }
    if (result.wish.isNotEmpty) {
      wishController.text = result.wish;
    }
    _syncBirthdayTitleIfAuto();
    setState(() {});
  }

  bool _isEnteredPriorityTaken() {
    final val = int.tryParse(priorityController.text.trim());
    if (val == null) return false;
    return _takenPriorities.contains(val);
  }

  Future<void> _loadConnectedBirthday() async {
    try {
      final query = await FirebaseFirestore.instance
          .collection('events')
          .where('connectedGroupId', isEqualTo: widget.group.groupId)
          .limit(1)
          .get();

      Event? foundEvent;
      if (query.docs.isNotEmpty) {
        foundEvent = Event.fromFirestore(query.docs.first);
      }

      if (mounted) {
        setState(() {
          originalConnectedEvent = foundEvent;
          selectedBirthdayEvent = foundEvent;
          if (foundEvent != null) {
            final formatted =
                TodayBirthdaysSlideshowWidget.formatBirthdayEventTitle(
              foundEvent.copyWith(
                connectedGroupName:
                    foundEvent.connectedGroupName?.trim().isNotEmpty == true
                        ? foundEvent.connectedGroupName
                        : _currentDisplayName(),
              ),
            );
            final queenKey =
                TodayBirthdaysSlideshowWidget.genericQueenTitleKey(formatted);
            final resolvedTitle = (queenKey != null &&
                    !TodayBirthdaysSlideshowWidget.isQueenSelfIdentity(
                      _currentDisplayName(),
                      queenKey,
                    ))
                ? _currentDefaultBirthdayTitle()
                : formatted;
            _lastAutoBirthdayTitle = resolvedTitle;
            birthdayTitleController.text = resolvedTitle;
            birthdayDate = foundEvent.date;
            isRecurringBirthday = foundEvent.isRecurring;
          } else {
            final defaultTitle = _currentDefaultBirthdayTitle();
            _lastAutoBirthdayTitle = defaultTitle;
            birthdayTitleController.text = defaultTitle;
          }
          isLoadingBirthday = false;
        });
      }
    } catch (e) {
      log('Error loading connected birthday: $e');
      if (mounted) {
        setState(() => isLoadingBirthday = false);
      }
    }
  }

  /// Pick image from device gallery/camera, App Gallery, or Bookmarks, then crop if local.
  void selectImage() {
    showProfilePicSourceSheet(
      context: context,
      initialGroupId: widget.group.groupId,
      initialGroupName: widget.group.nameWithPosition.isNotEmpty
          ? widget.group.nameWithPosition
          : widget.group.name,
      onLocalFileSelected: (picked) async {
        if (!mounted) return;
        final croppedFile = await cropImageToSquare(
          context,
          picked,
          title: 'Crop Image',
        );
        if (!mounted || croppedFile == null) return;
        setState(() {
          image = croppedFile;
          selectedImageUrl = null;
          imageChanged = true;
        });
      },
      onRemoteUrlSelected: (url) async {
        if (!mounted) return;
        setState(() {
          image = null;
          selectedImageUrl = url;
          imageChanged = true;
        });
      },
    );
  }

  void updateGroup() async {
    if (_isSaving) return;
    final name = nameController.text.trim();
    final livingPlace = livingPlaceController.text.trim();
    final wish = wishController.text.trim();
    final groupController = ref.read(groupControllerProvider);
    final eventController = ref.read(eventControllerProvider.notifier);

    if (name.isEmpty) {
      AppSnackBar.warning(context, 'Please enter mistress or member name');
      return;
    }

    if (selectedQueendom != 'None' && wish.isEmpty) {
      AppSnackBar.warning(context, 'Please enter a wish');
      return;
    }

    if (_requiresPriority) {
      final pVal = int.tryParse(priorityController.text.trim());
      if (pVal == null || pVal <= 0) {
        AppSnackBar.warning(
          context,
          'Please enter a valid priority number for $selectedPosition (1, 2, ...)',
        );
        return;
      }
    }

    if (mounted) setState(() => _isSaving = true);
    try {
      int? priority;
      if (_requiresPriority) {
        final pVal = int.parse(priorityController.text.trim());
        // Check taken priorities excluding this group
        final taken = await groupController.getTakenPriorities(
          queendom: selectedQueendom,
          position: selectedPosition,
          excludeGroupId: widget.group.groupId,
        );
        if (!mounted) return;
        if (taken.contains(pVal)) {
          AppSnackBar.warning(
            context,
            'Priority $pVal is already taken for $selectedPosition in $selectedQueendom. Taken: ${taken.join(', ')}',
          );
          return;
        }
        priority = pVal;
      }

      await groupController.updateGroup(
        context,
        widget.group.groupId,
        name,
        wish.isEmpty ? null : wish,
        selectedQueendom,
        selectedFamily,
        selectedPosition,
        imageChanged ? image : null,
        widget.type,
        groupProfilePicUrl: imageChanged ? selectedImageUrl : null,
        livingPlace: livingPlace.isNotEmpty ? livingPlace : null,
        priority: priority,
        parentGroupId: widget.group.parentGroupId,
        parentGroupName: widget.group.parentGroupName,
        isSubGroup: widget.group.isSubGroup,
        subGroupType: widget.group.subGroupType,
      );

      // Persist Birthday / Event changes
      try {
        if (isBirthdayDisconnected) {
          if (originalConnectedEvent != null) {
            final cleared = originalConnectedEvent!.copyWith(
              clearConnectedGroup: true,
            );
            await eventController.updateEvent(cleared);
            log('✅ Birthday disconnected from group ${widget.group.groupId}');
          }
        } else if (selectedBirthdayEvent != null) {
          final queendomVal = selectedQueendom != 'None' ? selectedQueendom : null;
          final fullGroupName = GroupTemplateHelper.getNameWithPosition(
            name: name,
            position: selectedPosition,
            family: selectedFamily,
            isSubGroup: widget.group.isSubGroup,
            parentGroupName: widget.group.parentGroupName,
            subGroupType: widget.group.subGroupType,
          );
          final displayName = livingPlace.isNotEmpty
              ? livingPlace
              : (fullGroupName.isNotEmpty ? fullGroupName : name);
          final updatedPic =
              (selectedImageUrl != null && selectedImageUrl!.trim().isNotEmpty)
                  ? selectedImageUrl!
                  : widget.group.groupPic;

          var cleanTitle = birthdayTitleController.text.trim().isNotEmpty
              ? birthdayTitleController.text.trim()
              : selectedBirthdayEvent!.title;
          final queenKey =
              TodayBirthdaysSlideshowWidget.genericQueenTitleKey(cleanTitle);
          if (queenKey != null &&
              !TodayBirthdaysSlideshowWidget.isQueenSelfIdentity(
                displayName,
                queenKey,
              )) {
            cleanTitle = _currentDefaultBirthdayTitle();
          }
          final cleanDate = birthdayDate ?? selectedBirthdayEvent!.date;
          final existingDesc = selectedBirthdayEvent!.description.trim();
          final nextDescription = (existingDesc.isEmpty ||
                  existingDesc.toLowerCase().startsWith('celebration for '))
              ? 'Celebration for $displayName'
              : existingDesc;

          if (selectedBirthdayEvent!.id.isNotEmpty) {
            // Existing event updated/connected
            final updated = selectedBirthdayEvent!.copyWith(
              title: cleanTitle,
              description: nextDescription,
              date: cleanDate,
              isRecurring: isRecurringBirthday,
              connectedGroupId: widget.group.groupId,
              connectedGroupName: displayName,
              connectedGroupPic: updatedPic,
              connectedQueendom: queendomVal,
            );
            await eventController.updateEvent(updated);

            // If user swapped from another event, unlink the old one
            if (originalConnectedEvent != null &&
                originalConnectedEvent!.id != selectedBirthdayEvent!.id) {
              final cleared = originalConnectedEvent!.copyWith(
                clearConnectedGroup: true,
              );
              await eventController.updateEvent(cleared);
            }
            log('✅ Connected birthday updated: $cleanTitle');
          } else {
            // Create a brand new event connected to this group
            await eventController.createEvent(
              title: cleanTitle,
              description: 'Celebration for $displayName',
              date: cleanDate,
              time: const TimeOfDay(hour: 0, minute: 0),
              isRecurring: isRecurringBirthday,
              connectedGroupId: widget.group.groupId,
              connectedGroupName: displayName,
              connectedGroupPic: updatedPic,
              connectedQueendom: queendomVal,
            );
            log('✅ New connected birthday created: $cleanTitle');
          }
        }
      } catch (e) {
        log('❌ Error updating connected birthday: $e');
      }

      if (mounted) {
        Navigator.pop(context);
        AppSnackBar.success(context, 'Group updated successfully');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    livingPlaceController.dispose();
    wishController.dispose();
    priorityController.dispose();
    birthdayTitleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Edit Group"),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : updateGroup,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Save',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        maintainBottomViewPadding: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Stack(
                children: [
                  image == null
                      ? ((selectedImageUrl ?? widget.group.groupPic).isNotEmpty
                          ? UserAvatar(
                              url: selectedImageUrl ?? widget.group.groupPic,
                              radius: 64,
                              backgroundColor: greyColor,
                            )
                          : const CircleAvatar(
                              backgroundColor: greyColor,
                              radius: 64,
                              child: Icon(
                                Icons.group,
                                color: blackColor,
                                size: 70,
                              ),
                            ))
                      : CircleAvatar(
                          radius: 64,
                          backgroundImage: FileImage(image!),
                        ),
                  Positioned(
                    bottom: -10,
                    left: 80,
                    child: IconButton(
                      onPressed: selectImage,
                      icon: const Icon(Icons.camera_alt),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 1. Deity / Member Name
            TextField(
              controller: nameController,
              onChanged: (_) => _syncBirthdayTitleIfAuto(),
              decoration: const InputDecoration(
                labelText: 'Mistress / Member Name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 16),

            if (widget.group.isSubGroup) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey[900],
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: widget.group.isFuckToySubGroup
                        ? Colors.purpleAccent.withValues(alpha: 0.5)
                        : Colors.pinkAccent.withValues(alpha: 0.5),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.group.isFuckToySubGroup
                          ? Icons.local_fire_department_rounded
                          : Icons.favorite,
                      color: widget.group.isFuckToySubGroup
                          ? Colors.purpleAccent
                          : Colors.pinkAccent,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${widget.group.subGroupDisplayCategory} Sub-Group of ${widget.group.parentGroupName ?? "Mistress"}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Lives in ${widget.group.parentGroupName ?? "mistress"}\'s sanctum (${widget.group.effectiveLivingPlace}). Wish and living place are inherited.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              // 2. Queendom dropdown
              DropdownButtonFormField<String>(
                initialValue: selectedQueendom,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Queendom',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.castle_outlined),
                ),
                items: queendom
                    .map(
                      (type) => DropdownMenuItem(value: type, child: Text(type)),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    selectedQueendom = value ?? "Queen Pooja";
                    _onCategoryOrQueendomChanged();
                  });
                },
              ),
              const SizedBox(height: 16),

              // 3. Position dropdown
              DropdownButtonFormField<String>(
                initialValue: selectedPosition,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Position / Category',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.star_outline),
                ),
                items: {...positions, selectedPosition}
                    .map(
                      (pos) => DropdownMenuItem(
                        value: pos,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (pos != 'None') ...[
                              QueendomEmblemWidget(position: pos, size: 18),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                pos,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    selectedPosition = value ?? "None";
                    _onCategoryOrQueendomChanged();
                  });
                },
              ),

              // 4. Family dropdown (visible for multi-family categories, Aura Elixiria, Demi Goddess, & Dark Angel)
              if (_showFamilyDropdown) ...[
                const SizedBox(height: 16),
                QueendomFamilyDropdownField(
                  families: families,
                  selectedFamily: selectedFamily,
                  onChanged: (value) {
                    setState(() {
                      selectedFamily = value;
                      _syncBirthdayTitleIfAuto();
                    });
                  },
                ),
              ],


              // 5. Priority field (only for categories that don't have other families)
              if (_requiresPriority) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: priorityController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Priority (Ordering in Category)',
                    hintText: 'e.g. 1, 2, 3...',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.format_list_numbered_rounded),
                    helperText: _isLoadingPriorities
                        ? 'Checking taken priorities...'
                        : (_takenPriorities.isNotEmpty
                            ? 'Taken in category: [${_takenPriorities.join(', ')}]'
                            : 'No conflicting priorities in this category'),
                    errorText: _isEnteredPriorityTaken()
                        ? 'Priority is already taken in this category!'
                        : null,
                  ),
                ),
              ],

              // 6. Living Place field
              const SizedBox(height: 16),
              TextField(
                controller: livingPlaceController,
                onChanged: (_) => _syncBirthdayTitleIfAuto(),
                decoration: InputDecoration(
                  labelText: 'Living Place',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.temple_buddhist_outlined),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Regenerate from template',
                    onPressed: _autoFillTemplates,
                  ),
                ),
              ),

              // 7. Wish field
              const SizedBox(height: 16),
              TextField(
                controller: wishController,
                decoration: InputDecoration(
                  labelText: 'Wish',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.favorite_outline),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Regenerate from template',
                    onPressed: _autoFillTemplates,
                  ),
                ),
                maxLines: 3,
                enabled: selectedQueendom != 'None',
              ),
            ],
            if (!widget.group.isSubGroup && selectedQueendom != 'None') ...[
              const SizedBox(height: 20),
              _buildBirthdaySection(),
            ],
          ],
        ),
            ),
          ),
      ),
      ),
    );
  }

  Widget _buildBirthdaySection() {
    final isPooja = selectedQueendom == 'Queen Pooja';
    final accentColor =
        isPooja ? const Color(0xFFFFD700) : const Color(0xFFFF4081);

    if (isLoadingBirthday) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text(
              'Checking connected birthday...',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final hasActiveBirthday =
        selectedBirthdayEvent != null && !isBirthdayDisconnected;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hasActiveBirthday
            ? accentColor.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasActiveBirthday
              ? accentColor.withValues(alpha: 0.45)
              : Colors.white12,
          width: hasActiveBirthday ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasActiveBirthday ? Icons.cake_rounded : Icons.cake_outlined,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Royal Birthday / Celebration',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                        letterSpacing: 0.3,
                      ),
                    ),
                    Text(
                      hasActiveBirthday
                          ? 'Connected to $selectedQueendom'
                          : 'No celebration event linked to this group',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasActiveBirthday)
                IconButton(
                  icon: const Icon(Icons.link_off_rounded,
                      color: Colors.redAccent, size: 20),
                  tooltip: 'Disconnect Birthday',
                  onPressed: () {
                    setState(() {
                      isBirthdayDisconnected = true;
                    });
                    AppSnackBar.info(
                      context,
                      'Birthday disconnected. Tap Save to apply.',
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (hasActiveBirthday) ...[
            // Editable Title
            TextField(
              controller: birthdayTitleController,
              decoration: InputDecoration(
                labelText: 'Birthday Title',
                hintText: 'e.g. ${_currentDefaultBirthdayTitle()}',
                border: const OutlineInputBorder(),
                prefixIcon: Icon(Icons.celebration, color: accentColor),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),

            // Date Picker Tile
            InkWell(
              onTap: () async {
                final picked = await showAiDatePicker(
                  context: context,
                  initialDate: birthdayDate ?? DateTime.now(),
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                  helpText: 'Select Birthday Date',
                  accentColor: accentColor,
                );
                if (picked != null) {
                  setState(() {
                    birthdayDate = picked;
                  });
                }
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white24),
                  color: Colors.black26,
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_rounded,
                        color: accentColor, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Birthday Date',
                            style:
                                TextStyle(fontSize: 11, color: Colors.white54),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            birthdayDate != null
                                ? DateFormat('EEEE, d MMMM yyyy')
                                    .format(birthdayDate!)
                                : 'Select date',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Change',
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Recurring Switch
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Annual Celebration (Recurring yearly)',
                  style: TextStyle(fontSize: 13, color: Colors.white),
                ),
                subtitle: const Text(
                  'Triggers annual birthday wishes and notification banners',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
                value: isRecurringBirthday,
                activeThumbColor: accentColor,
                onChanged: (val) {
                  setState(() {
                    isRecurringBirthday = val;
                  });
                },
              ),
            ),
            const SizedBox(height: 10),

            // Secondary switch/swap button
            Center(
              child: TextButton.icon(
                icon: Icon(Icons.swap_horiz_rounded,
                    size: 16, color: accentColor),
                label: Text(
                  'Switch to Different Birthday Event',
                  style: TextStyle(color: accentColor, fontSize: 12),
                ),
                onPressed: () => _showExistingBirthdayPicker(context),
              ),
            ),
          ] else ...[
            // No birthday connected currently
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Birthday',
                        style: TextStyle(fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () {
                      setState(_initDraftBirthdayEvent);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.link_rounded, size: 16),
                    label: const Text('Connect Existing',
                        style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accentColor,
                      side:
                          BorderSide(color: accentColor.withValues(alpha: 0.6)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => _showExistingBirthdayPicker(context),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showExistingBirthdayPicker(BuildContext context) async {
    final isPooja = selectedQueendom == 'Queen Pooja';
    final accentColor =
        isPooja ? const Color(0xFFFFD700) : const Color(0xFFFF4081);

    showAiModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      maxHeightFraction: 0.75,
      accentColor: accentColor,
      badgeIcon: Icons.cake_rounded,
      cueHint: 'picking a birthday event',
      builder: (ctx) {
        return StreamBuilder<List<Event>>(
          stream: ref.watch(eventRepositoryProvider).eventsStream(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24.0),
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              );
            }

            final events = snapshot.data ?? [];
            final filtered = events.where((e) {
              if (e.connectedQueendom != null &&
                  e.connectedQueendom!.isNotEmpty) {
                return e.connectedQueendom == selectedQueendom;
              }
              return true;
            }).toList();

            if (filtered.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cake_outlined,
                          size: 40, color: accentColor.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      const Text(
                        'No existing birthday events found',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: accentColor,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(_initDraftBirthdayEvent);
                        },
                        child: const Text('Create New Birthday'),
                      ),
                    ],
                  ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      Text(
                        'Select Birthday Event',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final ev = filtered[i];
                        final isSelected = selectedBirthdayEvent?.id == ev.id;
                        final isLinkedElsewhere = ev.connectedGroupId != null &&
                            ev.connectedGroupId!.isNotEmpty &&
                            ev.connectedGroupId != widget.group.groupId;

                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isSelected
                                  ? accentColor
                                  : Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          tileColor: isSelected
                              ? accentColor.withValues(alpha: 0.1)
                              : Colors.white.withValues(alpha: 0.03),
                          leading: CircleAvatar(
                            backgroundColor: accentColor.withValues(alpha: 0.2),
                            child:
                                Icon(Icons.cake, color: accentColor, size: 20),
                          ),
                          title: Text(
                            TodayBirthdaysSlideshowWidget
                                .formatBirthdayEventTitle(ev),
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            '${DateFormat('d MMMM').format(ev.date)}${ev.isRecurring ? ' • Annual' : ''}${isLinkedElsewhere ? ' • Linked to ${ev.connectedGroupName ?? 'another group'}' : ''}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 11,
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(Icons.check_circle, color: accentColor)
                              : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() {
                              isBirthdayDisconnected = false;
                              isNewBirthday = false;
                              selectedBirthdayEvent = ev;
                              final formatted = TodayBirthdaysSlideshowWidget
                                  .formatBirthdayEventTitle(ev);
                              final queenKey = TodayBirthdaysSlideshowWidget
                                  .genericQueenTitleKey(formatted);
                              final resolved = (queenKey != null &&
                                      !TodayBirthdaysSlideshowWidget
                                          .isQueenSelfIdentity(
                                        _currentDisplayName(),
                                        queenKey,
                                      ))
                                  ? _currentDefaultBirthdayTitle()
                                  : formatted;
                              _lastAutoBirthdayTitle = resolved;
                              birthdayTitleController.text = resolved;
                              birthdayDate = ev.date;
                              isRecurringBirthday = ev.isRecurring;
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
          },
        );
      },
    );
  }
}
