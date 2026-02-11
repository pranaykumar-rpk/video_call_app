import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  /// Returns true if both camera and microphone permissions are granted.
  static Future<bool> hasCameraAndMic() async {
    final camera = await Permission.camera.status;
    final mic = await Permission.microphone.status;
    return camera.isGranted && mic.isGranted;
  }

  /// Requests camera and microphone permissions.
  /// Returns true if both are granted after the request.
  static Future<bool> requestCameraAndMic() async {
    final statuses = await [
      Permission.camera,
      Permission.microphone,
    ].request();

    return statuses[Permission.camera]!.isGranted &&
        statuses[Permission.microphone]!.isGranted;
  }

  /// Returns true if either permission is permanently denied.
  static Future<bool> isPermanentlyDenied() async {
    final camera = await Permission.camera.status;
    final mic = await Permission.microphone.status;
    return camera.isPermanentlyDenied || mic.isPermanentlyDenied;
  }

  /// Opens app settings so the user can grant permissions manually.
  static Future<void> openSettings() async {
    await openAppSettings();
  }
}
