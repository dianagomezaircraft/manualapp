import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_permission_service.dart';

/// Access to the push provider, still to be chosen. Replaced by a fake in tests.
abstract class PushGateway {
  bool get isSupported;

  /// Identifier the backend needs to reach this phone; null if not ready yet.
  Future<String?> currentId();

  /// Makes the current identifier useless, so nothing sent to it arrives.
  Future<void> invalidateId();

  Stream<String> get onIdChanged;
}

/// Tells whoever sends the notifications which user this phone belongs to: the
/// provider itself or our backend, depending on the provider. Both calls throw
/// when they fail.
abstract class PushDeviceApi {
  /// Links [pushId] to the signed-in user, replacing any previous owner.
  Future<void> register(String pushId);

  Future<void> unregister(String pushId);
}

/// TODO pendiente C2-E6a.1: used until the push provider is chosen.
class _NoPushGateway implements PushGateway {
  const _NoPushGateway();

  @override
  bool get isSupported => false;

  @override
  Future<String?> currentId() async => null;

  @override
  Future<void> invalidateId() async {}

  @override
  Stream<String> get onIdChanged => const Stream.empty();
}

/// TODO pendiente C2-E6a.1: used until the push provider is chosen.
class _NoPushDeviceApi implements PushDeviceApi {
  const _NoPushDeviceApi();

  @override
  Future<void> register(String pushId) async {}

  @override
  Future<void> unregister(String pushId) async {}
}

/// Makes the signed-in user, and only them, receive notifications here.
///
/// The user only approves the permission; the rest happens on its own.
///
/// Nothing here throws or shows errors: a failure waits for the next time the
/// app is opened or comes back to the foreground.
class PushRegistrationService {
  PushRegistrationService({
    PushGateway gateway = const _NoPushGateway(),
    PushDeviceApi api = const _NoPushDeviceApi(),
    NotificationPermissionService? permission,
    Duration callTimeout = const Duration(seconds: 15),
    Duration logoutLimit = const Duration(seconds: 5),
  })  : _gateway = gateway,
        _api = api,
        _permission = permission ?? NotificationPermissionService.instance,
        _callTimeout = callTimeout,
        _logoutLimit = logoutLimit;

  /// Does nothing until it is replaced by one with a real gateway and API.
  static PushRegistrationService instance = PushRegistrationService();

  /// The backend may have this phone registered.
  static const _registeredKey = 'push_registered';

  /// A logout could not invalidate the id, so it must be tried again.
  static const _releasePendingKey = 'push_release_pending';

  final PushGateway _gateway;
  final PushDeviceApi _api;
  final NotificationPermissionService _permission;
  final Duration _callTimeout;
  final Duration _logoutLimit;

  /// Not the same as having a token: a biometric logout keeps the token.
  bool _hasSession = false;

  /// Id registered in this session; null while there is something to do.
  String? _registeredId;

  /// Runs one operation at a time, so a slow registration cannot finish after
  /// the logout that follows it.
  Future<void> _queue = Future.value();

  StreamSubscription<String>? _idChanges;
  AppLifecycleListener? _lifecycle;

  /// Call once when the app opens.
  void start() {
    if (!_gateway.isSupported || _lifecycle != null) return;
    _idChanges = _gateway.onIdChanged.listen(
      (_) => sync(),
      onError: (Object e) => _log('id changes', e),
    );
    _lifecycle = AppLifecycleListener(onResume: () {
      if (_registeredId == null) sync();
    });
    sync();
  }

  void dispose() {
    _idChanges?.cancel();
    _lifecycle?.dispose();
  }

  /// Call after every login and when the app opens with a saved session.
  Future<void> sessionStarted() {
    _hasSession = true;
    _registeredId = null;
    return sync();
  }

  /// Registers the phone if there is a session and the user allowed
  /// notifications. Safe to call at any time.
  Future<void> sync() => _enqueue('registration', _sync);

  /// Call on logout, while the access token is still valid.
  Future<void> sessionEnded() {
    _hasSession = false;
    _registeredId = null;
    return _enqueue('removal', _release)
        .timeout(_logoutLimit, onTimeout: () {});
  }

  Future<void> _sync() async {
    final prefs = await SharedPreferences.getInstance();
    if (!_hasSession || !await _isAllowed()) {
      if (prefs.getBool(_releasePendingKey) ?? false) await _invalidate(prefs);
      return;
    }
    final id = await _gateway.currentId().timeout(_callTimeout);
    if (id == null || id == _registeredId || !_hasSession) return;
    _registeredId = null;
    // Saved first: the request may arrive even if its answer does not.
    await prefs.setBool(_registeredKey, true);
    await _api.register(id).timeout(_callTimeout);
    if (!_hasSession) return;
    _registeredId = id;
    // The id now belongs to this user, so the previous one is already out.
    await prefs.remove(_releasePendingKey);
  }

  Future<void> _release() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_registeredKey) ?? false)) return;
    await prefs.setBool(_releasePendingKey, true);
    try {
      final id = await _gateway.currentId().timeout(_callTimeout);
      if (id != null) await _api.unregister(id).timeout(_callTimeout);
    } catch (e) {
      _log('removal from the backend', e);
    }
    await _invalidate(prefs);
  }

  Future<void> _invalidate(SharedPreferences prefs) async {
    await _gateway.invalidateId().timeout(_callTimeout);
    await prefs.remove(_registeredKey);
    await prefs.remove(_releasePendingKey);
  }

  /// Older Android versions grant the permission by default, so it only counts
  /// once the user has gone through the explanation step.
  Future<bool> _isAllowed() async =>
      await _permission.hasAnswered() &&
      await _permission.currentStatus() == NotificationPermission.granted;

  Future<void> _enqueue(String name, Future<void> Function() operation) {
    if (!_gateway.isSupported) return Future.value();
    return _queue = _queue.then((_) async {
      try {
        await operation();
      } catch (e) {
        _log(name, e);
      }
    });
  }

  /// Only the type: the message could contain the push id.
  void _log(String what, Object error) =>
      debugPrint('Push $what failed: ${error.runtimeType}');
}
