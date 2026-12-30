import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:shared_preferences/shared_preferences.dart';

enum NotificationPermission {
  granted,

  /// Not granted, but the phone may still show its permission dialog.
  denied,

  /// The phone will not show the dialog again; only its settings can change it.
  permanentlyDenied,
}

/// Decides whether to explain why the app wants to send notifications.
bool shouldShowNotificationExplanation({
  required bool alreadyAnswered,
  required bool alreadyGranted,
}) =>
    !alreadyAnswered && !alreadyGranted;

/// Access to the phone's notification permission. Replaced by a fake in tests.
abstract class NotificationPermissionGateway {
  bool get isSupported;
  Future<NotificationPermission> currentStatus();
  Future<NotificationPermission> request();
  Future<void> openSystemSettings();
}

class _DeviceGateway implements NotificationPermissionGateway {
  const _DeviceGateway();

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<NotificationPermission> currentStatus() async =>
      _map(await ph.Permission.notification.status);

  @override
  Future<NotificationPermission> request() async =>
      _map(await ph.Permission.notification.request());

  @override
  Future<void> openSystemSettings() => ph.openAppSettings();

  NotificationPermission _map(ph.PermissionStatus status) {
    if (status.isGranted || status.isProvisional) {
      return NotificationPermission.granted;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return NotificationPermission.permanentlyDenied;
    }
    return NotificationPermission.denied;
  }
}

class NotificationPermissionService {
  NotificationPermissionService({NotificationPermissionGateway? gateway})
      : _gateway = gateway ?? const _DeviceGateway();

  static final NotificationPermissionService instance =
      NotificationPermissionService();

  // Kept on logout on purpose: the permission belongs to the phone, not the user.
  static const _answeredKey = 'notification_permission_answered';

  final NotificationPermissionGateway _gateway;

  bool get isSupported => _gateway.isSupported;

  Future<bool> hasAnswered() async =>
      (await SharedPreferences.getInstance()).getBool(_answeredKey) ?? false;

  Future<void> markAnswered() async =>
      (await SharedPreferences.getInstance()).setBool(_answeredKey, true);

  // A plugin failure must never block the conversation, so it reads as denied.
  Future<NotificationPermission> currentStatus() =>
      _orDenied(_gateway.currentStatus);

  Future<NotificationPermission> request() => _orDenied(_gateway.request);

  Future<void> openSystemSettings() async {
    try {
      await _gateway.openSystemSettings();
    } catch (e) {
      debugPrint('Could not open the phone settings: $e');
    }
  }

  Future<NotificationPermission> _orDenied(
    Future<NotificationPermission> Function() call,
  ) async {
    try {
      return await call();
    } catch (e) {
      debugPrint('Notification permission failed: $e');
      return NotificationPermission.denied;
    }
  }
}
