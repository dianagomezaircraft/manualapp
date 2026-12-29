import 'package:flutter/material.dart';

import '../services/notification_permission_service.dart';
import '../theme/claims_theme.dart';

bool _asking = false;

/// Explains why the app wants to send notifications and then asks for the
/// permission. Call it when a conversation opens, after the first frame:
/// it only shows something the first time.
///
/// [onGranted] is where the user starts receiving notifications (C2-E6a.1).
Future<void> askForNotificationsOnce(
  BuildContext context, {
  NotificationPermissionService? service,
  Future<void> Function()? onGranted,
}) async {
  final permission = service ?? NotificationPermissionService.instance;
  if (_asking || !permission.isSupported) return;
  _asking = true;
  try {
    if (await permission.hasAnswered()) return;
    final granted =
        await permission.currentStatus() == NotificationPermission.granted;
    if (!shouldShowNotificationExplanation(
        alreadyAnswered: false, alreadyGranted: granted)) {
      await permission.markAnswered();
      await onGranted?.call();
      return;
    }
    if (!context.mounted) return;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NotificationExplanation(),
    );
    final result = accepted == true ? await permission.request() : null;
    await permission.markAnswered();
    if (result == NotificationPermission.granted) {
      await onGranted?.call();
      return;
    }
    if (!context.mounted) return;
    if (result == null) {
      // The phone was never asked, so its settings may not list the app yet.
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('You can turn on notifications later in Settings.'),
      ));
    } else {
      _offerSystemSettings(context, permission);
    }
  } finally {
    _asking = false;
  }
}

void _offerSystemSettings(
  BuildContext context,
  NotificationPermissionService permission,
) {
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
    duration: const Duration(seconds: 8),
    persist: false,
    content: const Text('Notifications are off.'),
    action: SnackBarAction(
      label: 'Open Settings',
      onPressed: permission.openSystemSettings,
    ),
  ));
}

class _NotificationExplanation extends StatelessWidget {
  const _NotificationExplanation();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ClaimsTheme.cardRadius),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.notifications_active_outlined,
                color: ClaimsTheme.gold, size: 40),
            const SizedBox(height: 16),
            const Text(
              'Stay up to date on your claim',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 20,
                color: ClaimsTheme.navy,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "We'll notify you when ARTS replies to your messages.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                height: 1.4,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 24),
            // Not a GoldButton: its fixed height and single line would cut the
            // label when the phone uses large text.
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: ClaimsTheme.gold,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              child: const Text(
                'Turn on notifications',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(
                'Not now',
                style: TextStyle(fontFamily: 'Inter', color: ClaimsTheme.navy),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Notifications" row for the Settings screen. Hidden until the user has been
/// asked once, so nothing shows while the conversation module is off.
class NotificationSettingsTile extends StatefulWidget {
  const NotificationSettingsTile({super.key, this.service, this.onGranted});

  final NotificationPermissionService? service;
  final Future<void> Function()? onGranted;

  @override
  State<NotificationSettingsTile> createState() =>
      _NotificationSettingsTileState();
}

class _NotificationSettingsTileState extends State<NotificationSettingsTile>
    with WidgetsBindingObserver {
  late final NotificationPermissionService _permission =
      widget.service ?? NotificationPermissionService.instance;

  /// Null while loading or when the row must stay hidden.
  NotificationPermission? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may be coming back from the phone settings. The system dialog
    // also triggers this, and _toggle already handles that answer.
    if (state == AppLifecycleState.resumed && !_busy) _refresh();
  }

  Future<void> _refresh() async {
    if (!_permission.isSupported || !await _permission.hasAnswered()) return;
    await _apply(await _permission.currentStatus());
  }

  Future<void> _apply(NotificationPermission next) async {
    if (!mounted) return;
    final justGranted = _status != null &&
        _status != NotificationPermission.granted &&
        next == NotificationPermission.granted;
    setState(() => _status = next);
    if (justGranted) await widget.onGranted?.call();
  }

  Future<void> _toggle(bool _) async {
    if (_busy) return;
    _busy = true;
    try {
      // The app can ask for the permission but only the phone can remove it.
      if (_status != NotificationPermission.denied) {
        await _permission.openSystemSettings();
        return;
      }
      final result = await _permission.request();
      await _apply(result);
      if (result != NotificationPermission.granted && mounted) {
        _offerSystemSettings(context, _permission);
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_status == null) return const SizedBox.shrink();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Notifications'),
      subtitle: const Text('Get notified when ARTS replies to your messages'),
      activeColor: ClaimsTheme.navy,
      value: _status == NotificationPermission.granted,
      onChanged: _toggle,
    );
  }
}
