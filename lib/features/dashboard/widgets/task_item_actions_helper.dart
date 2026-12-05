import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';

/// Formats a task or subtask's title and optional description for clipboard copy.
String formatTaskCopyText({
  required String title,
  String description = '',
}) {
  final cleanTitle = title.trim();
  final cleanDescription = description.trim();
  if (cleanTitle.isEmpty) return cleanDescription;
  if (cleanDescription.isEmpty) return cleanTitle;
  return '$cleanTitle\n$cleanDescription';
}

/// Copies formatted task/subtask content to the clipboard and shows feedback.
Future<void> copyTaskOrSubtaskText(
  BuildContext context, {
  required String title,
  String description = '',
  required String itemLabel,
}) async {
  final text = formatTaskCopyText(title: title, description: description);
  if (text.isEmpty) return;

  await HapticFeedback.mediumImpact();
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    AppSnackBar.success(context, '$itemLabel copied');
  }
}

/// Shared delete confirmation dialog used by both tasks and subtasks.
Future<bool> showTaskDeleteConfirmDialog(
  BuildContext context, {
  required String dialogTitle,
  required String message,
}) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: mobileChatBoxColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: dividerColor),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            dialogTitle,
            style: const TextStyle(
              color: textColor,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: const TextStyle(color: greyColor, fontSize: 14, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel', style: TextStyle(color: greyColor)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text(
            'Delete',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
  return confirm == true;
}

/// Wraps a task or subtask card in an end-to-start swipe-to-delete [Dismissible].
class SwipeToDeleteCard extends StatelessWidget {
  final Key itemKey;
  final Future<bool> Function() onConfirmDelete;
  final VoidCallback onDeleted;
  final Widget child;

  const SwipeToDeleteCard({
    super.key,
    required this.itemKey,
    required this.onConfirmDelete,
    required this.onDeleted,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: itemKey,
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) {
        unawaited(HapticFeedback.lightImpact());
        return onConfirmDelete();
      },
      onDismissed: (_) => onDeleted(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.redAccent.withValues(alpha: 0.2),
              Colors.redAccent.withValues(alpha: 0.9),
            ],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.redAccent.withValues(alpha: 0.65),
          ),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            SizedBox(width: 8),
            Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 22,
            ),
          ],
        ),
      ),
      child: child,
    );
  }
}
