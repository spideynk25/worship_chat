import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:worship_chat/common/utils/utils.dart';

class CameraPermissionHandler {
  static Future<bool> requestCameraPermission(BuildContext context) async {
    final cameraStatus = await Permission.camera.status;
    final microphoneStatus = await Permission.microphone.status;

    if (cameraStatus.isGranted && microphoneStatus.isGranted) {
      return true;
    }

    // Request permissions
    Map<Permission, PermissionStatus> statuses = await [
      Permission.camera,
      Permission.microphone,
    ].request();

    final cameraGranted = statuses[Permission.camera]?.isGranted ?? false;
    final microphoneGranted = statuses[Permission.microphone]?.isGranted ?? false;

    if (cameraGranted && microphoneGranted) {
      return true;
    }

    // Check if permanently denied
    final cameraPermanentlyDenied =
        statuses[Permission.camera]?.isPermanentlyDenied ?? false;
    final microphonePermanentlyDenied =
        statuses[Permission.microphone]?.isPermanentlyDenied ?? false;

    if (cameraPermanentlyDenied || microphonePermanentlyDenied) {
      if (context.mounted) {
        _showPermissionDeniedDialog(context);
      }
      return false;
    }

    // Permission denied
    if (context.mounted) {
      _showPermissionRequiredSnackbar(context);
    }
    return false;
  }

  static void _showPermissionDeniedDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AiAlertDialog(
        accentColor: Colors.orangeAccent,
        badgeIcon: Icons.camera_alt_outlined,
        title: const Text('Camera Permission Required'),
        content: const Text(
          'Camera and microphone permissions are required to take photos and videos. '
          'Please enable them in your device settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  static void _showPermissionRequiredSnackbar(BuildContext context) {
    AppSnackBar.warning(
      context,
      'Camera and microphone permissions are required',
    );
  }
}