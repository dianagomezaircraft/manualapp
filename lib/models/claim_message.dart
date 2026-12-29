import 'dart:math';

enum MessageStatus { sending, sent, failed }

/// TODO ARTS: pending. Must match the limit the backend validates (C2-E3.1).
const kMaxMessageLength = 2000;

enum MessageError { empty, tooLong }

/// Null = can be sent. Counts what is actually sent: the trimmed text, in
/// UTF-16 units (an emoji counts 2 or more).
MessageError? validateMessage(String text) {
  final length = text.trim().length;
  if (length == 0) return MessageError.empty;
  return length > kMaxMessageLength ? MessageError.tooLong : null;
}

/// Random UUID v4: local id of a new message and its idempotency key.
String newMessageId() {
  final random = Random.secure();
  final b = List.generate(16, (_) => random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

class ClaimMessage {
  const ClaimMessage({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.sentAt,
    this.status = MessageStatus.sent,
    this.fromAgent = false,
    this.readAt,
    this.tracksRead = true,
  });

  /// Fields of the Swagger `ClaimMessage` schema. Throws on a missing or
  /// invalid id, body or createdAt.
  ///
  /// TODO confirm with backend: `outbound` is not documented; it is treated as
  /// the airline's side.
  factory ClaimMessage.fromJson(
    Map<String, dynamic> json, {
    required String currentUserId,
  }) {
    final mine = json['direction'] == 'outbound';
    return ClaimMessage(
      id: json['id'] as String,
      authorId:
          mine ? currentUserId : (json['senderEmail'] as String? ?? 'agent'),
      authorName: mine ? 'You' : 'ARTS',
      text: json['body'] as String,
      sentAt: DateTime.parse(json['createdAt'] as String),
      fromAgent: json['direction'] == 'inbound',
      // PROPOSED: `readAt` is not in the Swagger yet.
      readAt: DateTime.tryParse(json['readAt']?.toString() ?? ''),
      tracksRead: json.containsKey('readAt'),
    );
  }

  /// Dedup key. For messages created in the app it is the local id and it
  /// must survive retries.
  /// TODO pendiente C2-E1b.1: how the server id maps to this local id.
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime sentAt;
  final MessageStatus status;

  /// A reply from ARTS (`direction: inbound`).
  final bool fromAgent;

  /// PROPOSED: null = not read yet.
  final DateTime? readAt;

  /// False when the server sends no `readAt` at all: nothing can be told apart
  /// as unread, so the app does not try to mark anything.
  final bool tracksRead;

  ClaimMessage copyWith({MessageStatus? status}) => ClaimMessage(
        id: id,
        authorId: authorId,
        authorName: authorName,
        text: text,
        sentAt: sentAt,
        status: status ?? this.status,
        fromAgent: fromAgent,
        readAt: readAt,
        tracksRead: tracksRead,
      );
}

/// Agent replies not read yet. Own messages never count.
int countUnread(List<ClaimMessage> messages) => messages
    .where((m) => m.fromAgent && m.tracksRead && m.readAt == null)
    .length;

/// Text of the unread badge; null = no badge.
String? formatUnreadBadge(int n) => n <= 0
    ? null
    : n > 99
        ? '99+'
        : '$n';

/// Oldest first (ties by id), one entry per id. [incoming] wins over [current].
List<ClaimMessage> mergeMessages(
  List<ClaimMessage> current,
  List<ClaimMessage> incoming,
) {
  final byId = {for (final m in current) m.id: m};
  for (final m in incoming) {
    byId[m.id] = m;
  }
  return byId.values.toList()
    ..sort((a, b) {
      final byDate = a.sentAt.compareTo(b.sentAt);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
}
