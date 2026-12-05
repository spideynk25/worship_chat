import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/app_media_picker_sheet.dart';
import 'package:worship_chat/common/widgets/square_image_crop_screen.dart';
import 'package:worship_chat/common/widgets/user_avatar.dart';
import 'package:worship_chat/features/group/controller/group_controller.dart';
import 'package:worship_chat/features/group/utils/group_template_helper.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';
import 'package:worship_chat/features/group/widgets/select_contacts_group.dart';
import 'package:worship_chat/features/settings/providers/queendom_customization_provider.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  static const String routeName = '/create-group';
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  // Dropdown values
  String selectedQueendom = 'Queen Pooja';
  String selectedFamily = 'None';
  String selectedPosition = 'None';

  final List<String> queendom = ['Queen Pooja', 'Queen Rashmika'];
  List<String> get families => ref.watch(queendomCustomizationProvider).allFamilies;
  List<String> get positions => ref.watch(queendomCustomizationProvider).allPositions;

  final TextEditingController nameController = TextEditingController();
  final TextEditingController livingPlaceController = TextEditingController();
  final TextEditingController wishController = TextEditingController();
  final TextEditingController priorityController = TextEditingController();

  List<int> _takenPriorities = [];
  bool _isLoadingPriorities = false;

  File? image;
  String? selectedImageUrl;

  bool get _requiresPriority =>
      selectedPosition != 'None' &&
      !GroupTemplateHelper.categoryHasOtherFamilies(selectedPosition);

  bool get _hasOtherFamilies =>
      GroupTemplateHelper.categoryHasOtherFamilies(selectedPosition);

  /// Pick image from device gallery/camera, App Gallery, or Bookmarks, then crop if local.
  void selectImage() {
    showProfilePicSourceSheet(
      context: context,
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
        });
      },
      onRemoteUrlSelected: (url) async {
        if (!mounted) return;
        setState(() {
          image = null;
          selectedImageUrl = url;
        });
      },
    );
  }

  void _onCategoryOrQueendomChanged() {
    if (_requiresPriority) {
      selectedFamily = 'None';
      _fetchTakenPriorities();
    } else {
      _takenPriorities = [];
    }
    _autoFillTemplates();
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
        );
    if (mounted) {
      setState(() {
        _takenPriorities = taken;
        _isLoadingPriorities = false;
        // Suggest the next lowest unused positive integer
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
    setState(() {});
  }

  bool _isEnteredPriorityTaken() {
    final val = int.tryParse(priorityController.text.trim());
    if (val == null) return false;
    return _takenPriorities.contains(val);
  }

  void createGroup() async {
    final name = nameController.text.trim();
    final livingPlace = livingPlaceController.text.trim();
    final wish = wishController.text.trim();

    if (name.isEmpty) {
      AppSnackBar.warning(context, 'Please enter deity or group member name');
      return;
    }

    if (image == null && selectedImageUrl == null) {
      AppSnackBar.warning(context, 'Please select a group profile picture');
      return;
    }

    int? priority;
    if (_requiresPriority) {
      final pVal = int.tryParse(priorityController.text.trim());
      if (pVal == null || pVal <= 0) {
        AppSnackBar.warning(
          context,
          'Please enter a valid priority number for $selectedPosition (1, 2, ...)',
        );
        return;
      }

      // Re-verify uniqueness with latest Firestore data
      final taken = await ref.read(groupControllerProvider).getTakenPriorities(
            queendom: selectedQueendom,
            position: selectedPosition,
          );
      if (taken.contains(pVal)) {
        AppSnackBar.warning(
          context,
          'Priority $pVal is already taken for $selectedPosition in $selectedQueendom. Taken: ${taken.join(', ')}',
        );
        return;
      }
      priority = pVal;
    }

    ref.read(groupControllerProvider).createGroup(
          context,
          name,
          wish.isEmpty ? null : wish,
          selectedQueendom,
          selectedFamily,
          selectedPosition,
          image,
          ref.read(selectedGroupContacts),
          selectedQueendom == 'Queen Pooja'
              ? 'queenPooja'
              : selectedQueendom == 'Queen Rashmika'
                  ? 'queenRashmika'
                  : 'others',
          groupProfilePicUrl: selectedImageUrl,
          livingPlace: livingPlace.isNotEmpty ? livingPlace : null,
          priority: priority,
        );

    ref.read(selectedGroupContacts.notifier).set([]);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    nameController.dispose();
    livingPlaceController.dispose();
    wishController.dispose();
    priorityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height;

    return Scaffold(
      appBar: AppBar(title: const Text("Create Group")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Stack(
                children: [
                  image == null
                      ? (selectedImageUrl != null
                          ? UserAvatar(
                              url: selectedImageUrl,
                              radius: 64,
                              backgroundColor: greyColor,
                            )
                          : const CircleAvatar(
                              backgroundColor: greyColor,
                              radius: 64,
                              child: Icon(
                                Icons.person,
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
                      icon: const Icon(Icons.add_a_photo),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 1. Deity / Character Name
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: nameController,
                onChanged: (_) => _autoFillTemplates(),
                decoration: const InputDecoration(
                  labelText: 'Deity / Member Name',
                  hintText: 'e.g. Pooja, Rashmika, Anu',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
            ),

            // 2. Queendom dropdown
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: DropdownButtonFormField<String>(
                initialValue: selectedQueendom,
                decoration: const InputDecoration(
                  labelText: 'Queendom',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.castle_outlined),
                ),
                items: queendom
                    .map(
                      (type) =>
                          DropdownMenuItem(value: type, child: Text(type)),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    selectedQueendom = value ?? "None";
                    _onCategoryOrQueendomChanged();
                  });
                },
              ),
            ),

            // 3. Position dropdown
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: DropdownButtonFormField<String>(
                initialValue: selectedPosition,
                decoration: const InputDecoration(
                  labelText: 'Position / Category',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.star_outline),
                ),
                items: positions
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
            ),

            // 4. Family dropdown (only visible when position has other families)
            if (_hasOtherFamilies)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: DropdownButtonFormField<String>(
                  initialValue: selectedFamily,
                  decoration: const InputDecoration(
                    labelText: 'Family',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.diversity_3_outlined),
                  ),
                  items: families
                      .map(
                        (fam) => DropdownMenuItem(
                          value: fam,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (fam != 'None') ...[
                                QueendomFamilyEmblemWidget(
                                  family: fam,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Text(fam),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() {
                      selectedFamily = value ?? "None";
                      _autoFillTemplates();
                    });
                  },
                ),
              ),


            // 5. Priority field (for categories that don't have other families)
            if (_requiresPriority)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: TextField(
                  controller: priorityController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Priority (Ordering in Category)',
                    hintText: 'e.g. 1, 2, 3...',
                    border: const OutlineInputBorder(),
                    prefixIcon:
                        const Icon(Icons.format_list_numbered_rounded),
                    helperText: _isLoadingPriorities
                        ? 'Checking taken priorities...'
                        : (_takenPriorities.isNotEmpty
                            ? 'Taken priorities in this category: [${_takenPriorities.join(', ')}]'
                            : 'No existing groups in this category yet. (Suggested: 1)'),
                    errorText: _isEnteredPriorityTaken()
                        ? 'Priority is already taken in this category!'
                        : null,
                  ),
                ),
              ),

            // 6. Living Place field (auto-populated by template)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: livingPlaceController,
                decoration: InputDecoration(
                  labelText: 'Living Place',
                  hintText: 'Auto-generated or custom living place',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.temple_buddhist_outlined),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Regenerate from template',
                    onPressed: _autoFillTemplates,
                  ),
                ),
              ),
            ),

            // 7. Wish field (auto-populated by template)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: wishController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Wish',
                  hintText: 'Auto-generated or custom wish',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.favorite_outline),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Regenerate from template',
                    onPressed: _autoFillTemplates,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),
            Container(
              alignment: Alignment.topLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: const Text(
                'Select Contacts',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),

            /// Fixed: Give SelectContactsGroup a proper height
            SizedBox(
              height: height * 0.45,
              child: const SelectContactsGroup(),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: createGroup,
        backgroundColor: tabColor,
        child: const Icon(Icons.done, color: Colors.white),
      ),
    );
  }
}
