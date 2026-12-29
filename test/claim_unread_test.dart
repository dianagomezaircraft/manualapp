import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim.dart';
import 'package:arts_claims_app/models/claim_message.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/claims/claims_list_screen.dart';
import 'package:arts_claims_app/services/claim_reads.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/services/message_outbox.dart';
import 'package:arts_claims_app/services/messages_repository.dart';

ClaimMessage msg(int n, {bool agent = true, bool read = false}) => ClaimMessage(
      id: 'm$n',
      authorId: agent ? 'agent' : 'u1',
      authorName: agent ? 'ARTS' : 'Carlos Mendoza',
      text: 'message $n',
      sentAt: DateTime(2026, 1, 1, 10, n),
      fromAgent: agent,
      readAt: read ? DateTime(2026, 1, 2) : null,
    );

class StubRepo implements MessagesRepository {
  StubRepo(this.messages, {this.answer});

  List<ClaimMessage> messages;

  /// What markRepliesRead returns; null = success.
  Future<MarkReadError?>? answer;
  final marked = <String>[];

  @override
  bool get canSend => false;

  @override
  Future<ClaimsResult<MessagePage>> fetch(String claimId,
          {String? cursor}) async =>
      ClaimsResult(success: true, data: MessagePage(messages));

  @override
  Future<ClaimsResult<ClaimMessage>> send(String claimId, ClaimMessage m) =>
      throw UnimplementedError();

  @override
  Future<MarkReadError?> markRepliesRead(String claimId, String upTo) {
    marked.add('$claimId/$upTo');
    return answer ?? Future.value();
  }
}

/// Lets the test-font overflow of the filter chips pass; see
/// claims_list_report_button_test.dart.
void ignoreOverflow() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('A RenderFlex overflowed')) return;
    previous?.call(details);
  };
  addTearDown(() => FlutterError.onError = previous);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'accessToken': 't',
      'userId': 'u1',
      'userRole': 'VIEWER',
      'user': jsonEncode({'airlineId': 'test-airline'}),
    });
    ClaimReads.instance.clear();
    MessageOutbox.instance.clear();
  });

  group('countUnread', () {
    test('3 agent replies (2 unread) + 1 own message -> 2', () {
      expect(
          countUnread(
              [msg(1, read: true), msg(2), msg(3), msg(4, agent: false)]),
          2);
    });

    test('empty, all read and only own messages -> 0', () {
      expect(countUnread([]), 0);
      expect(countUnread([msg(1, read: true), msg(2, read: true)]), 0);
      expect(countUnread([msg(1, agent: false), msg(2, agent: false)]), 0);
    });

    ClaimMessage parsed(Map<String, dynamic> extra) => ClaimMessage.fromJson({
          'id': 'a1',
          'body': 'hi',
          'createdAt': '2026-11-20T10:00:00Z',
          ...extra,
        }, currentUserId: 'u1');

    test('an unknown author does not count', () {
      expect(countUnread([parsed({'readAt': null})]), 0);
      expect(countUnread([parsed({'direction': 'system', 'readAt': null})]), 0);
    });

    test('from the API: inbound counts only if the server sends readAt', () {
      expect(countUnread([parsed({'direction': 'inbound', 'readAt': null})]), 1);
      expect(
          countUnread([
            parsed({'direction': 'inbound', 'readAt': '2026-11-21T10:00:00Z'})
          ]),
          0);
      expect(countUnread([parsed({'direction': 'inbound'})]), 0);
      expect(
          countUnread([parsed({'direction': 'outbound', 'readAt': null})]), 0);
    });
  });

  test('formatUnreadBadge', () {
    expect(formatUnreadBadge(0), isNull);
    expect(formatUnreadBadge(-1), isNull);
    expect(formatUnreadBadge(1), '1');
    expect(formatUnreadBadge(99), '99');
    expect(formatUnreadBadge(100), '99+');
    expect(formatUnreadBadge(120), '99+');
  });

  test('Claim.unreadCount comes from the server and defaults to 0', () {
    expect(Claim.fromJson({'id': 'c1'}).unreadCount, 0);
    expect(Claim.fromJson({'id': 'c1', 'unreadCount': 3}).unreadCount, 3);
    expect(Claim.fromJson({'id': 'c1', 'unreadCount': -1}).unreadCount, 0);
    expect(Claim.fromJson({'id': 'c1', 'unreadCount': '3'}).unreadCount, 0);
  });

  group('API markRepliesRead', () {
    Future<MarkReadError?> mark(MockClientHandler handler) =>
        http.runWithClient(
          () => ApiMessagesRepository(currentUserId: 'u1')
              .markRepliesRead('c1', 'm9'),
          () => MockClient(handler),
        );

    test('posts the last message id', () async {
      late http.Request sent;
      final error = await mark((r) async {
        sent = r;
        return http.Response('{"unreadCount":0}', 200);
      });
      expect(error, isNull);
      expect('${sent.method} ${sent.url.path}',
          'POST /api/claims/c1/messages/read');
      expect(jsonDecode(sent.body), {'upToMessageId': 'm9'});
    });

    test('403 and 404 -> forbidden', () async {
      for (final status in [403, 404]) {
        expect(await mark((_) async => http.Response('', status)),
            MarkReadError.forbidden);
      }
    });

    test('network failure and server error -> network, nothing thrown',
        () async {
      expect(await mark((_) async => throw http.ClientException('offline')),
          MarkReadError.network);
      expect(await mark((_) async => http.Response('', 500)),
          MarkReadError.network);
    });
  });

  group('My claims', () {
    late int serverUnread;

    http.Client api() => MockClient((request) async {
          final claim = {
            'id': 'c1',
            'number': 'IN-2026-0147',
            'type': 'incident',
            'unreadCount': serverUnread,
          };
          if (request.url.path.endsWith('/claims')) {
            return http.Response(jsonEncode({'data': [claim]}), 200);
          }
          return http.Response(jsonEncode({'data': claim}), 200);
        });

    Future<void> withApi(WidgetTester t, Future<void> Function() body) async {
      ignoreOverflow();
      await http.runWithClient(body, api);
    }

    Future<void> showList(WidgetTester t) async {
      await t.pumpWidget(const MaterialApp(home: ClaimsListScreen()));
      await t.pumpAndSettle();
    }

    testWidgets('badge with 2, none with 0, 99+ with 120', (t) async {
      final semantics = t.ensureSemantics();
      await withApi(t, () async {
        for (final (count, label) in [(2, '2'), (0, null), (120, '99+')]) {
          serverUnread = count;
          await t.pumpWidget(const SizedBox());
          await showList(t);
          expect(find.byType(Badge), label == null ? findsNothing : findsOneWidget);
          if (label != null) expect(find.text(label), findsOneWidget);
        }
        serverUnread = 2;
        await t.pumpWidget(const SizedBox());
        await showList(t);
        expect(find.bySemanticsLabel(RegExp('2 unread replies')),
            findsOneWidget);
      });
      semantics.dispose();
    });

    testWidgets('pull to refresh updates the number', (t) async {
      await withApi(t, () async {
        serverUnread = 1;
        await showList(t);
        serverUnread = 4;
        await t.fling(
            find.text('CLAIM TRACKING'), const Offset(0, 400), 1000);
        await t.pumpAndSettle();
        expect(find.text('4'), findsOneWidget);
      });
    });

    /// List -> conversation and back, as the user does it through the detail.
    Future<void> readConversation(WidgetTester t, StubRepo repo) async {
      final navigator = t.state<NavigatorState>(find.byType(Navigator));
      navigator.push(MaterialPageRoute(
        builder: (_) => ClaimMessagesScreen(
            claimId: 'c1', claimNumber: 'IN-2026-0147', repository: repo),
      ));
      await t.pumpAndSettle();
      navigator.pop();
      await t.pumpAndSettle();
    }

    testWidgets('after opening the conversation the list shows 0, even while '
        'the server has not answered', (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        final pending = Completer<MarkReadError?>();
        final repo = StubRepo([msg(1), msg(2)], answer: pending.future);
        await readConversation(t, repo);
        expect(repo.marked, ['c1/m2']);
        expect(find.byType(Badge), findsNothing);
        pending.complete(null);
      });
    });

    testWidgets('a failed mark leaves the list with the server number',
        (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        final pending = Completer<MarkReadError?>();
        await readConversation(
            t, StubRepo([msg(1), msg(2)], answer: pending.future));
        pending.complete(MarkReadError.network);
        await t.pumpAndSettle();
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Claim reference IN-2026-0147'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('a reply that arrives after marking shows on the next refresh',
        (t) async {
      await withApi(t, () async {
        serverUnread = 2;
        await showList(t);
        await readConversation(t, StubRepo([msg(1)]));
        serverUnread = 1;
        await t.fling(
            find.text('CLAIM TRACKING'), const Offset(0, 400), 1000);
        await t.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);
      });
    });
  });

  group('conversation', () {
    Future<void> open(WidgetTester t, StubRepo repo) async {
      await t.pumpWidget(MaterialApp(
        home: ClaimMessagesScreen(
            claimId: 'c1', claimNumber: 'IN-2026-0147', repository: repo),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('nothing unread: the server is not called', (t) async {
      final repo = StubRepo([msg(1, read: true), msg(2, agent: false)]);
      await open(t, repo);
      expect(repo.marked, isEmpty);
    });

    testWidgets('a reply arriving with the screen open is marked too',
        (t) async {
      final repo = StubRepo([msg(1)]);
      await open(t, repo);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(repo.marked, ['c1/m1']); // Same reply: not sent twice.

      repo.messages = [msg(1), msg(2)];
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(repo.marked, ['c1/m1', 'c1/m2']);
    });

    testWidgets('forbidden: leaves to My claims without a message', (t) async {
      ignoreOverflow();
      await http.runWithClient(() async {
        await t.pumpWidget(const MaterialApp(home: Text('home')));
        t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute(
              builder: (_) => ClaimMessagesScreen(
                  claimId: 'c1',
                  claimNumber: 'IN-2026-0147',
                  repository: StubRepo([msg(1)],
                      answer: Future.value(MarkReadError.forbidden))),
            ));
        await t.pumpAndSettle();
        expect(find.byType(ClaimMessagesScreen), findsNothing);
        expect(find.byType(ClaimsListScreen), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      }, () => MockClient((_) async => http.Response('{"data":[]}', 200)));
    });
  });
}
