/// Notices from Firebase Cloud Messaging: permission, arrival and taps.
///
/// Without the Firebase files (google-services.json, GoogleService-Info.plist)
/// everything here stays off and the app works as before.
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'push_navigation.dart';

/// `--dart-define=FAKE_PUSH_CLAIM=<claim id>` acts as if a tap on that claim's
/// notice had started the app.
const _fakeClaim = String.fromEnvironment('FAKE_PUSH_CLAIM');

const _askedKey = 'push_permission_asked';

/// The part of Firebase the app uses, so tests can replace it.
abstract class PushMessaging {
  /// False if notices are not available on this device or build.
  Future<bool> init();
  Future<void> requestPermission();

  /// Data of the notices that arrive with the app in front.
  Stream<Map<String, dynamic>> get foreground;

  /// Data of the notices tapped with the app in background.
  Stream<Map<String, dynamic>> get opened;

  /// Data of the notice whose tap started the app.
  Future<Map<String, dynamic>?> initialMessage();
}

// The system shows the notice by itself; there is nothing to do here.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {}

class FirebasePushMessaging implements PushMessaging {
  @override
  Future<bool> init() async {
    final mobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!mobile) return false;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      return true;
    } catch (e) {
      debugPrint('Notices off, Firebase not configured: $e');
      return false;
    }
  }

  @override
  Future<void> requestPermission() =>
      FirebaseMessaging.instance.requestPermission();

  @override
  Stream<Map<String, dynamic>> get foreground =>
      FirebaseMessaging.onMessage.map((m) => m.data);

  @override
  Stream<Map<String, dynamic>> get opened =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Future<Map<String, dynamic>?> initialMessage() async =>
      (await FirebaseMessaging.instance.getInitialMessage())?.data;

  // TODO PROPOSED (backend, C2-E6a.1): there is no endpoint to register a
  // phone yet. When there is, send FirebaseMessaging.instance.getToken() after
  // login and again on FirebaseMessaging.instance.onTokenRefresh.
}

class PushNotificationsService {
  PushNotificationsService(this.messaging);

  static PushNotificationsService instance =
      PushNotificationsService(FirebasePushMessaging());

  final PushMessaging messaging;

  Future<void>? _ready;
  bool _available = false;

  /// Call once, when the app starts. Does not ask for permission.
  Future<void> start(GlobalKey<NavigatorState> navigatorKey) =>
      _ready = _start(navigatorKey);

  Future<void> _start(GlobalKey<NavigatorState> key) async {
    if (_fakeClaim.isNotEmpty) {
      PushNavigator.instance.open({
        'type': 'claim_reply',
        'claimNumber': _fakeClaim,
        'claimId': _fakeClaim,
      });
    }
    try {
      _available = await messaging.init();
      if (!_available) return;
      messaging.foreground.listen((data) => _showNotice(data, key));
      messaging.opened.listen((data) =>
          PushNavigator.instance.open(data, navigator: key.currentState));
      final initial = await messaging.initialMessage();
      // Waits for Home, after splash and login.
      if (initial != null) await PushNavigator.instance.open(initial);
    } catch (e) {
      debugPrint('Notices unavailable: $e');
    }
  }

  /// Home calls this once there is a session.
  Future<void> onHome(NavigatorState navigator) async {
    await _ready;
    if (!navigator.mounted) return;
    unawaited(PushNavigator.instance.openPending(navigator));
    if (!_available) return;
    final prefs = await SharedPreferences.getInstance();
    // Asked once: after a "no", only the phone settings can turn it on.
    if (prefs.getBool(_askedKey) ?? false) return;
    await prefs.setBool(_askedKey, true);
    try {
      await messaging.requestPermission();
    } catch (e) {
      debugPrint('Notification permission failed: $e');
    }
  }

  Future<void> _showNotice(
      Map<String, dynamic> data, GlobalKey<NavigatorState> key) async {
    final notice = parseReplyNotification(data);
    if (notice == null || !await PushNavigator.instance.hasSession()) return;
    final navigator = key.currentState;
    if (navigator == null || !navigator.mounted) return;
    final messenger = ScaffoldMessenger.of(navigator.context);
    final text = replyNoticeText(notice);
    void open() {
      messenger.hideCurrentSnackBar();
      PushNavigator.instance.open(data, navigator: navigator);
    }

    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      persist: false,
      content: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text.title,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(text.body),
          ],
        ),
      ),
      action: SnackBarAction(label: 'View', onPressed: open),
    ));
  }
}
