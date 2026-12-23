import '../models/claim_message.dart';
import 'claims_service.dart';

class MessagePage {
  const MessagePage(this.messages, {this.nextCursor});

  final List<ClaimMessage> messages;

  /// Pass it to [MessagesRepository.fetch] for older messages; null = no more.
  final String? nextCursor;
}

/// TODO pendiente C2-E1b.1: the real implementation (endpoint, payload,
/// cursor format, errors). Screens only depend on this interface.
abstract class MessagesRepository {
  /// Newest page when [cursor] is null.
  Future<ClaimsResult<MessagePage>> fetch(String claimId, {String? cursor});

  /// Sends a failed message again, keeping its id.
  Future<ClaimsResult<ClaimMessage>> retry(String claimId, ClaimMessage message);
}

/// In-memory sample data (fictitious). Every claim shows the same conversation.
/// TODO pendiente C2-E1b.1: replace with the real repository.
class FakeMessagesRepository implements MessagesRepository {
  FakeMessagesRepository({
    required String currentUserId,
    this.delay = const Duration(milliseconds: 600),
  }) : _messages = _sample(currentUserId);

  static const pageSize = 20;

  final Duration delay;
  final List<ClaimMessage> _messages;

  @override
  Future<ClaimsResult<MessagePage>> fetch(String claimId,
      {String? cursor}) async {
    await Future<void>.delayed(delay);
    final end = cursor == null ? _messages.length : int.parse(cursor);
    final start = end > pageSize ? end - pageSize : 0;
    return ClaimsResult(
      success: true,
      data: MessagePage(
        _messages.sublist(start, end),
        nextCursor: start == 0 ? null : '$start',
      ),
    );
  }

  @override
  Future<ClaimsResult<ClaimMessage>> retry(
      String claimId, ClaimMessage message) async {
    await Future<void>.delayed(delay);
    final sent = message.copyWith(status: MessageStatus.sent);
    final i = _messages.indexWhere((m) => m.id == message.id);
    if (i >= 0) _messages[i] = sent;
    return ClaimsResult(success: true, data: sent);
  }

  static List<ClaimMessage> _sample(String me) {
    var n = 0;
    ClaimMessage add(bool mine, String text, DateTime at,
        [MessageStatus status = MessageStatus.sent]) {
      n++;
      return ClaimMessage(
        id: 'sample-${n.toString().padLeft(3, '0')}',
        authorId: mine ? me : 'arts-agent',
        authorName: mine ? 'Carlos Mendoza' : 'ARTS',
        text: text,
        sentAt: at,
        status: status,
      );
    }

    final start = DateTime(2026, 11, 2, 9);
    final last = DateTime(2026, 11, 20, 10);
    return [
      // Older history, so there is something to page through.
      for (var i = 0; i < 40; i++)
        add(
          i.isEven,
          i.isEven
              ? 'Update ${i ~/ 2 + 1} on IN-2026-0147 (American Airlines, N723AV).'
              : 'Received, thank you. Update ${i ~/ 2 + 1} is on file.',
          start.add(Duration(hours: i * 7)),
        ),
      add(true, 'Hello, any news on claim IN-2026-0147 for aircraft N723AV?', last),
      add(false, 'Hi Carlos, the surveyor report arrived. We are reviewing it.',
          last.add(const Duration(minutes: 12))),
      add(true, 'Great. Do you need anything else from American Airlines (AA)?',
          last.add(const Duration(minutes: 15))),
      add(false, 'Sample of unsafe text: <b>bold</b> <script>alert(1)</script> http://x.y/z',
          last.add(const Duration(minutes: 30))),
      add(true, 'I will send the maintenance log today.',
          last.add(const Duration(minutes: 40)), MessageStatus.failed),
    ];
  }
}
