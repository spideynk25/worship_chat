import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/features/group/utils/queendom_emblem_helper.dart';

/// Shared Royal Family dropdown selector used by group creation and editing screens.
class QueendomFamilyDropdownField extends StatelessWidget {
  final List<String> families;
  final String selectedFamily;
  final ValueChanged<String> onChanged;

  const QueendomFamilyDropdownField({
    super.key,
    required this.families,
    required this.selectedFamily,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final normalizedSelected =
        selectedFamily.trim().isEmpty ? 'None' : selectedFamily.trim();
    final options = <String>{'None', ...families, normalizedSelected}.toList();

    return DropdownButtonFormField<String>(
      key: ValueKey('queendom_family_dropdown_$normalizedSelected'),
      initialValue: normalizedSelected,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Family',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.diversity_3_outlined),
      ),
      items: options
          .map(
            (fam) => DropdownMenuItem<String>(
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
                  Flexible(
                    child: Text(
                      fam,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      onChanged: (value) => onChanged(value ?? 'None'),
    );
  }
}
