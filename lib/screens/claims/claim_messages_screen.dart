import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/claim_message.dart';
import '../../services/auth_service.dart';
import '../../services/messages_repository.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claims_widgets.dart';
import '../login_screen.dart';

// TODO ARTS: final wording of the connection error is pending.
const _connectionError = 'Connection error. Please try again.';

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
  });

  final String claimId;
  final String claimNumber;

  /// Defaults to [createMessagesRepository].
  final MessagesRepository? repository;

  @override
  State<ClaimMessagesScreen> createState() => _ClaimMessagesScreenState();
}

class _ClaimMessagesScreenState extends State<ClaimMessagesScreen>
    with WidgetsBindingObserver {
  late final MessagesRepository _repo;
  String _userId = '';
  _View _view = const _Loading();
  Future<void>? _inFlight;
  String? _olderError;
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // While loading there is already a request on its way.
    if (state == AppLifecycleState.resumed && _view is! _Loading) _refresh();
  }

  Future<void> _start() async {
    _userId = await AuthService().getUserId();
    if (!mounted) return;
    _repo = widget.repository ?? createMessagesRepository(_userId);
    await _refresh();
  }

  void _reload() {
    setState(() => _view = const _Loading());
    _refresh();
  }

  /// Fetches the newest page. Callers share the request already in flight.
  Future<void> _refresh() =>
      _inFlight ??= _fetchLatest().whenComplete(() => _inFlight = null);

  Future<void> _fetchLatest() async {
    final result = await _repo.fetch(widget.claimId);
    if (!mounted) return;
    if (result.needsLogin) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
      return;
    }
    final view = _view;
    final page = result.data;
    if (!result.success || page == null) {
      // A failed refresh must not hide what is already on screen.
      if (view is _Data) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(_connectionError)));
      } else {
        setState(() => _view = const _Failed());
      }
      return;
    }
    setState(() {
      // On a refresh the older-pages cursor stays where the user left it.
      _view = view is _Data
          ? _Data(mergeMessages(view.messages, page.messages), view.cursor)
          : page.messages.isEmpty
              ? const _Empty()
              : _Data(mergeMessages([], page.messages), page.nextCursor);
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
    setState(() {
      _loadingOlder = false;
      final page = result.data;
      // Read again: a refresh may have added messages meanwhile.
      final current = _view as _Data;
      if (!result.success || page == null) {
        _olderError = result.error ?? 'Could not load earlier messages.';
        return;
      }
      _view = _Data(
          mergeMessages(current.messages, page.messages), page.nextCursor);
    });
  }

  Future<void> _retry(ClaimMessage message) async {
    void put(ClaimMessage m) {
      final view = _view as _Data;
      setState(() =>
          _view = _Data(mergeMessages(view.messages, [m]), view.cursor));
    }

    put(message.copyWith(status: MessageStatus.sending));
    final result = await _repo.retry(widget.claimId, message);
    if (!mounted) return;
    final sent = result.data;
    put(result.success && sent != null
        ? sent
        : message.copyWith(status: MessageStatus.failed));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      body: Column(
        children: [
          const ClaimsP2Header(selected: ClaimsP2Tab.mine, showBack: true),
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
    if (view is _Loading) {
      return const Center(
          child: CircularProgressIndicator(color: ClaimsTheme.navy));
    }
    return RefreshIndicator(
      color: ClaimsTheme.navy,
      onRefresh: _refresh,
      child: switch (view) {
        _Data() => _list(view),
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

  Widget _list(_Data view) {
    final count = view.messages.length;
    // Reversed: opens at the newest message, and older pages are appended at
    // the far end, so the scroll position does not move. Pull to refresh is
    // therefore at the oldest end of a long conversation.
    return ListView.builder(
      reverse: true,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: count + (view.cursor == null ? 0 : 1),
      itemBuilder: (_, i) {
        if (i < count) return _bubble(view.messages[count - 1 - i]);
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

  Widget _retryButton(VoidCallback onPressed, String semantics) {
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
              _retryButton(() => _retry(m), 'Retry sending message'),
          ],
        ),
      ),
    );
  }
}
