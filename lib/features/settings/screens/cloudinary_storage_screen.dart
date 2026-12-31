import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/common/utils/cloudinary_thumbnail_backfill_service.dart';
import 'package:worship_chat/common/utils/utils.dart';
import 'package:worship_chat/common/widgets/desktop_layout.dart';

/// Settings screen for choosing which Cloudinary account receives new media
/// uploads and viewing/updating per-cloud uploaded file counts.
class CloudinaryStorageScreen extends StatefulWidget {
  static const String routeName = '/cloudinary-storage-screen';

  const CloudinaryStorageScreen({super.key});

  @override
  State<CloudinaryStorageScreen> createState() =>
      _CloudinaryStorageScreenState();
}

class _CloudinaryStorageScreenState extends State<CloudinaryStorageScreen> {
  static const Color _bgTop = Color(0xFF161426);
  static const Color _bgBottom = Color(0xFF0F0E17);
  static const Color _cardBg = Color(0xFF161426);
  static const Color _accentPrimary = Color(0xFF38BDF8);
  static const Color _accentSecondary = Color(0xFFA78BFA);

  bool _isUpdatingCloud = false;
  int? _backfillBatchLimit = 200;

  @override
  void initState() {
    super.initState();
    CloudinaryStorageService.instance.ensureLoaded();
  }

  Future<void> _selectCloud(String? cloudName) async {
    if (cloudName == null || _isUpdatingCloud) return;
    final current = CloudinaryStorageService.instance.activeCloudName;
    if (cloudName == current) return;

    final account = CloudinaryStorageConfig.accountFor(cloudName);
    setState(() => _isUpdatingCloud = true);
    try {
      final synced =
          await CloudinaryStorageService.instance.selectCloud(cloudName);
      if (!mounted) return;
      if (synced) {
        AppSnackBar.success(
          context,
          'New uploads will store in ${account.label}',
        );
      } else {
        AppSnackBar.info(
          context,
          'Saved locally: ${account.label} (cloud sync pending)',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingCloud = false);
      }
    }
  }

  Future<void> _showEditCountDialog(
    CloudinaryAccountOption account,
    int currentCount,
  ) async {
    final savedValue = await showDialog<int>(
      context: context,
      builder: (_) => _EditCloudinaryCountDialog(
        account: account,
        initialCount: currentCount,
      ),
    );
    if (savedValue == null || !mounted) return;

    final synced = await CloudinaryStorageService.instance.setFileCount(
      account.cloudName,
      savedValue,
    );
    if (!mounted) return;
    if (synced) {
      AppSnackBar.success(
        context,
        'Updated ${account.label} count to ${formatCloudinaryFileCount(savedValue)}',
      );
    } else {
      AppSnackBar.info(
        context,
        'Count updated locally (cloud sync pending)',
      );
    }
  }

  String _filesLabel(int count) {
    final formatted = formatCloudinaryFileCount(count);
    return count == 1 ? '$formatted file added' : '$formatted files added';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgBottom,
      appBar: AppBar(
        backgroundColor: _bgTop,
        elevation: 0,
        title: const Text(
          'Cloudinary Storage',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgTop, _bgBottom],
          ),
        ),
        child: SafeArea(
          child: ValueListenableBuilder<CloudinaryStorageConfig>(
            valueListenable: CloudinaryStorageService.instance.configNotifier,
            builder: (context, config, _) {
              final activeAccount = config.activeAccount;

              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: DesktopLayout.isWideViewport(context) ? 28 : 16,
                  vertical: 20,
                ),
                child: DesktopConstrainedBody(
                  maxWidth: 760,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSummaryCard(config, activeAccount),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          'SELECT STORAGE CLOUD',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      RadioGroup<String>(
                        groupValue: config.activeCloudName,
                        onChanged: _selectCloud,
                        child: Column(
                          children: [
                            for (int i = 0;
                                i < CloudinaryStorageConfig.accounts.length;
                                i++) ...[
                              _buildAccountOptionCard(
                                account: CloudinaryStorageConfig.accounts[i],
                                isSelected:
                                    CloudinaryStorageConfig
                                            .accounts[i].cloudName ==
                                        config.activeCloudName,
                                fileCount: config.countFor(
                                  CloudinaryStorageConfig.accounts[i].cloudName,
                                ),
                                accent: i == 0
                                    ? _accentPrimary
                                    : _accentSecondary,
                              ),
                              if (i <
                                  CloudinaryStorageConfig.accounts.length - 1)
                                const SizedBox(height: 12),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      _buildInfoCard(),
                      const SizedBox(height: 22),
                      _buildBackfillCard(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    CloudinaryStorageConfig config,
    CloudinaryAccountOption activeAccount,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _accentPrimary.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _accentPrimary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _accentPrimary.withValues(alpha: 0.4),
              ),
            ),
            child: const Icon(
              Icons.cloud_upload_rounded,
              color: _accentPrimary,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Active Upload Cloud',
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  activeAccount.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Key: ${activeAccount.cloudName} • ${formatCloudinaryFileCount(config.totalFiles)} total tracked files',
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountOptionCard({
    required CloudinaryAccountOption account,
    required bool isSelected,
    required int fileCount,
    required Color accent,
  }) {
    return Material(
      color: _cardBg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _selectCloud(account.cloudName),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? accent.withValues(alpha: 0.75)
                  : Colors.white.withValues(alpha: 0.09),
              width: isSelected ? 1.4 : 0.8,
            ),
            color: isSelected
                ? accent.withValues(alpha: 0.08)
                : Colors.transparent,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Radio<String>(
                value: account.cloudName,
                activeColor: accent,
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            account.label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.5),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              'Active',
                              style: TextStyle(
                                color: accent,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            account.cloudName,
                            style: TextStyle(
                              color: Colors.grey[300],
                              fontSize: 11,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tabColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: tabColor.withValues(alpha: 0.35),
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.perm_media_rounded,
                                size: 12,
                                color: tabColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _filesLabel(fileCount),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Update file count',
                onPressed: () => _showEditCountDialog(account, fileCount),
                icon: Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: Colors.grey[400],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _scanOldPhotos({bool includeSkipped = false}) async {
    try {
      await CloudinaryThumbnailBackfillService.instance
          .scanPending(includeSkipped: includeSkipped);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, 'Failed to scan old photos: $e');
    }
  }

  Future<void> _startBackfill() async {
    try {
      final result =
          await CloudinaryThumbnailBackfillService.instance.runBackfill(
        maxImages: _backfillBatchLimit,
        scanResult:
            CloudinaryThumbnailBackfillService.instance.progressNotifier.value.lastScan,
      );
      if (!mounted) return;
      if (result.pausedByQuota) {
        AppSnackBar.info(context, result.statusMessage);
      } else {
        AppSnackBar.success(context, result.statusMessage);
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, 'Thumbnail backfill failed: $e');
    }
  }

  Widget _buildBackfillCard() {
    const batchOptions = <(int?, String)>[
      (50, '50'),
      (200, '200'),
      (500, '500'),
      (null, 'All'),
    ];

    return ValueListenableBuilder<CloudinaryBackfillProgress>(
      valueListenable:
          CloudinaryThumbnailBackfillService.instance.progressNotifier,
      builder: (context, progress, _) {
        final scan = progress.lastScan;
        final isBusy = progress.isScanning || progress.isRunning;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _accentSecondary.withValues(alpha: 0.28),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _accentSecondary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _accentSecondary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.photo_size_select_large_rounded,
                      color: _accentSecondary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Old Photo Thumbnails',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Uploads ~420px JPEG thumbs back to each photo\'s matching cloud (0 transforms). Runs in background even if you leave or lock the screen.',
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Batch size per run (keeps monthly bandwidth credits safe):',
                style: TextStyle(color: Colors.grey[400], fontSize: 11.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: batchOptions.map((opt) {
                  final selected = _backfillBatchLimit == opt.$1;
                  return ChoiceChip(
                    label: Text(opt.$2),
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: _accentSecondary.withValues(alpha: 0.25),
                    backgroundColor: _bgBottom,
                    side: BorderSide(
                      color: selected ? _accentSecondary : Colors.white12,
                    ),
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.grey[400],
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    ),
                    onSelected: isBusy
                        ? null
                        : (_) => setState(() => _backfillBatchLimit = opt.$1),
                  );
                }).toList(),
              ),
              if (scan != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _bgBottom.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatCloudinaryFileCount(scan.totalPending)} pending • ${formatCloudinaryFileCount(scan.alreadyDoneCount)} already have thumbnails',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final acc in CloudinaryStorageConfig.accounts)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '${acc.label} (${acc.cloudName}): ${formatCloudinaryFileCount(scan.pendingByCloud[acc.cloudName] ?? 0)} pending',
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      if (scan.skippedPreviouslyCount > 0) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${formatCloudinaryFileCount(scan.skippedPreviouslyCount)} previously skipped (already small/GIF)',
                                style: TextStyle(
                                  color: Colors.grey[500],
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: isBusy
                                  ? null
                                  : () => _scanOldPhotos(includeSkipped: true),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                              ),
                              child: const Text(
                                'Retry Skipped',
                                style: TextStyle(
                                  color: _accentSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (progress.isRunning || progress.statusMessage.isNotEmpty) ...[
                const SizedBox(height: 12),
                if (progress.isRunning || progress.isScanning)
                  LinearProgressIndicator(
                    value: progress.isScanning ? null : progress.fraction,
                    backgroundColor: Colors.white10,
                    color: _accentSecondary,
                  ),
                if (progress.statusMessage.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    progress.statusMessage,
                    style: TextStyle(color: Colors.grey[300], fontSize: 11.5),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isBusy ? null : _scanOldPhotos,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.search_rounded, size: 17),
                      label: Text(
                        progress.isScanning ? 'Scanning...' : 'Scan Old Photos',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: progress.isRunning
                        ? ElevatedButton.icon(
                            onPressed: progress.cancelRequested
                                ? null
                                : CloudinaryThumbnailBackfillService
                                    .instance.cancel,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                              foregroundColor: Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                            ),
                            icon: const Icon(Icons.stop_rounded, size: 17),
                            label: Text(
                              progress.cancelRequested
                                  ? 'Stopping...'
                                  : 'Stop',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : ElevatedButton.icon(
                            onPressed: isBusy ? null : _startBackfill,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _accentSecondary,
                              foregroundColor: Colors.white,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                            ),
                            icon: const Icon(
                              Icons.cloud_upload_rounded,
                              size: 17,
                            ),
                            label: const Text(
                              'Start Backfill',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: Colors.grey[400],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'All new photos, videos, documents, profile pictures, and statuses upload to the selected cloud. Existing media already stored on either cloud remains accessible. Use the edit button next to a cloud to align its starting count with your Cloudinary Console total.',
              style: TextStyle(
                color: Colors.grey[400],
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditCloudinaryCountDialog extends StatefulWidget {
  final CloudinaryAccountOption account;
  final int initialCount;

  const _EditCloudinaryCountDialog({
    required this.account,
    required this.initialCount,
  });

  @override
  State<_EditCloudinaryCountDialog> createState() =>
      _EditCloudinaryCountDialogState();
}

class _EditCloudinaryCountDialogState
    extends State<_EditCloudinaryCountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialCount.toString());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1B2E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      title: const Text(
        'Update File Count',
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Set the total files count for ${widget.account.label} (${widget.account.cloudName}). New uploads increment this automatically.',
              style: TextStyle(color: Colors.grey[400], fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Files added',
                labelStyle: TextStyle(color: Colors.grey[400]),
                filled: true,
                fillColor: const Color(0xFF12101E),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: _CloudinaryStorageScreenState._accentPrimary,
                  ),
                ),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) return 'Enter a number';
                final parsed = int.tryParse(trimmed);
                if (parsed == null || parsed < 0) {
                  return 'Enter a valid non-negative count';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: Colors.grey[400])),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _CloudinaryStorageScreenState._accentPrimary,
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.pop(context, int.parse(_controller.text.trim()));
            }
          },
          child: const Text(
            'Save',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
