import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim_message.dart';
import 'package:arts_claims_app/services/claims_service.dart';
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
    expect(requests, 4);
    expect(all.length, 61);
    expect(ids(all).toSet().length, 61);
    expect(all.where((m) => m.status == MessageStatus.failed).length, 1);
  });

  test('fake repository has empty and single-message scenarios', () async {
    Future<int> count(String scenario) async => (await FakeMessagesRepository(
                currentUserId: 'u1', scenario: scenario, delay: Duration.zero)
            .fetch('c1'))
        .data!
        .messages
        .length;
    expect(await count('empty'), 0);
    expect(await count('one'), 1);
  });

  test('reads the Swagger fields; inbound is the agent, outbound is mine', () {
    Map<String, dynamic> json(String direction) => {
          'id': 'a1',
          'direction': direction,
          'senderEmail': 'agent@example.com',
          'body': '<b>hi</b>',
          'createdAt': '2026-11-20T10:00:00.000Z',
        };
    final agent = ClaimMessage.fromJson(json('inbound'), currentUserId: 'u1');
    expect(agent.authorId, 'agent@example.com');
    expect(agent.authorName, 'ARTS');
    expect(agent.text, '<b>hi</b>');
    expect(agent.sentAt, DateTime.utc(2026, 11, 20, 10));
    expect(
        ClaimMessage.fromJson(json('outbound'), currentUserId: 'u1').authorId,
        'u1');
  });

  group('API repository', () {
    setUp(() => SharedPreferences.setMockInitialValues({'accessToken': 't'}));

    Future<(ClaimsResult<MessagePage>, List<String>)> fetch(Object body,
        {int status = 200, String? cursor}) async {
      final calls = <String>[];
      final result = await http.runWithClient(
        () => ApiMessagesRepository(currentUserId: 'u1')
            .fetch('c1', cursor: cursor),
        () => MockClient((r) async {
          calls.add('${r.method} ${r.url.path}?${r.url.query}');
          return http.Response(jsonEncode(body), status);
        }),
      );
      return (result, calls);
    }

    Map<String, dynamic> entry(String id, int day) => {
          'id': id,
          'direction': 'inbound',
          'body': 'hello',
          'createdAt': '2026-11-${day}T10:00:00Z',
        };

    test('asks for 20, then for the ones before the cursor', () async {
      final body = {
        'success': true,
        'data': [entry('b', 21), entry('a', 20)], // newest first
        'hasMore': true,
        'nextCursor': 'cur1',
      };
      final (first, firstCalls) = await fetch(body);
      expect(firstCalls, ['GET /api/claims/c1/messages?limit=20']);
      expect(first.data!.nextCursor, 'cur1');
      expect(ids(mergeMessages([], first.data!.messages)), ['a', 'b']);

      final (_, olderCalls) = await fetch(body, cursor: 'cur1');
      expect(olderCalls, ['GET /api/claims/c1/messages?limit=20&before=cur1']);
    });

    test('hasMore false ends the history, even with a cursor', () async {
      final (result, _) = await fetch({
        'success': true,
        'data': [entry('a', 20)],
        'hasMore': false,
        'nextCursor': 'cur1',
      });
      expect(result.data!.nextCursor, isNull);
    });

    test('empty conversation', () async {
      final (result, _) = await fetch(
          {'success': true, 'data': [], 'hasMore': false, 'nextCursor': null});
      expect(result.success, isTrue);
      expect(result.data!.messages, isEmpty);
      expect(result.data!.nextCursor, isNull);
    });

    test('only reads', () async {
      final (result, calls) = await fetch({
        'success': true,
        'data': [
          {
            'id': 'a1',
            'direction': 'inbound',
            'body': 'hello',
            'createdAt': '2026-11-20T10:00:00Z',
          }
        ],
      });
      expect(calls, ['GET /api/claims/c1/messages?limit=20']);
      expect(result.data!.messages.single.text, 'hello');
      expect(result.data!.nextCursor, isNull);
    });

    test('an unexpected response is an error, not an empty conversation',
        () async {
      for (final body in [
        {'success': true},
        {'success': true, 'data': [{'id': 'a1'}]},
      ]) {
        final (result, _) = await fetch(body);
        expect(result.success, isFalse);
      }
    });
  });

  test('validateMessage: empty, blank, valid, at the limit and past it', () {
    expect(validateMessage(''), MessageError.empty);
    expect(validateMessage('   \n\t '), MessageError.empty);
    expect(validateMessage('Hola'), isNull);
    expect(validateMessage('a' * kMaxMessageLength), isNull);
    expect(validateMessage(' ${'a' * kMaxMessageLength} '), isNull);
    expect(validateMessage('a' * (kMaxMessageLength + 1)), MessageError.tooLong);
  });

  test('newMessageId: UUID v4, different every time', () {
    final ids = {for (var i = 0; i < 100; i++) newMessageId()};
    expect(ids.length, 100);
    expect(
        ids.first,
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-'
            r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });

  test('fake repository: the same id is stored once; offline fails first',
      () async {
    final repo = FakeMessagesRepository(
        currentUserId: 'u1', scenario: 'offline', delay: Duration.zero);
    final m = ClaimMessage(
        id: newMessageId(),
        authorId: 'u1',
        authorName: 'You',
        text: 'Hola',
        sentAt: DateTime(2027));
    expect((await repo.send('c1', m)).success, isFalse);
    expect((await repo.send('c1', m)).success, isTrue);
    expect((await repo.send('c1', m)).success, isTrue);
    final page = (await repo.fetch('c1')).data!;
    expect(page.messages.where((x) => x.id == m.id).length, 1);
  });
}
