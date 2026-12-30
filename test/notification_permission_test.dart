import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/settings_screen.dart';
import 'package:arts_claims_app/services/messages_repository.dart';
import 'package:arts_claims_app/services/notification_permission_service.dart';
import 'package:arts_claims_app/widgets/notification_permission.dart';

/// Stands in for the phone: [status] is the current permission and
/// [answer] is what the user picks in the system dialog.
class FakeGateway implements NotificationPermissionGateway {
  FakeGateway({
    this.status = NotificationPermission.denied,
    this.answer = NotificationPermission.granted,
  });

  NotificationPermission status;
  NotificationPermission answer;
  bool fails = false;
  int requests = 0;
  int settingsOpened = 0;

  @override
  bool get isSupported => true;

  @override
  Future<NotificationPermission> currentStatus() async => status;

  @override
  Future<NotificationPermission> request() async {
    requests++;
    if (fails) throw Exception('plugin error');
    return status = answer;
  }

  @override
  Future<void> openSystemSettings() async => settingsOpened++;
}

void main() {
  late FakeGateway phone;
  late NotificationPermissionService service;
  late int registered;

  const title = 'Stay up to date on your claim';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phone = FakeGateway();
    service = NotificationPermissionService(gateway: phone);
    registered = 0;
  });

  group('shouldShowNotificationExplanation', () {
    test('never asked returns true', () {
      expect(
        shouldShowNotificationExplanation(
            alreadyAnswered: false, alreadyGranted: false),
        isTrue,
      );
    });
    test('already answered returns false', () {
      expect(
        shouldShowNotificationExplanation(
            alreadyAnswered: true, alreadyGranted: false),
        isFalse,
      );
    });
    test('already granted by the phone returns false', () {
      expect(
        shouldShowNotificationExplanation(
            alreadyAnswered: false, alreadyGranted: true),
        isFalse,
      );
    });
  });

  // Stands in for the conversation screen, which asks when it opens.
  Future<void> openConversation(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => askForNotificationsOnce(
              context,
              service: service,
              onGranted: () async => registered++,
            ),
            child: const Text('Open conversation'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open conversation'));
    await tester.pumpAndSettle();
  }

  testWidgets('explains first, then asks and registers the phone',
      (tester) async {
    await openConversation(tester);
    expect(find.text(title), findsOneWidget);
    expect(phone.requests, 0);

    await tester.tap(find.text('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(phone.requests, 1);
    expect(registered, 1);
    expect(find.text(title), findsNothing);
  });

  testWidgets('denied: keeps working, offers Settings, does not ask again',
      (tester) async {
    phone.answer = NotificationPermission.permanentlyDenied;
    await openConversation(tester);
    await tester.tap(find.text('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(registered, 0);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(phone.settingsOpened, 1);

    await openConversation(tester);
    expect(find.text(title), findsNothing);
    expect(phone.requests, 1);
  });

  testWidgets('"Not now" never opens the system dialog nor asks again',
      (tester) async {
    await openConversation(tester);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(phone.requests, 0);
    expect(registered, 0);

    await openConversation(tester);
    expect(find.text(title), findsNothing);
  });

  testWidgets('back button counts as "Not now"', (tester) async {
    await openConversation(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await service.hasAnswered(), isTrue);
    expect(phone.requests, 0);
  });

  testWidgets('phone that already allows them: no explanation, registers',
      (tester) async {
    phone.status = NotificationPermission.granted;
    await openConversation(tester);
    expect(find.text(title), findsNothing);
    expect(registered, 1);
  });

  testWidgets('a plugin error does not break the app', (tester) async {
    phone.fails = true;
    await openConversation(tester);
    await tester.tap(find.text('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(registered, 0);
  });

  testWidgets('explanation fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await openConversation(tester);
    expect(tester.takeException(), isNull);

    // Answer it: an open explanation would block the ones in later tests.
    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
  });

  group('Settings row', () {
    Future<void> openSettings(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NotificationSettingsTile(
            key: UniqueKey(),
            service: service,
            onGranted: () async => registered++,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    bool isOn(WidgetTester tester) =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

    testWidgets('is hidden until the user has been asked', (tester) async {
      await openSettings(tester);
      expect(find.byType(SwitchListTile), findsNothing);
    });

    testWidgets('after "Not now" it asks and turns on', (tester) async {
      await service.markAnswered();
      await openSettings(tester);
      expect(isOn(tester), isFalse);

      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(phone.requests, 1);
      expect(registered, 1);
      expect(isOn(tester), isTrue);
    });

    testWidgets('denied for good: opens Settings and refreshes on return',
        (tester) async {
      await service.markAnswered();
      phone.status = NotificationPermission.permanentlyDenied;
      await openSettings(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(phone.settingsOpened, 1);
      expect(phone.requests, 0);

      phone.status = NotificationPermission.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
      expect(registered, 1);
    });

    testWidgets('turning off goes to the phone settings', (tester) async {
      await service.markAnswered();
      phone.status = NotificationPermission.granted;
      await openSettings(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(phone.settingsOpened, 1);
    });
  });

  testWidgets('Settings screen fits a small phone', (tester) async {
    SharedPreferences.setMockInitialValues({
      'accessToken': 'test-token',
      'userEmail': 'emma@example.com',
      'user': jsonEncode({'id': '1', 'email': 'emma@example.com'}),
    });
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Biometric Unlock'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
  });

  testWidgets('opening a conversation asks once and keeps it usable',
      (tester) async {
    Future<void> openConversation() async {
      await tester.pumpWidget(MaterialApp(
        home: ClaimMessagesScreen(
          key: UniqueKey(),
          claimId: 'c1',
          claimNumber: 'IN-2026-0147',
          repository: FakeMessagesRepository(
              currentUserId: 'u1', scenario: 'empty', delay: Duration.zero),
          notifications: service,
        ),
      ));
      await tester.pumpAndSettle();
    }

    await openConversation();
    expect(find.text(title), findsOneWidget);
    await tester.tap(find.text('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(phone.requests, 1);
    expect(find.textContaining('No messages yet'), findsOneWidget);

    await openConversation();
    expect(find.text(title), findsNothing);
    expect(phone.requests, 1);
  });
}
