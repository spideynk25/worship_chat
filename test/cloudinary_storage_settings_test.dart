import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worship_chat/common/utils/cloudinary_storage_service.dart';
import 'package:worship_chat/features/settings/screens/cloudinary_storage_screen.dart';
import 'package:worship_chat/features/settings/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CloudinaryStorageService.instance.resetForTesting();
  });

  tearDown(() async {
    await CloudinaryStorageService.instance.disposeListener();
  });

  group('CloudinaryStorageService', () {
    test('defaults to Priyanka Pooja Cloudinary (debeuo9x0) and exposes both accounts', () {
      const config = CloudinaryStorageConfig();
      expect(config.activeCloudName, 'debeuo9x0');
      expect(config.activeAccount.label, 'Priyanka Pooja Cloudinary');
      expect(
        CloudinaryStorageConfig.accountFor('djr22nlx9').label,
        'Anu Rashmika Cloudinary',
      );
      expect(config.orderedCloudNames, ['debeuo9x0', 'djr22nlx9']);
      expect(formatCloudinaryFileCount(0), '0');
      expect(formatCloudinaryFileCount(999), '999');
      expect(formatCloudinaryFileCount(54970), '54,970');
      expect(formatCloudinaryFileCount(1234567), '1,234,567');
    });

    test('switches active cloud, updates uploadUrl, orderedCloudNames, and counts persistently', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = CloudinaryStorageService.instance;
      await service.initialize(prefs: prefs);

      expect(
        service.uploadUrl('auto/upload'),
        'https://api.cloudinary.com/v1_1/debeuo9x0/auto/upload',
      );

      await service.selectCloud('djr22nlx9', prefs: prefs);
      expect(service.activeCloudName, 'djr22nlx9');
      expect(service.orderedCloudNames, ['djr22nlx9', 'debeuo9x0']);
      expect(
        service.uploadUrl('upload'),
        'https://api.cloudinary.com/v1_1/djr22nlx9/upload',
      );

      await service.setFileCount('debeuo9x0', 120, prefs: prefs);
      await service.recordUploadSuccess('djr22nlx9', count: 3, prefs: prefs);
      await service.recordUploadSuccess('debeuo9x0', prefs: prefs);

      expect(service.configNotifier.value.countFor('debeuo9x0'), 121);
      expect(service.configNotifier.value.countFor('djr22nlx9'), 3);
      expect(service.configNotifier.value.totalFiles, 124);

      // Re-initialize from SharedPreferences to verify persistence
      service.resetForTesting();
      await service.initialize(prefs: prefs);
      expect(service.activeCloudName, 'djr22nlx9');
      expect(service.configNotifier.value.countFor('debeuo9x0'), 121);
      expect(service.configNotifier.value.countFor('djr22nlx9'), 3);
    });
  });

  group('CloudinaryStorageScreen & SettingsScreen', () {
    testWidgets('shows both radio options with file counts, switches selection, and updates count', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      CloudinaryStorageService.instance.resetForTesting(
        const CloudinaryStorageConfig(
          activeCloudName: 'debeuo9x0',
          fileCounts: {
            'debeuo9x0': 54970,
            'djr22nlx9': 12,
          },
        ),
      );
      await CloudinaryStorageService.instance.initialize(prefs: prefs);

      await tester.pumpWidget(
        const MaterialApp(
          home: CloudinaryStorageScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Priyanka Pooja Cloudinary'), findsAtLeastNWidgets(1));
      expect(find.text('Anu Rashmika Cloudinary'), findsOneWidget);
      expect(find.text('debeuo9x0'), findsOneWidget);
      expect(find.text('djr22nlx9'), findsOneWidget);
      expect(find.text('54,970 files added'), findsOneWidget);
      expect(find.text('12 files added'), findsOneWidget);

      // Select Anu Rashmika Cloudinary radio option
      await tester.tap(find.text('Anu Rashmika Cloudinary'));
      await tester.pumpAndSettle();

      expect(CloudinaryStorageService.instance.activeCloudName, 'djr22nlx9');
      expect(
        find.text('Saved locally: Anu Rashmika Cloudinary (cloud sync pending)'),
        findsOneWidget,
      );

      // Update file count for Anu Rashmika Cloudinary via edit dialog
      await tester.tap(find.byTooltip('Update file count').last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '42');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(
        CloudinaryStorageService.instance.configNotifier.value.countFor('djr22nlx9'),
        42,
      );
      expect(find.text('42 files added'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsScreen links to CloudinaryStorageScreen with live active cloud', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      CloudinaryStorageService.instance.resetForTesting(
        const CloudinaryStorageConfig(
          activeCloudName: 'djr22nlx9',
          fileCounts: {
            'debeuo9x0': 10,
            'djr22nlx9': 5,
          },
        ),
      );
      await CloudinaryStorageService.instance.initialize(prefs: prefs);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cloudinary Storage'), findsOneWidget);
      expect(find.text('Active: Anu Rashmika Cloudinary'), findsOneWidget);
      expect(find.text('15 files'), findsOneWidget);

      await tester.ensureVisible(find.text('Cloudinary Storage'));
      await tester.tap(find.text('Cloudinary Storage'));
      await tester.pumpAndSettle();

      expect(find.byType(CloudinaryStorageScreen), findsOneWidget);
      expect(find.text('10 files added'), findsOneWidget);
      expect(find.text('5 files added'), findsOneWidget);
    });
  });
}
