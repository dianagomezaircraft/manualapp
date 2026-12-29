import '../models/claim_message.dart';
import 'claims_service.dart';

class MessagePage {
  const MessagePage(this.messages, {this.nextCursor});

  final List<ClaimMessage> messages;

  /// Pass it to [MessagesRepository.fetch] for older messages; null = no more.
  final String? nextCursor;
}

/// Screens only depend on this interface.
abstract class MessagesRepository {
  /// Newest page when [cursor] is null. Fetching marks the conversation as read.
  Future<ClaimsResult<MessagePage>> fetch(String claimId, {String? cursor});

  /// False hides the composer.
  bool get canSend;

  /// Sends a new or failed message. [ClaimMessage.id] is the idempotency key:
  /// sending the same id twice must store a single message.
  Future<ClaimsResult<ClaimMessage>> send(String claimId, ClaimMessage message);
}

/// Sample data instead of the API, only when asked for:
/// `--dart-define=FAKE_MESSAGES=many` (also `one`, `empty` or `offline`, where
/// the first send of each screen fails).
const _fakeMessages = String.fromEnvironment('FAKE_MESSAGES');

MessagesRepository createMessagesRepository(String currentUserId) =>
    _fakeMessages.isEmpty
        ? ApiMessagesRepository(currentUserId: currentUserId)
        : FakeMessagesRepository(
            currentUserId: currentUserId, scenario: _fakeMessages);

class ApiMessagesRepository implements MessagesRepository {
  ApiMessagesRepository({required this.currentUserId});

  final String currentUserId;

  @override
  Future<ClaimsResult<MessagePage>> fetch(String claimId,
      {String? cursor}) async {
    final result =
        await ClaimsService.instance.messages(claimId, before: cursor);
    final body = result.data;
    if (body == null) {
      return ClaimsResult(
          success: false,
          error: result.error,
          needsLogin: result.needsLogin,
          statusCode: result.statusCode);
    }
    try {
      return ClaimsResult(
        success: true,
        data: MessagePage(
          [
            for (final entry in body['data'] as List)
              ClaimMessage.fromJson(entry as Map<String, dynamic>,
                  currentUserId: currentUserId),
          ],
          nextCursor:
              body['hasMore'] == true ? body['nextCursor'] as String? : null,
        ),
      );
    } catch (_) {
      return const ClaimsResult(
          success: false, error: 'Could not load messages.');
    }
  }

  /// TODO pendiente C2-E3.1: the API has no way to send yet.
  @override
  bool get canSend => false;

  @override
  Future<ClaimsResult<ClaimMessage>> send(
          String claimId, ClaimMessage message) async =>
      const ClaimsResult(success: false, error: 'Sending is not available.');
}

/// In-memory sample data (fictitious). Every claim shows the same conversation.
class FakeMessagesRepository implements MessagesRepository {
  FakeMessagesRepository({
    required String currentUserId,
    String scenario = 'many',
    this.delay = const Duration(milliseconds: 600),
  })  : _failNextSend = scenario == 'offline',
        _messages = switch (scenario) {
          'empty' => [],
          'one' => [_sample(currentUserId).last],
          _ => _sample(currentUserId),
        };

  static const pageSize = 20;

  final Duration delay;
  final List<ClaimMessage> _messages;
  bool _failNextSend;

  @override
  bool get canSend => true;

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
  Future<ClaimsResult<ClaimMessage>> send(
      String claimId, ClaimMessage message) async {
    await Future<void>.delayed(delay);
    if (_failNextSend) {
      _failNextSend = false;
      return const ClaimsResult(success: false, error: 'Simulated failure');
    }
    final sent = message.copyWith(status: MessageStatus.sent);
    final i = _messages.indexWhere((m) => m.id == message.id);
    if (i >= 0) {
      _messages[i] = sent;
    } else {
      _messages.add(sent);
    }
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
        fromAgent: !mine,
        readAt: mine ? null : at,
      );
    }

    final start = DateTime(2026, 11, 2, 9);
    final last = DateTime(2026, 11, 20, 10);
    return [
      // Older history, so there is something to page through.
      for (var i = 0; i < 56; i++)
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
