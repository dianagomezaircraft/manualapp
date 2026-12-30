import 'package:flutter/material.dart';

import '../models/claim.dart';
import '../screens/claims/claims_list_screen.dart';
import '../screens/home_hub_screen.dart';
import '../screens/login_screen.dart';
import '../widgets/claims/claim_conversation_gate.dart';
import 'auth_service.dart';
import 'claims_service.dart';
import 'messages_repository.dart';

// TODO ARTS: final wording is pending.
const _couldNotOpen = 'We could not open that claim';

/// A "you have a reply" notice. It never carries the message itself.
class ReplyNotification {
  const ReplyNotification({required this.claimNumber, this.claimId});

  final String claimNumber;
  final String? claimId;

  /// GET /api/claims/{id} takes the UUID or the claim number.
  String get lookup => claimId ?? claimNumber;
}

/// Reads the data of a notice; null if it is not a reply to a claim.
///
/// PROPOSED (backend to confirm): `{type: "claim_reply", claimNumber, claimId}`.
ReplyNotification? parseReplyNotification(Map<String, dynamic>? data) {
  if (data == null || data['type'] != 'claim_reply') return null;
  final claimNumber = _plainId(data['claimNumber']);
  if (claimNumber == null) return null;
  return ReplyNotification(
      claimNumber: claimNumber, claimId: _plainId(data['claimId']));
}

// Both values end up on screen or in request URLs, so only plain ids pass.
String? _plainId(Object? value) {
  if (value is! String) return null;
  final id = value.trim();
  return RegExp(r'^[A-Za-z0-9-]{1,64}$').hasMatch(id) ? id : null;
}

/// What the app shows while open. Uses the claim number and nothing else.
({String title, String body}) replyNoticeText(ReplyNotification notice) =>
    (title: 'Claim ${notice.claimNumber}', body: 'You have a reply');

/// Turns a tapped notice into navigation.
class PushNavigator {
  PushNavigator({
    Future<ClaimsResult<Claim>> Function(String id)? loadClaim,
    ModuleCheck? moduleEnabled,
    Future<bool> Function()? hasSession,
    this.repository,
    this.home = _home,
    this.login = _login,
    this.claimsList = _claimsList,
  })  : loadClaim = loadClaim ?? ClaimsService.instance.getClaim,
        moduleEnabled =
            moduleEnabled ?? ClaimsService.instance.conversationEnabled,
        hasSession = hasSession ?? _hasSession;

  static PushNavigator instance = PushNavigator();

  final Future<ClaimsResult<Claim>> Function(String id) loadClaim;
  final ModuleCheck moduleEnabled;
  final Future<bool> Function() hasSession;
  final MessagesRepository? repository;
  final WidgetBuilder home;
  final WidgetBuilder login;
  final WidgetBuilder claimsList;

  /// Kept in memory only: closing the app discards it.
  String? _pending;
  String? _checking;
  String? _sentToLogin;
  String? _openId;
  Route<void>? _openRoute;

  static Widget _home(BuildContext _) => const HomeHubScreen();
  static Widget _login(BuildContext _) => const LoginScreen();
  static Widget _claimsList(BuildContext _) => const ClaimsListScreen();

  // The stored user, not only the token: with biometrics on, logout keeps the
  // tokens.
  static Future<bool> _hasSession() async {
    final auth = AuthService();
    return await auth.isLoggedIn() && (await auth.getUserId()).isNotEmpty;
  }

  /// Call on every tap. [navigator] is null when the tap started the app: the
  /// destination then waits for Home, after splash and login.
  Future<void> open(Map<String, dynamic>? data,
      {NavigatorState? navigator}) async {
    final claimId = parseReplyNotification(data)?.lookup;
    _pending = claimId;
    _sentToLogin = null;
    if (navigator == null || !await hasSession()) return;
    if (claimId == null) {
      _goTo(navigator, home);
    } else {
      await openPending(navigator);
    }
  }

  /// Opens the pending conversation, if any. Home calls it after login.
  Future<void> openPending(NavigatorState navigator) async {
    final claimId = _pending;
    _pending = null;
    if (claimId == null || claimId == _checking) return;
    if (claimId == _openId && (_openRoute?.isActive ?? false)) return;

    // Everything is checked before anything about the claim is shown.
    _checking = claimId;
    final result = await loadClaim(claimId);
    final moduleOn = await moduleEnabled();
    _checking = null;
    if (!navigator.mounted) return;

    // Once only, so a server that keeps rejecting cannot loop on login.
    if (result.needsLogin && _sentToLogin != claimId) {
      _sentToLogin = claimId;
      _pending = claimId;
      _goTo(navigator, login);
      return;
    }

    final claim = result.data;
    if (!moduleOn || !result.success || claim == null) {
      // Same answer for "does not exist", "not yours" and "module off". The
      // claims list is part of the module, so it is skipped with it off.
      _goTo(navigator, home);
      if (moduleOn) navigator.push(MaterialPageRoute(builder: claimsList));
      // After the frame: there is no Scaffold to show it on until then.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!navigator.mounted) return;
        ScaffoldMessenger.of(navigator.context)
            .showSnackBar(const SnackBar(content: Text(_couldNotOpen)));
      });
      return;
    }

    _openId = claimId;
    _openRoute = claimConversationRoute(
      claimId: claim.id,
      claimNumber: claim.number,
      moduleEnabled: moduleEnabled,
      repository: repository,
    );
    navigator.push(_openRoute!);
  }

  void _goTo(NavigatorState navigator, WidgetBuilder screen) =>
      navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: screen), (_) => false);
}
