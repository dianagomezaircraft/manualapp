import 'package:flutter/material.dart';

import '../models/claim.dart';
import '../screens/home_hub_screen.dart';
import '../screens/login_screen.dart';
import '../widgets/claims/claim_conversation_gate.dart';
import 'auth_service.dart';
import 'claims_service.dart';
import 'messages_repository.dart';

// TODO ARTS: final wording is pending.
const _couldNotOpen = "We couldn't open that conversation";

/// TODO pendiente C2-E6b.1: the developer has not confirmed this field name.
const _claimIdKey = 'claimId';

/// Where a tapped notice leads: the claim whose conversation to open, or null
/// for home. The id ends up in request URLs, so only plain ids are accepted.
String? destinationForPush(Map<String, dynamic>? data) {
  final value = data?[_claimIdKey];
  if (value is! String) return null;
  final id = value.trim();
  return RegExp(r'^[A-Za-z0-9-]{1,64}$').hasMatch(id) ? id : null;
}

/// Turns a tapped notice into navigation.
class PushNavigator {
  PushNavigator({
    Future<ClaimsResult<Claim>> Function(String id)? loadClaim,
    ModuleCheck? moduleEnabled,
    Future<bool> Function()? hasSession,
    this.repository,
    this.home = _home,
    this.login = _login,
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

  /// Kept in memory only: closing the app discards it.
  String? _pending;
  String? _checking;
  String? _sentToLogin;
  String? _openId;
  Route<void>? _openRoute;

  static Widget _home(BuildContext _) => const HomeHubScreen();
  static Widget _login(BuildContext _) => const LoginScreen();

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
    final claimId = destinationForPush(data);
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
    final allowed = result.success && await moduleEnabled();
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
    if (!allowed || claim == null) {
      // Same answer for "does not exist", "not yours" and "module off".
      _goTo(navigator, home);
      // After the frame: home has no Scaffold to show it on until then.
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
