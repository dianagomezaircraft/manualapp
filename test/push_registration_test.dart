import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/services/notification_permission_service.dart';
import 'package:arts_claims_app/services/push_registration_service.dart';

import 'push_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePermission phone;
  late FakePush push;
  late FakeDeviceApi api;
  late NotificationPermissionService permission;
  late PushRegistrationService service;

  PushRegistrationService create() {
    final s = PushRegistrationService(
      gateway: push,
      api: api,
      permission: permission,
      callTimeout: const Duration(milliseconds: 200),
      logoutLimit: const Duration(milliseconds: 50),
    );
    addTearDown(s.dispose);
    return s;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  Future<void> resume() async {
    final binding = TestWidgetsFlutterBinding.instance;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    phone = FakePermission();
    push = FakePush();
    api = FakeDeviceApi();
    permission = NotificationPermissionService(gateway: phone);
    await permission.markAnswered();
    service = create();
  });

  group('registers', () {
    test('at session start when the permission was already granted', () async {
      await service.sessionStarted();
      expect(api.owners, {push.id: 'A'});
    });

    test('when the permission is granted during the session', () async {
      phone.status = NotificationPermission.denied;
      await service.sessionStarted();
      expect(api.log, isEmpty);

      phone.status = NotificationPermission.granted;
      await service.sync();
      expect(api.owners, {push.id: 'A'});
    });

    test('only once per session while the id is the same', () async {
      await service.sessionStarted();
      await service.sync();
      expect(api.log, ['register']);
    });

    test('the new id when it changes', () async {
      service.start();
      await service.sessionStarted();
      push.renew();
      await settle();
      expect(api.owners[push.id], 'A');
    });
  });

  group('does not register', () {
    test('before the user has seen the explanation', () async {
      SharedPreferences.setMockInitialValues({});
      await service.sessionStarted();
      expect(api.log, isEmpty);
    });

    test('without a session', () async {
      service.start();
      await service.sync();
      push.renew();
      await settle();
      expect(api.log, isEmpty);
    });

    test('or touch push at all where it is not supported', () async {
      push = FakePush(isSupported: false);
      service = create()..start();
      await service.sessionStarted();
      await service.sync();
      await service.sessionEnded();
      expect(push.calls, 0);
      expect(push.ids.hasListener, isFalse);
      expect(api.log, isEmpty);
    });
  });

  group('network failure', () {
    test('never throws and is retried when the app comes back', () async {
      service.start();
      api.offline = true;
      await service.sessionStarted();
      expect(api.owners, isEmpty);

      api.offline = false;
      await resume();
      expect(api.owners, {push.id: 'A'});
    });

    test('a call that hangs does not block later ones', () async {
      api.hold = Completer<void>();
      await service.sessionStarted();
      api.hold = null;
      await service.sync();
      expect(api.owners, {push.id: 'A'});
    });

    test('logs do not contain the id', () async {
      final lines = <String?>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => lines.add(message);
      addTearDown(() => debugPrint = original);

      api.offline = true;
      await service.sessionStarted();
      push.offline = true;
      await service.sessionEnded();
      expect(lines, isNotEmpty);
      expect(lines.join(), isNot(contains('secret-push-id')));
    });
  });

  group('logout', () {
    test('removes the registration and invalidates the id', () async {
      await service.sessionStarted();
      final old = push.id;
      await service.sessionEnded();
      expect(api.owners, isEmpty);
      expect(push.id, isNot(old));
    });

    test('is not followed by a new registration', () async {
      service.start();
      await service.sessionStarted();
      await service.sessionEnded();
      await resume();
      expect(api.log, ['register', 'unregister']);
    });

    test('does nothing when the phone was never registered', () async {
      phone.status = NotificationPermission.denied;
      await service.sessionStarted();
      await service.sessionEnded();
      expect(push.calls, 0);
      expect(api.log, isEmpty);
    });

    test('works after a restart that could not register again', () async {
      await service.sessionStarted();
      service = create();
      api.offline = true;
      await service.sessionStarted();
      api.offline = false;
      await service.sessionEnded();
      expect(api.owners, isEmpty);
    });

    test('does not wait longer than the limit', () async {
      await service.sessionStarted();
      push.renew();
      api.hold = Completer<void>();
      unawaited(service.sync());
      final watch = Stopwatch()..start();
      await service.sessionEnded();
      expect(watch.elapsedMilliseconds, lessThan(180));
    });

    test('offline: invalidates the id later, even after a restart', () async {
      await service.sessionStarted();
      final old = push.id;
      api.offline = push.offline = true;
      await service.sessionEnded();
      expect(push.id, old);

      push.offline = false;
      create().start();
      await settle();
      expect(push.id, isNot(old));
    });

    test('a locked app that did not log out stays registered', () async {
      await service.sessionStarted();
      final id = push.id;
      create().start();
      await settle();
      expect(push.id, id);
      expect(api.owners, {id: 'A'});
    });
  });

  group('another user on the same phone', () {
    test('takes over without seeing the permission dialog', () async {
      await service.sessionStarted();
      await service.sessionEnded();
      api.user = 'B';
      await service.sessionStarted();
      expect(api.owners, {push.id: 'B'});
    });

    test('takes over even if the previous logout was offline', () async {
      await service.sessionStarted();
      api.offline = push.offline = true;
      await service.sessionEnded();

      api
        ..offline = false
        ..user = 'B';
      push.offline = false;
      await service.sessionStarted();
      expect(api.owners.values, ['B']);
      final id = push.id;

      // The pending clean-up of A must not drop B's registration, not even
      // when the app opens locked by biometrics.
      create().start();
      await settle();
      expect(push.id, id);
    });

    test('a slow registration of the previous user does not win', () async {
      final hold = api.hold = Completer<void>();
      final first = service.sessionStarted();
      await settle();
      final logout = service.sessionEnded();
      hold.complete();
      api.hold = null;
      await Future.wait([first, logout]);
      api.user = 'B';
      await service.sessionStarted();
      expect(api.owners, {push.id: 'B'});
    });
  });
}
