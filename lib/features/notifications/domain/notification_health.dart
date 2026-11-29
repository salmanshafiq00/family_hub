/// One thing that can stop reminders or pushes from reaching this phone.
enum NotificationHealthIssue {
  /// The phone's notification permission is off.
  permissionDenied,

  /// Exact alarms are not allowed, so reminders may arrive late.
  exactAlarmMissing,

  /// The last attempt to schedule reminders on this phone failed.
  syncFailed,

  /// Push is set up, but this phone has no token registered.
  pushTokenMissing,

  /// Push is set up, but the last push failed.
  pushFailed,
}

/// What the health card knows about this phone (NS-03). Plain values so the
/// evaluation is pure Dart and tested without a platform.
final class NotificationHealthInput {
  const NotificationHealthInput({
    required this.permissionGranted,
    required this.exactAlarmsAllowed,
    required this.pushBackendAvailable,
    this.syncError = false,
    this.pushTokenRegistered = false,
    this.pushError = false,
  });

  final bool permissionGranted;
  final bool exactAlarmsAllowed;

  /// False while push sending is not set up (the free plan): then push is not
  /// a problem to fix, only a fact to state.
  final bool pushBackendAvailable;
  final bool syncError;
  final bool pushTokenRegistered;
  final bool pushError;
}

/// The result: a list of problems in the order the card shows them. An empty
/// list means "all good". Battery optimization is deliberately not an issue:
/// Android does not tell an app whether it is restricted, so the card shows it
/// as a tip instead of a status it cannot know.
final class NotificationHealth {
  const NotificationHealth(this.issues);

  final List<NotificationHealthIssue> issues;

  bool get isHealthy => issues.isEmpty;

  int get attentionCount => issues.length;

  static NotificationHealth evaluate(NotificationHealthInput input) {
    final issues = <NotificationHealthIssue>[
      if (!input.permissionGranted) NotificationHealthIssue.permissionDenied,
      // Exact alarms only matter once notifications are allowed at all; one
      // fix at a time reads better than two.
      if (input.permissionGranted && !input.exactAlarmsAllowed)
        NotificationHealthIssue.exactAlarmMissing,
      if (input.syncError) NotificationHealthIssue.syncFailed,
      if (input.pushBackendAvailable && !input.pushTokenRegistered)
        NotificationHealthIssue.pushTokenMissing,
      if (input.pushBackendAvailable && input.pushError)
        NotificationHealthIssue.pushFailed,
    ];
    return NotificationHealth(
      List<NotificationHealthIssue>.unmodifiable(issues),
    );
  }
}
