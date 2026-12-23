enum MessageStatus { sending, sent, failed }

class ClaimMessage {
  const ClaimMessage({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    required this.sentAt,
    this.status = MessageStatus.sent,
  });

  /// Dedup key. For messages created in the app it is the local id and it
  /// must survive retries.
  /// TODO pendiente C2-E1b.1: how the server id maps to this local id.
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime sentAt;
  final MessageStatus status;

  ClaimMessage copyWith({MessageStatus? status}) => ClaimMessage(
        id: id,
        authorId: authorId,
        authorName: authorName,
        text: text,
        sentAt: sentAt,
        status: status ?? this.status,
      );
}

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
