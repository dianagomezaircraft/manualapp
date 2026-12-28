/// Where notice taps come from. SIMULATED: the app has no Firebase yet.
///
/// TODO pendiente desarrolladora (Firebase files, C2-E6a.1, C2-E6b.1): replace
/// the body with `FirebaseMessaging.instance.getInitialMessage()`, calling
/// `onTap(message.data, appStarted: true)`, and
/// `FirebaseMessaging.onMessageOpenedApp`, with `appStarted: false`.
library;

/// `--dart-define=FAKE_PUSH_CLAIM=<claim id>` acts as if a tap on that claim's
/// notice had started the app.
const _fakeClaim = String.fromEnvironment('FAKE_PUSH_CLAIM');

void listenForPushTaps(
    void Function(Map<String, dynamic> data, {required bool appStarted})
        onTap) {
  if (_fakeClaim.isNotEmpty) {
    onTap({'claimId': _fakeClaim}, appStarted: true);
  }
}
