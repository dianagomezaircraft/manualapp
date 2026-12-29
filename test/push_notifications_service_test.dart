import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Fake;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/services/push_navigation.dart';
import 'package:arts_claims_app/services/push_notifications_service.dart';

import 'push_navigation_test.dart' show Fake, data;

/// Stands in for Firebase.
class FakeMessaging implements PushMessaging {
  bool available = true;
  bool rejects = false;
  int permissionRequests = 0;
  Map<String, dynamic>? initial;
  final foregroundController = StreamController<Map<String, dynamic>>();
  final openedController = StreamController<Map<String, dynamic>>();

  @override
  Future<bool> init() async => available;

  @override
  Future<void> requestPermission() async {
    permissionRequests++;
    if (rejects) throw Exception('denied');
  }

  @override
  Stream<Map<String, dynamic>> get foreground => foregroundController.stream;

  @override
  Stream<Map<String, dynamic>> get opened => openedController.stream;

  @override
  Future<Map<String, dynamic>?> initialMessage() async => initial;
}

void main() {
  late Fake fake;
  late FakeMessaging messaging;
  late PushNotificationsService service;
  late GlobalKey<NavigatorState> key;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = Fake();
    messaging = FakeMessaging();
    service = PushNotificationsService(messaging);
    key = GlobalKey<NavigatorState>();
    final previous = PushNavigator.instance;
    PushNavigator.instance = fake.navigator;
    addTearDown(() => PushNavigator.instance = previous);
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        navigatorKey: key, home: const Scaffold(body: Text('start'))));
    await service.start(key);
    await tester.pumpAndSettle();
  }

  testWidgets('permission is asked after login, not at start, and only once',
      (tester) async {
    await start(tester);
    expect(messaging.permissionRequests, 0);

    await service.onHome(key.currentState!);
    await service.onHome(key.currentState!);

    expect(messaging.permissionRequests, 1);
  });

  testWidgets('a refused or failing permission breaks nothing',
      (tester) async {
    messaging.rejects = true;
    await start(tester);

    await service.onHome(key.currentState!);
    await service.onHome(key.currentState!);

    expect(messaging.permissionRequests, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without Firebase nothing is asked or shown', (tester) async {
    messaging.available = false;
    await start(tester);

    await service.onHome(key.currentState!);
    messaging.foregroundController.add(data);
    await tester.pumpAndSettle();

    expect(messaging.permissionRequests, 0);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final target in ['View', 'You have a reply']) {
    testWidgets('app open: a generic notice; tapping "$target" opens the claim',
        (tester) async {
      await start(tester);

      messaging.foregroundController
          .add({...data, 'body': 'secret text', 'message': 'secret text'});
      await tester.pumpAndSettle();
      expect(find.text('Claim IN-2026-0147'), findsOneWidget);
      expect(find.text('You have a reply'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.byType(ClaimMessagesScreen), findsNothing);

      await tester.tap(find.text(target));
      await tester.pumpAndSettle();
      expect(find.byType(ClaimMessagesScreen), findsOneWidget);
    });
  }

  testWidgets('app open: the notice leaves by itself', (tester) async {
    await start(tester);
    messaging.foregroundController.add(data);
    await tester.pumpAndSettle();

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('app open: no notice without a session or for other types',
      (tester) async {
    await start(tester);

    messaging.foregroundController.add({...data, 'type': 'other'});
    fake.session = false;
    messaging.foregroundController.add(data);
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('in background: tapping opens the claim', (tester) async {
    await start(tester);

    messaging.openedController.add(data);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });

  testWidgets('closed app: the claim waits for Home', (tester) async {
    messaging.initial = data;
    await start(tester);
    expect(find.byType(ClaimMessagesScreen), findsNothing);

    await service.onHome(key.currentState!);
    await tester.pumpAndSettle();

    expect(find.byType(ClaimMessagesScreen), findsOneWidget);
  });
}
