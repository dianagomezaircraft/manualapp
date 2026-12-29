import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/main.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/settings_screen.dart';
import 'package:arts_claims_app/services/auth_service.dart';
import 'package:arts_claims_app/services/messages_repository.dart';
import 'package:arts_claims_app/services/notification_permission_service.dart';
import 'package:arts_claims_app/services/push_registration_service.dart';
import 'package:arts_claims_app/widgets/notification_permission.dart';

import 'push_fakes.dart';

/// Records what the app tells the service. No request leaves the test.
class RecordingPush extends PushRegistrationService {
  RecordingPush(this.events);
  final List<String> events;

  @override
  void start() => events.add('start');
  @override
  Future<void> sessionStarted() async => events.add('started');
  @override
  Future<void> sync() async => events.add('sync');
  @override
  Future<void> sessionEnded() async {
    final prefs = await SharedPreferences.getInstance();
    events.add('ended, token: ${prefs.getString('accessToken')}');
  }
}

void main() {
  late List<String> events;
  late int status;

  setUp(() {
    events = [];
    status = 200;
    PushRegistrationService.instance = RecordingPush(events);
    addTearDown(
        () => PushRegistrationService.instance = PushRegistrationService());
  });

  Future<T> offlineApi<T>(Future<T> Function() body) => http.runWithClient(
      body,
      () => MockClient((request) async {
            final name = request.url.pathSegments.last;
            if (name == 'logout') events.add('logout request');
            return http.Response(
                jsonEncode({
                  'accessToken': 'new',
                  'refreshToken': 'r',
                  'user': {'id': '1', 'email': 'a@example.com'},
                }),
                status);
          }));

  test('password login starts the push session', () async {
    SharedPreferences.setMockInitialValues({});
    await offlineApi(() => AuthService().login('a@example.com', 'x'));
    expect(events, ['started']);
  });

  test('failed login does not', () async {
    SharedPreferences.setMockInitialValues({});
    status = 401;
    await offlineApi(() => AuthService().login('a@example.com', 'x'));
    expect(events, isEmpty);
  });

  test('biometric login starts the push session', () async {
    SharedPreferences.setMockInitialValues({'refreshToken': 'r'});
    await offlineApi(() => AuthService().refreshSession());
    expect(events, ['started']);
  });

  test('renewing the access token does not start another one', () async {
    SharedPreferences.setMockInitialValues({'refreshToken': 'r'});
    await offlineApi(() => AuthService().refreshAccessToken());
    expect(events, isEmpty);
  });

  test('logout ends it while the access token is still valid', () async {
    SharedPreferences.setMockInitialValues({'accessToken': 't'});
    await offlineApi(() => AuthService().logout());
    expect(events, ['ended, token: t', 'logout request']);
  });

  test('logout with biometrics on ends it too', () async {
    SharedPreferences.setMockInitialValues(
        {'accessToken': 't', 'biometric_enabled': true});
    await offlineApi(() => AuthService().logout());
    expect(events, ['ended, token: t']);
    expect(await AuthService().isLoggedIn(), isTrue);
  });

  testWidgets('the app starts the service once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final name in ['messages', 'events']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('com.llfbandit.app_links/$name'), (_) async => null);
    }
    await tester.pumpWidget(const ARTSClaimsApp());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(events, ['start']);
  });

  testWidgets('opening the app with a saved session starts it', (tester) async {
    SharedPreferences.setMockInitialValues({'accessToken': 't'});
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(events, ['started']);
  });

  testWidgets('opening the app locked by biometrics does not', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'accessToken': 't', 'biometric_enabled': true});
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(events, isEmpty);
  });

  testWidgets('the Settings row registers the phone', (tester) async {
    SharedPreferences.setMockInitialValues({
      'accessToken': 't',
      'user': jsonEncode({'id': '1', 'email': 'a@example.com'}),
    });
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    final row = tester.widget<NotificationSettingsTile>(
        find.byType(NotificationSettingsTile, skipOffstage: false));
    await row.onGranted?.call();
    expect(events, ['sync']);
  });

  testWidgets('allowing notifications in a conversation turns them on',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final phone = FakePermission()..status = NotificationPermission.denied;
    await tester.pumpWidget(MaterialApp(
      home: ClaimMessagesScreen(
        claimId: '1',
        claimNumber: 'IN-2026-001',
        repository: FakeMessagesRepository(
            currentUserId: 'u1', scenario: 'empty', delay: Duration.zero),
        notifications: NotificationPermissionService(gateway: phone),
      ),
    ));
    await tester.pumpAndSettle();
    expect(events, isEmpty);

    phone.status = NotificationPermission.granted;
    await tester.tap(find.text('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(events, ['sync']);
  });
}
