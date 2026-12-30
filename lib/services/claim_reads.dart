import 'package:flutter/foundation.dart';

import '../models/claim.dart';
import 'claims_service.dart';

/// Shows a claim as read as soon as its conversation is opened, without waiting
/// for the server. The server count rules again when loading it fails, or with
/// data requested after the conversation arrived.
class ClaimReads extends ChangeNotifier {
  ClaimReads._();
  static final instance = ClaimReads._();

  /// Claim id -> moment the server confirmed; null while still waiting.
  final _read = <String, int?>{};
  int _clock = 0;

  int unread(Claim claim) =>
      _read.containsKey(claim.id) ? 0 : claim.unreadCount;

  /// [fetch] is the request for the conversation, which the server answers by
  /// marking it as read.
  Future<ClaimsResult<T>> track<T>(
      String claimId, Future<ClaimsResult<T>> fetch) async {
    final wasRead = _read.containsKey(claimId);
    final before = _read[claimId];
    _read[claimId] = null;
    notifyListeners();
    final result = await fetch;
    if (result.success) {
      _read[claimId] = ++_clock;
    } else if (wasRead) {
      _read[claimId] = before;
    } else {
      _read.remove(claimId);
    }
    notifyListeners();
    return result;
  }

  /// Take it before asking the server for claims, then pass it to [refreshed].
  int checkpoint() => _clock;

  /// Fresh data for [claims] arrived, requested at [checkpoint].
  void refreshed(Iterable<Claim> claims, int checkpoint) {
    for (final claim in claims) {
      final confirmed = _read[claim.id];
      if (confirmed != null && confirmed <= checkpoint) _read.remove(claim.id);
    }
  }

  void clear() => _read.clear();
}
