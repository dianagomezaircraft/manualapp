import 'dart:async';

import 'package:arts_claims_app/services/notification_permission_service.dart';
import 'package:arts_claims_app/services/push_registration_service.dart';

class FakePermission implements NotificationPermissionGateway {
  NotificationPermission status = NotificationPermission.granted;

  @override
  bool get isSupported => true;
  @override
  Future<NotificationPermission> currentStatus() async => status;
  @override
  Future<NotificationPermission> request() async => status;
  @override
  Future<void> openSystemSettings() async {}
}

/// Stands in for the push provider: invalidating the id produces a new one.
class FakePush implements PushGateway {
  FakePush({this.isSupported = true});

  @override
  final bool isSupported;
  final ids = StreamController<String>.broadcast();
  int _n = 1;
  int calls = 0;
  bool offline = false;

  String get id => 'secret-push-id-$_n';

  void renew() {
    _n++;
    ids.add(id);
  }

  @override
  Future<String?> currentId() async {
    calls++;
    if (offline) throw Exception('offline $id');
    return id;
  }

  @override
  Future<void> invalidateId() async {
    calls++;
    if (offline) throw Exception('offline $id');
    renew();
  }

  @override
  Stream<String> get onIdChanged => ids.stream;
}

/// Stands in for the user link: one owner per push id.
class FakeDeviceApi implements PushDeviceApi {
  String user = 'A';
  bool offline = false;

  /// When set, register waits for it.
  Completer<void>? hold;
  final owners = <String, String>{};
  final log = <String>[];

  @override
  Future<void> register(String pushId) async {
    log.add('register');
    final owner = user;
    await hold?.future;
    if (offline) throw Exception('offline $pushId');
    owners[pushId] = owner;
  }

  @override
  Future<void> unregister(String pushId) async {
    log.add('unregister');
    if (offline) throw Exception('offline $pushId');
    if (owners[pushId] == user) owners.remove(pushId);
  }
}
