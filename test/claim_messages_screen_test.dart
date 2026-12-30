import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arts_claims_app/models/claim_message.dart';
import 'package:arts_claims_app/screens/claims/claim_messages_screen.dart';
import 'package:arts_claims_app/screens/login_screen.dart';
import 'package:arts_claims_app/services/claims_service.dart';
import 'package:arts_claims_app/services/message_outbox.dart';
import 'package:arts_claims_app/services/messages_repository.dart';

ClaimMessage msg(int n,
        {bool mine = false,
        String? text,
        MessageStatus status = MessageStatus.sent}) =>
    ClaimMessage(
      id: 'm${n.toString().padLeft(3, '0')}',
      authorId: mine ? 'u1' : 'agent',
      authorName: mine ? 'Carlos Mendoza' : 'ARTS',
      text: text ?? 'message $n',
      sentAt: DateTime(2026, 1, 1, 10, n),
      status: status,
    );

ClaimsResult<MessagePage> ok(List<ClaimMessage> list, {String? next}) =>
    ClaimsResult(success: true, data: MessagePage(list, nextCursor: next));

class StubRepo implements MessagesRepository {
  StubRepo(this.pages, {this.canSend = false});

  @override
  final bool canSend;

  /// Returned one per fetch, in order. A Future keeps that fetch pending.
  final List<FutureOr<ClaimsResult<MessagePage>>> pages;
  final cursors = <String?>[];
  final retried = <String>[];
  final sentTexts = <String>[];
  Completer<ClaimsResult<ClaimMessage>> reply = Completer();

  @override
  Future<ClaimsResult<MessagePage>> fetch(String claimId,
      {String? cursor}) async {
    cursors.add(cursor);
    return pages.removeAt(0);
  }

  @override
  Future<ClaimsResult<ClaimMessage>> send(
      String claimId, ClaimMessage message) {
    retried.add(message.id);
    sentTexts.add(message.text);
    return reply.future;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'userId': 'u1',
      // Already asked, so the explanation does not cover the conversation.
      'notification_permission_answered': true,
    });
    MessageOutbox.instance.clear();
  });

  Future<StubRepo> open(WidgetTester t, StubRepo repo) async {
    await t.pumpWidget(MaterialApp(
      home: ClaimMessagesScreen(
          claimId: 'c1', claimNumber: 'IN-2026-0147', repository: repo),
    ));
    await t.pumpAndSettle();
    return repo;
  }

  double centerX(WidgetTester t, String text) =>
      t.getCenter(find.text(text)).dx;

  const connectionError = 'Connection error. Please try again.';
  const offline = ClaimsResult<MessagePage>(
      success: false, error: 'Network error: SocketException');

  Future<void> pull(WidgetTester t, Finder on) async {
    await t.fling(on, const Offset(0, 400), 1000);
    await t.pumpAndSettle();
  }

  Future<void> resume(WidgetTester t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
  }

  testWidgets('loading: indicator while the first fetch is pending', (t) async {
    final pending = Completer<ClaimsResult<MessagePage>>();
    await t.pumpWidget(MaterialApp(
      home: ClaimMessagesScreen(
          claimId: 'c1',
          claimNumber: 'IN-2026-0147',
          repository: StubRepo([pending.future])),
    ));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('No messages yet'), findsNothing);

    pending.complete(ok([]));
    await t.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('empty conversation, and pulling down asks again', (t) async {
    final repo = await open(t, StubRepo([ok([]), ok([msg(1)])]));
    expect(find.text('No messages yet'), findsOneWidget);

    await pull(t, find.text('No messages yet'));
    expect(repo.cursors.length, 2);
    expect(find.text('message 1'), findsOneWidget);
  });

  testWidgets('connection error: generic text, Retry asks again', (t) async {
    final repo = await open(t, StubRepo([offline, ok([msg(1)])]));
    expect(find.text(connectionError), findsOneWidget);
    expect(find.textContaining('SocketException'), findsNothing);

    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(repo.cursors.length, 2);
    expect(find.text('message 1'), findsOneWidget);
    expect(find.text(connectionError), findsNothing);
  });

  testWidgets('pull down and app resume add new messages without duplicates',
      (t) async {
    final repo = await open(
      t,
      StubRepo([
        ok([msg(1), msg(2)]),
        ok([msg(1), msg(2), msg(3)]),
        ok([msg(2), msg(3), msg(4)]),
      ]),
    );

    await pull(t, find.text('message 1'));
    expect(repo.cursors.length, 2);

    await resume(t);
    expect(repo.cursors.length, 3);
    for (var n = 1; n <= 4; n++) {
      expect(find.text('message $n'), findsOneWidget);
    }
  });

  testWidgets('refresh: list stays visible, one request at a time', (t) async {
    final pending = Completer<ClaimsResult<MessagePage>>();
    final repo = await open(t, StubRepo([ok([msg(1)]), pending.future]));

    await resume(t);
    await resume(t);
    expect(repo.cursors.length, 2);
    expect(find.text('message 1'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    pending.complete(offline);
    await t.pumpAndSettle();
    expect(find.text('message 1'), findsOneWidget);
    expect(find.text(connectionError), findsOneWidget); // SnackBar
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('expired session goes to login', (t) async {
    await open(
      t,
      StubRepo([const ClaimsResult(success: false, needsLogin: true)]),
    );
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('one message of mine is on the right, with time and status',
      (t) async {
    await open(t, StubRepo([ok([msg(1, mine: true)])]));
    expect(centerX(t, 'message 1'), greaterThan(400));
    expect(find.text('01 Jan 2026, 10:01 · Sent'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('several: agent left, mine right, oldest on top', (t) async {
    await open(t, StubRepo([ok([msg(3), msg(1), msg(2, mine: true)])]));
    expect(centerX(t, 'message 1'), lessThan(400));
    expect(centerX(t, 'message 2'), greaterThan(400));
    final ys = [
      for (final n in [1, 2, 3]) t.getCenter(find.text('message $n')).dy
    ];
    expect(ys, [...ys]..sort());
  });

  testWidgets('failed message can be retried without duplicating', (t) async {
    final failed = msg(1, mine: true, status: MessageStatus.failed);
    final repo = await open(t, StubRepo([ok([failed])], canSend: true));
    expect(find.textContaining('Not sent'), findsOneWidget);
    expect(t.getSize(find.byType(TextButton)).height, greaterThanOrEqualTo(48));

    await t.tap(find.text('Retry'));
    await t.pump();
    expect(find.textContaining('Sending…'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    repo.reply.complete(const ClaimsResult(success: false));
    await t.pumpAndSettle();
    expect(find.textContaining('Not sent'), findsOneWidget);

    repo.reply = Completer();
    await t.tap(find.text('Retry'));
    repo.reply.complete(ClaimsResult(
        success: true, data: failed.copyWith(status: MessageStatus.sent)));
    await t.pumpAndSettle();
    expect(find.text('message 1'), findsOneWidget);
    expect(find.textContaining('· Sent'), findsOneWidget);
    expect(repo.retried, ['m001', 'm001']);
  });

  testWidgets('scripts and links are shown literally and are not tappable',
      (t) async {
    // The 'а' in the host is Cyrillic on purpose (look-alike link).
    const raw = '<script>alert(1)</script> http://r\u0430re.link';
    await open(t, StubRepo([ok([msg(1, text: raw)])]));
    expect(find.text(raw), findsOneWidget);
    final rich = t.widget<RichText>(
        find.descendant(of: find.text(raw), matching: find.byType(RichText)));
    var tappable = false;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.recognizer != null) tappable = true;
      return true;
    });
    expect(tappable, isFalse);
  });

  testWidgets('older page: error, retry, no duplicates, scroll stays put',
      (t) async {
    final latest = [for (var n = 21; n <= 40; n++) msg(n)];
    // Overlaps the newest page by one message (21).
    final older = [for (var n = 1; n <= 21; n++) msg(n)];
    final repo = await open(
      t,
      StubRepo([
        ok(latest, next: 'p2'),
        const ClaimsResult(success: false, error: 'Network error: boom'),
        ok(older),
      ]),
    );
    expect(find.text('message 40'), findsOneWidget); // opens at the newest
    expect(repo.cursors, [null]);

    final list = find.byType(Scrollable).last;
    await t.scrollUntilVisible(find.text(connectionError), 200,
        scrollable: list);
    await t.pumpAndSettle();
    expect(repo.cursors, [null, 'p2']); // no automatic retry

    final before = t.getTopLeft(find.text('message 22'));
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('message 22')), before);
    expect(find.text('message 21'), findsOneWidget);

    await t.scrollUntilVisible(find.text('message 1'), 200, scrollable: list);
    await t.pumpAndSettle();
    expect(repo.cursors, [null, 'p2', 'p2']); // end of history: no more calls
  });

  testWidgets('first load shows one page; scrolling up asks for the older one',
      (t) async {
    final pending = Completer<ClaimsResult<MessagePage>>();
    final repo = StubRepo([
      ok([for (var n = 40; n >= 21; n--) msg(n)], next: 'p2'),
      pending.future,
    ]);
    await open(t, repo);
    expect(repo.cursors, [null]); // the older page is not asked for yet
    expect(find.text('message 40'), findsOneWidget);

    final list = find.byType(Scrollable).last;
    await t.drag(list, const Offset(0, 3000));
    await t.pump();
    await t.pump(); // the small indicator stays while the page is pending
    expect(repo.cursors, [null, 'p2']);
    expect(find.bySemanticsLabel('Loading earlier messages'), findsOneWidget);

    pending.complete(ok([for (var n = 20; n >= 1; n--) msg(n)]));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('message 1'), 200, scrollable: list);
    expect(find.bySemanticsLabel('Loading earlier messages'), findsNothing);
    expect(repo.cursors, [null, 'p2']);
  });

  testWidgets('more than a page of new replies leaves no gap', (t) async {
    final repo = await open(
      t,
      StubRepo([
        ok([msg(1)]),
        ok([msg(30)], next: 'c30'), // nothing in common with 1
        ok([msg(29), msg(1)]),
      ]),
    );
    await resume(t);
    expect(repo.cursors, [null, null, 'c30']);
    for (final n in [1, 29, 30]) {
      expect(find.text('message $n'), findsOneWidget);
    }
  });

  group('composer', () {
    final send = find.widgetWithText(ElevatedButton, 'Send');
    const sendError = "Couldn't send. Check your connection and try again.";
    const done = ClaimsResult<ClaimMessage>(success: true);
    const fail = ClaimsResult<ClaimMessage>(success: false);

    bool enabled(WidgetTester t) =>
        t.widget<ElevatedButton>(send).onPressed != null;

    StubRepo sender(List<FutureOr<ClaimsResult<MessagePage>>> pages) =>
        StubRepo(pages, canSend: true);

    Future<void> write(WidgetTester t, String text) async {
      await t.enterText(find.byType(TextField), text);
      await t.pump();
    }

    String typed(WidgetTester t) =>
        t.widget<TextField>(find.byType(TextField)).controller!.text;

    Finder bubble(String text) =>
        find.descendant(of: find.byType(ListView), matching: find.text(text));

    testWidgets('no composer while the repository cannot send', (t) async {
      await open(t, StubRepo([ok([])]));
      expect(find.byType(TextField), findsNothing);
      expect(send, findsNothing);
    });

    testWidgets('valid text: sending, then sent', (t) async {
      final repo = await open(t, sender([ok([])]));
      await write(t, '  Hello  ');
      await t.tap(send);
      await t.pump();
      expect(bubble('Hello'), findsOneWidget);
      expect(find.textContaining('Sending…'), findsOneWidget);
      expect(typed(t), isEmpty);

      repo.reply.complete(done);
      await t.pumpAndSettle();
      expect(find.textContaining('· Sent'), findsOneWidget);
      expect(repo.sentTexts, ['Hello']);
    });

    testWidgets('double tap creates one message; button off while sending',
        (t) async {
      final repo = await open(t, sender([ok([])]));
      await write(t, 'Hello');
      await t.tap(send);
      await t.tap(send); // no frame in between
      await t.pump();
      await write(t, 'Another');
      expect(enabled(t), isFalse);
      await t.tap(send);
      expect(repo.sentTexts, ['Hello']);
      expect(bubble('Hello'), findsOneWidget);

      repo.reply.complete(done);
      await t.pumpAndSettle();
      expect(enabled(t), isTrue);
    });

    testWidgets('empty or blank text is not sent; counter', (t) async {
      final repo = await open(t, sender([ok([])]));
      expect(find.text('2000 characters left'), findsOneWidget);
      for (final text in ['', '   \n ']) {
        await write(t, text);
        expect(enabled(t), isFalse);
        await t.tap(send);
      }
      await write(t, 'Hello');
      expect(find.text('1995 characters left'), findsOneWidget);
      await write(t, 'a' * 2001);
      expect(find.text('-1 characters left'), findsOneWidget);
      expect(enabled(t), isFalse);
      expect(repo.sentTexts, isEmpty);
    });

    testWidgets('network error: warns, keeps the text, retries with same id',
        (t) async {
      final repo = await open(t, sender([ok([])]));
      await write(t, 'Hello');
      await t.tap(send);
      repo.reply.complete(fail);
      await t.pumpAndSettle();
      expect(find.text(sendError), findsOneWidget);
      expect(bubble('Hello'), findsOneWidget);
      expect(find.textContaining('Not sent'), findsOneWidget);

      repo.reply = Completer();
      await t.tap(find.text('Retry'));
      repo.reply.complete(done);
      await t.pumpAndSettle();
      expect(bubble('Hello'), findsOneWidget);
      expect(find.textContaining('· Sent'), findsOneWidget);
      expect(repo.retried.length, 2);
      expect(repo.retried.toSet().length, 1);
    });

    testWidgets('a thrown error does not leave the message sending', (t) async {
      final repo = await open(t, sender([ok([])]));
      await write(t, 'Hello');
      await t.tap(send);
      repo.reply.completeError(Exception('boom'));
      await t.pumpAndSettle();
      expect(find.textContaining('Not sent'), findsOneWidget);
    });

    testWidgets('draft and failed message survive leaving the screen',
        (t) async {
      final repo = await open(t, sender([ok([])]));
      await write(t, 'Hello');
      await t.tap(send);
      await t.pump();
      await write(t, 'half written');
      await t.pumpWidget(const SizedBox()); // leave while sending
      repo.reply.complete(fail);
      await t.pumpAndSettle();

      await open(t, sender([ok([])]));
      expect(typed(t), 'half written');
      expect(bubble('Hello'), findsOneWidget);
      expect(find.textContaining('Not sent'), findsOneWidget);
    });

    testWidgets('server copy of a "failed" message replaces it', (t) async {
      final repo = await open(t, sender([ok([])]));
      await write(t, 'Hello');
      await t.tap(send);
      repo.reply.complete(fail); // saved, but the reply was lost
      await t.pumpAndSettle();
      final id = repo.retried.single;

      await t.pumpWidget(const SizedBox());
      await open(
        t,
        sender([
          ok([
            ClaimMessage(
                id: id,
                authorId: 'u1',
                authorName: 'You',
                text: 'Hello',
                sentAt: DateTime.now())
          ])
        ]),
      );
      expect(bubble('Hello'), findsOneWidget);
      expect(find.textContaining('Not sent'), findsNothing);
    });

    testWidgets('fits a small phone with the keyboard open', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(t.view.reset);
      await open(t, sender([ok([msg(1)])]));
      await write(t, 'one\ntwo\nthree\nfour');
      expect(t.takeException(), isNull);
    });
  });
}
