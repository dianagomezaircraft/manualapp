import 'package:flutter/foundation.dart';

import '../models/claim.dart';
import 'claims_service.dart';
import 'messages_repository.dart';

/// Shows a claim as read as soon as its conversation is opened, without waiting
/// for the server. The server count rules again when the mark fails, or with
/// data requested after the mark was confirmed.
class ClaimReads extends ChangeNotifier {
  ClaimReads._();
  static final instance = ClaimReads._();

  /// Claim id -> moment the server confirmed; null while still waiting.
  final _read = <String, int?>{};
  int _clock = 0;

  int unread(Claim claim) =>
      _read.containsKey(claim.id) ? 0 : claim.unreadCount;

  Future<MarkReadError?> mark(MessagesRepository repository, String claimId,
      String upToMessageId) async {
    _read[claimId] = null;
    notifyListeners();
    final error = await repository.markRepliesRead(claimId, upToMessageId);
    if (error == null) {
      _read[claimId] = ++_clock;
    } else {
      _read.remove(claimId);
    }
    notifyListeners();
    return error;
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
