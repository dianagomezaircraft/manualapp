import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/claim_message.dart';
import '../../services/auth_service.dart';
import '../../services/claim_reads.dart';
import '../../services/message_outbox.dart';
import '../../services/messages_repository.dart';
import '../../services/notification_permission_service.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claims_widgets.dart';
import '../../widgets/notification_permission.dart';
import '../login_screen.dart';
import 'claims_list_screen.dart';

// TODO ARTS: final wording of the connection error is pending.
const _connectionError = 'Connection error. Please try again.';
// TODO ARTS: final wording of the composer is pending.
const _sendError = "Couldn't send. Check your connection and try again.";

/// What the conversation shows. Only [_Data] keeps messages on screen.
sealed class _View {
  const _View();
}

class _Loading extends _View {
  const _Loading();
}

class _Empty extends _View {
  const _Empty();
}

class _Failed extends _View {
  const _Failed();
}

class _Data extends _View {
  const _Data(this.messages, this.cursor);

  final List<ClaimMessage> messages;

  /// Cursor of the next older page; null = no more.
  final String? cursor;
}

class ClaimMessagesScreen extends StatefulWidget {
  const ClaimMessagesScreen({
    super.key,
    required this.claimId,
    required this.claimNumber,
    this.repository,
    this.notifications,
  });

  final String claimId;
  final String claimNumber;

  /// Defaults to [createMessagesRepository].
  final MessagesRepository? repository;

  /// Defaults to [NotificationPermissionService.instance].
  final NotificationPermissionService? notifications;

  @override
  State<ClaimMessagesScreen> createState() => _ClaimMessagesScreenState();
}

class _ClaimMessagesScreenState extends State<ClaimMessagesScreen>
    with WidgetsBindingObserver {
  late final MessagesRepository _repo;
  final _outbox = MessageOutbox.instance;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String _userId = '';
  bool _ready = false;
  _View _view = const _Loading();
  Future<void>? _inFlight;
  String? _olderError;
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _outbox.addListener(_onOutbox);
    _start();
    // TODO pendiente C2-E6a.1: pass onGranted to register the phone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        askForNotificationsOnce(context, service: widget.notifications);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _outbox.removeListener(_onOutbox);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // While loading there is already a request on its way. Fetching marks the
    // messages as read, so a screen covered by another one must not do it.
    if (state == AppLifecycleState.resumed &&
        _view is! _Loading &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      _refresh();
    }
  }

  Future<void> _start() async {
    _userId = await AuthService().getUserId();
    if (!mounted) return;
    _repo = widget.repository ?? createMessagesRepository(_userId);
    _input.text = _outbox.draft(_key);
    setState(() => _ready = true);
    await _refresh();
  }

  String get _key => '$_userId/${widget.claimId}';

  void _onOutbox() => setState(() {});

  /// Fetched messages plus the ones written in the app. The server copy wins
  /// only once it says sent.
  List<ClaimMessage> get _messages {
    final view = _view;
    final server = view is _Data ? view.messages : const <ClaimMessage>[];
    final sent = {
      for (final m in server)
        if (m.status == MessageStatus.sent) m.id
    };
    return mergeMessages(server,
        _outbox.messages(_key).where((m) => !sent.contains(m.id)).toList());
  }

  void _reload() {
    setState(() => _view = const _Loading());
    _refresh();
  }

  /// Fetches the newest page. Callers share the request already in flight.
  Future<void> _refresh() =>
      _inFlight ??= _fetchLatest().whenComplete(() => _inFlight = null);

  Future<void> _fetchLatest() async {
    final result = await ClaimReads.instance
        .track(widget.claimId, _repo.fetch(widget.claimId));
    if (!mounted) return;
    if (result.needsLogin) {
      _goToLogin();
      return;
    }
    // Not the user's claim, or deleted: leave for My claims without a message.
    if ((result.statusCode == 403 || result.statusCode == 404) &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ClaimsListScreen()),
        (route) => route.isFirst,
      );
      return;
    }
    final view = _view;
    final page = result.data;
    if (!result.success || page == null) {
      // A failed refresh must not hide what is already on screen.
      if (view is! _Data) setState(() => _view = const _Failed());
      if (view is _Data || _outbox.messages(_key).isNotEmpty) {
        _notify(_connectionError);
      }
      return;
    }
    // More new messages than one page holds: keeping the old ones would leave a
    // hole in the middle, so start again from the newest page. The older ones
    // load again while scrolling.
    final gap = view is _Data &&
        page.nextCursor != null &&
        !page.messages.any((m) => view.messages.any((o) => o.id == m.id));
    setState(() {
      if (view is _Data && !gap) {
        // On a refresh the older-pages cursor stays where the user left it.
        _view =
            _Data(mergeMessages(view.messages, page.messages), view.cursor);
      } else {
        _olderError = null;
        _view = page.messages.isEmpty
            ? const _Empty()
            : _Data(mergeMessages([], page.messages), page.nextCursor);
      }
    });
  }

  Future<void> _loadOlder() async {
    final view = _view;
    if (view is! _Data || view.cursor == null || _loadingOlder) return;
    setState(() {
      _loadingOlder = true;
      _olderError = null;
    });
    final result = await _repo.fetch(widget.claimId, cursor: view.cursor);
    if (!mounted) return;
    if (result.needsLogin) {
      _goToLogin();
      return;
    }
    setState(() {
      _loadingOlder = false;
      final page = result.data;
      // Read again: a refresh may have added messages meanwhile, or started
      // over, and then this page no longer fits.
      final current = _view;
      if (current is! _Data || current.cursor != view.cursor) return;
      if (!result.success || page == null) {
        _olderError = _connectionError;
        return;
      }
      _view = _Data(
          mergeMessages(current.messages, page.messages), page.nextCursor);
    });
  }

  void _notify(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  void _send() {
    final text = _input.text.trim();
    if (validateMessage(text) != null || _outbox.isSending(_key)) return;
    // Cleared before any await: a second tap finds nothing to send, and the
    // text lives on in the bubble.
    _input.clear();
    _outbox.saveDraft(_key, '');
    _deliver(ClaimMessage(
      id: newMessageId(),
      authorId: _userId,
      authorName: 'You',
      text: text,
      sentAt: DateTime.now(),
      status: MessageStatus.sending,
    ));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Sends a new message or retries a failed one, keeping its id.
  Future<void> _deliver(ClaimMessage message) async {
    final result = await _outbox.send(_repo, widget.claimId, _key, message);
    if (!mounted || result == null || result.success) return;
    if (result.needsLogin) {
      _goToLogin();
    } else {
      _notify(_sendError);
    }
  }

  void _goToLogin() => Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      body: Column(
        children: [
          const ClaimsP2Header(selected: ClaimsP2Tab.mine, showBack: true),
          // Hidden with the keyboard open, so the composer fits small phones.
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Messages',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      color: ClaimsTheme.navy,
                    ),
                  ),
                ),
                Text(
                  widget.claimNumber,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: ClaimsTheme.gold,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _body()),
          if (_ready && _repo.canSend) _composer(),
        ],
      ),
      bottomNavigationBar: const AppBottomNavigation(
        selectedIndex: -1,
        showIndicator: true,
      ),
    );
  }

  Widget _body() {
    final view = _view;
    final messages = _messages;
    if (view is _Loading) {
      return const Center(
          child: CircularProgressIndicator(color: ClaimsTheme.navy));
    }
    return RefreshIndicator(
      color: ClaimsTheme.navy,
      onRefresh: _refresh,
      child: switch (view) {
        _ when messages.isNotEmpty => _list(
            messages, view is _Data ? view.cursor : null),
        _Failed() => _centered(_loadError(_connectionError, _reload)),
        _ => _centered(const Text(
            'No messages yet',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontFamily: 'Inter', fontSize: 14, color: ClaimsTheme.ink),
          )),
      },
    );
  }

  /// Centered, but still scrollable so it can be pulled to refresh.
  Widget _centered(Widget child) {
    return LayoutBuilder(
      builder: (_, box) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(padding: const EdgeInsets.all(24), child: child),
          ),
        ),
      ),
    );
  }

  Widget _composer() {
    final error = validateMessage(_input.text);
    final left = kMaxMessageLength - _input.text.trim().length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 3,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: ClaimsTheme.field('Write a message'),
                  style: const TextStyle(
                      fontFamily: 'Inter', fontSize: 14, color: ClaimsTheme.ink),
                  onChanged: (text) {
                    _outbox.saveDraft(_key, text);
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 112,
                child: NavyButton(
                  label: 'Send',
                  icon: null,
                  onPressed: error != null || _outbox.isSending(_key)
                      ? null
                      : _send,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$left characters left',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              color: left < 0 ? ClaimsTheme.error : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(List<ClaimMessage> messages, String? cursor) {
    final count = messages.length;
    // Reversed: opens at the newest message, and older pages are appended at
    // the far end, so the scroll position does not move. Pull to refresh is
    // therefore at the oldest end of a long conversation.
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: count + (cursor == null ? 0 : 1),
      itemBuilder: (_, i) {
        if (i < count) return _bubble(messages[count - 1 - i]);
        return _olderLoader();
      },
    );
  }

  /// Built only when the user gets near the top, which triggers the next page.
  Widget _olderLoader() {
    if (_olderError != null) return _loadError(_olderError!, _loadOlder);
    if (!_loadingOlder) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _olderError == null) _loadOlder();
      });
    }
    return const Padding(
      padding: EdgeInsets.all(12),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: ClaimsTheme.navy,
            semanticsLabel: 'Loading earlier messages',
          ),
        ),
      ),
    );
  }

  Widget _loadError(String text, VoidCallback onRetry) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontFamily: 'Inter', fontSize: 13, color: ClaimsTheme.ink),
        ),
        _retryButton(onRetry, 'Retry loading messages'),
      ],
    );
  }

  Widget _retryButton(VoidCallback? onPressed, String semantics) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: ClaimsTheme.navy,
        minimumSize: const Size(48, 48),
      ),
      child: Text('Retry', semanticsLabel: semantics),
    );
  }

  Widget _bubble(ClaimMessage m) {
    final mine = m.authorId == _userId;
    final failed = mine && m.status == MessageStatus.failed;
    final onBubble = mine ? Colors.white : ClaimsTheme.ink;
    final time =
        DateFormat('dd MMM yyyy, HH:mm').format(m.sentAt.toLocal());
    final status = switch (m.status) {
      MessageStatus.sending => 'Sending…',
      MessageStatus.sent => 'Sent',
      MessageStatus.failed => 'Not sent',
    };

    return Align(
      key: ValueKey(m.id),
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            MergeSemantics(
              child: Semantics(
                label: mine ? 'You' : 'Agent',
                child: Column(
                  crossAxisAlignment: mine
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    Container(
                      constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: mine ? ClaimsTheme.navy : Colors.white,
                        borderRadius:
                            BorderRadius.circular(ClaimsTheme.cardRadius),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!mine)
                            Text(
                              m.authorName,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: ClaimsTheme.gold,
                              ),
                            ),
                          // Plain Text on purpose: no HTML, Markdown or links.
                          Text(
                            m.text,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 14,
                              height: 1.35,
                              color: onBubble,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (failed) ...[
                          const Icon(Icons.error_outline,
                              size: 14, color: ClaimsTheme.error),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          mine ? '$time · $status' : time,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            color: failed ? ClaimsTheme.error : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (failed)
              _retryButton(
                  _outbox.isSending(_key)
                      ? null
                      : () => _deliver(m),
                  'Retry sending message'),
          ],
        ),
      ),
    );
  }
}
