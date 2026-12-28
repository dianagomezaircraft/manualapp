import 'package:flutter/foundation.dart';

import '../models/claim_message.dart';
import 'claims_service.dart';
import 'messages_repository.dart';

/// Drafts and messages written in the app, so they survive leaving the screen.
/// Keys are `userId/claimId`.
///
/// ponytail: memory only, lost when the app is closed. Persisting would put
/// claim text on the device; do it if ARTS asks.
class MessageOutbox extends ChangeNotifier {
  static final instance = MessageOutbox();

  final _drafts = <String, String>{};
  final _messages = <String, List<ClaimMessage>>{};
  final _sending = <String>{};

  String draft(String key) => _drafts[key] ?? '';
  void saveDraft(String key, String text) => _drafts[key] = text;
  List<ClaimMessage> messages(String key) => _messages[key] ?? const [];
  bool isSending(String key) => _sending.contains(key);

  /// Sends a new or failed message. One at a time per conversation: returns
  /// null, doing nothing, if another send is in flight.
  Future<ClaimsResult<ClaimMessage>?> send(MessagesRepository repo,
      String claimId, String key, ClaimMessage message) async {
    if (!_sending.add(key)) return null; // runs before the first await
    _put(key, message.copyWith(status: MessageStatus.sending));
    ClaimsResult<ClaimMessage> result;
    try {
      result = await repo.send(claimId, message);
    } catch (_) {
      result = const ClaimsResult(success: false);
    }
    _sending.remove(key);
    _put(
      key,
      result.success
          ? result.data ?? message.copyWith(status: MessageStatus.sent)
          : message.copyWith(status: MessageStatus.failed),
      replacing: message.id,
    );
    return result;
  }

  void _put(String key, ClaimMessage message, {String? replacing}) {
    _messages[key] = [
      for (final m in messages(key))
        if (m.id != message.id && m.id != replacing) m,
      message,
    ];
    notifyListeners();
  }

  @visibleForTesting
  void clear() {
    _drafts.clear();
    _messages.clear();
    _sending.clear();
  }
}
