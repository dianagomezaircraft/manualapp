import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/claim_message.dart';
import '../../services/auth_service.dart';
import '../../services/messages_repository.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claims_widgets.dart';

class ClaimMessagesScreen extends StatefulWidget {
  const ClaimMessagesScreen({
    super.key,
    required this.claimId,
    required this.claimNumber,
    this.repository,
  });

  final String claimId;
  final String claimNumber;

  /// Defaults to the in-memory fake. TODO pendiente C2-E1b.1.
  final MessagesRepository? repository;

  @override
  State<ClaimMessagesScreen> createState() => _ClaimMessagesScreenState();
}

class _ClaimMessagesScreenState extends State<ClaimMessagesScreen> {
  late final MessagesRepository _repo;
  String _userId = '';
  List<ClaimMessage> _messages = [];
  String? _cursor;
  String? _error;
  String? _olderError;
  bool _loading = true;
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    _userId = await AuthService().getUserId();
    if (!mounted) return;
    _repo = widget.repository ??
        FakeMessagesRepository(currentUserId: _userId);
    await _loadLatest();
  }

  Future<void> _loadLatest() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _repo.fetch(widget.claimId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      final page = result.data;
      if (!result.success || page == null) {
        _error = result.error ?? 'Could not load messages.';
        return;
      }
      _messages = mergeMessages(_messages, page.messages);
      _cursor = page.nextCursor;
    });
  }

  Future<void> _loadOlder() async {
    final cursor = _cursor;
    if (cursor == null || _loadingOlder) return;
    setState(() {
      _loadingOlder = true;
      _olderError = null;
    });
    final result = await _repo.fetch(widget.claimId, cursor: cursor);
    if (!mounted) return;
    setState(() {
      _loadingOlder = false;
      final page = result.data;
      if (!result.success || page == null) {
        _olderError = result.error ?? 'Could not load earlier messages.';
        return;
      }
      _messages = mergeMessages(_messages, page.messages);
      _cursor = page.nextCursor;
    });
  }

  Future<void> _retry(ClaimMessage message) async {
    void put(ClaimMessage m) =>
        setState(() => _messages = mergeMessages(_messages, [m]));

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
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: ClaimsTheme.navy));
    }
    if (_error != null) {
      return Center(child: _loadError(_error!, _loadLatest));
    }
    if (_messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No messages yet. Replies from ARTS will show up here.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontFamily: 'Inter', fontSize: 14, color: ClaimsTheme.ink),
          ),
        ),
      );
    }
    final count = _messages.length;
    // Reversed: opens at the newest message, and older pages are appended at
    // the far end, so the scroll position does not move.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: count + (_cursor == null ? 0 : 1),
      itemBuilder: (_, i) {
        if (i < count) return _bubble(_messages[count - 1 - i]);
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
