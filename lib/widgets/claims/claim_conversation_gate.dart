import 'package:flutter/material.dart';

import '../../screens/claims/claim_messages_screen.dart';
import '../../services/claims_service.dart';
import '../../services/messages_repository.dart';
import '../../theme/claims_theme.dart';

typedef ModuleCheck = Future<bool> Function();

/// The only way to open a conversation, so that any future link goes through
/// the module check too.
Route<void> claimConversationRoute({
  required String claimId,
  required String claimNumber,
  ModuleCheck? moduleEnabled,
  MessagesRepository? repository,
}) =>
    MaterialPageRoute(
      builder: (_) => _ConversationGate(
        moduleEnabled:
            moduleEnabled ?? ClaimsService.instance.conversationEnabled,
        child: ClaimMessagesScreen(
          claimId: claimId,
          claimNumber: claimNumber,
          repository: repository,
        ),
      ),
    );

/// Builds [child] only with the module on. With it off, leaves without a
/// message. Checks again every time the app comes back.
class _ConversationGate extends StatefulWidget {
  const _ConversationGate({required this.moduleEnabled, required this.child});

  final ModuleCheck moduleEnabled;
  final Widget child;

  @override
  State<_ConversationGate> createState() => _ConversationGateState();
}

class _ConversationGateState extends State<_ConversationGate>
    with WidgetsBindingObserver {
  bool _allowed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final on = await widget.moduleEnabled();
    if (!mounted) return;
    if (on) {
      setState(() => _allowed = true);
      return;
    }
    final route = ModalRoute.of(context)!;
    if (route.isCurrent) {
      Navigator.pop(context);
    } else if (route.isActive) {
      Navigator.removeRoute(context, route);
    }
  }

  @override
  Widget build(BuildContext context) => _allowed
      ? widget.child
      : const Scaffold(
          backgroundColor: ClaimsTheme.page,
          body: Center(
              child: CircularProgressIndicator(color: ClaimsTheme.navy)),
        );
}
