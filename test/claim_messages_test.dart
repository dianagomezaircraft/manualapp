import 'package:flutter_test/flutter_test.dart';

import 'package:arts_claims_app/models/claim_message.dart';
import 'package:arts_claims_app/services/messages_repository.dart';

ClaimMessage msg(String id, int day, {String text = 'x'}) => ClaimMessage(
      id: id,
      authorId: 'u1',
      authorName: 'Carlos Mendoza',
      text: text,
      sentAt: DateTime(2026, 1, day),
    );

List<String> ids(List<ClaimMessage> list) => [for (final m in list) m.id];

void main() {
  test('orders 10, 15, 12 as 10, 12, 15', () {
    final sorted = mergeMessages([], [msg('a', 10), msg('b', 15), msg('c', 12)]);
    expect([for (final m in sorted) m.sentAt.day], [10, 12, 15]);
  });

  test('empty stays empty', () {
    expect(mergeMessages([], []), isEmpty);
  });

  test('equal dates are ordered by id, whatever the input order', () {
    expect(ids(mergeMessages([], [msg('b', 1), msg('a', 1)])), ['a', 'b']);
    expect(ids(mergeMessages([msg('a', 1)], [msg('b', 1)])), ['a', 'b']);
  });

  test('duplicates by id are removed and the incoming copy wins', () {
    final merged = mergeMessages(
        [msg('a', 1, text: 'old')], [msg('a', 1, text: 'new'), msg('a', 1, text: 'new')]);
    expect(merged.single.text, 'new');
  });

  test('merging an overlapping older page never duplicates', () {
    final current = [msg('c', 3), msg('d', 4)];
    final older = [msg('a', 1), msg('b', 2), msg('c', 3)];
    final merged = mergeMessages(current, older);
    expect(ids(merged), ['a', 'b', 'c', 'd']);
    expect(ids(mergeMessages(merged, older)), ['a', 'b', 'c', 'd']);
  });

  test('fake repository pages through the whole history without repeats', () async {
    final repo = FakeMessagesRepository(currentUserId: 'u1', delay: Duration.zero);
    var all = <ClaimMessage>[];
    String? cursor;
    var requests = 0;
    do {
      final page = (await repo.fetch('c1', cursor: cursor)).data!;
      all = mergeMessages(all, page.messages);
      cursor = page.nextCursor;
      requests++;
    } while (cursor != null);
    expect(requests, 3);
    expect(all.length, 45);
    expect(ids(all).toSet().length, 45);
  });
}
