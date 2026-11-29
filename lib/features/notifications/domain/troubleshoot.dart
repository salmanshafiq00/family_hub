import 'package:family_hub/core/notifications/domain/notification_tap_router.dart';
import 'package:family_hub/core/notifications/domain/reminder_settings.dart';

/// Pure helpers behind the Troubleshoot and test page (NS-05).

/// True when a reminder that would fire at [minuteOfDay] (0 to 1439, family
/// time) is held back by [quiet]. Same rule as the planner: start inclusive,
/// end exclusive, and a window that crosses midnight wraps.
bool isInQuietHours(QuietHours quiet, int minuteOfDay) {
  if (!quiet.enabled || !quiet.isValid) return false;
  return quiet.startMinutes < quiet.endMinutes
      ? minuteOfDay >= quiet.startMinutes && minuteOfDay < quiet.endMinutes
      : minuteOfDay >= quiet.startMinutes || minuteOfDay < quiet.endMinutes;
}

/// One notification route the tap-routing test sends a sample for.
///
/// These are exactly the prefixes [NotificationTapRouter.resolve] allows, so a
/// route added there without a sample here is easy to spot in review.
const List<String> kTapRouteSamples = <String>[
  '/chores/today',
  '/bazar',
  '/inbox',
  '/activity',
  '/settings/notifications',
];

/// The payload used for the "disabled module" check: a link into Chores.
const String kDisabledModuleSamplePayload = '/chores/today';

/// True when a link into a switched-off module resolves to Home, which is what
/// a tap on such a notification must do.
bool disabledModuleOpensHome() =>
    NotificationTapRouter.resolve(
      kDisabledModuleSamplePayload,
      choresEnabled: false,
      bazarEnabled: true,
    ) ==
    '/home';

/// Plain facts for the "Copy report" button. There is deliberately NO field
/// for a push token: the report is pasted into chats, and a token is a secret.
final class TroubleshootReportInput {
  const TroubleshootReportInput({
    required this.permissionGranted,
    required this.exactAlarmsAllowed,
    required this.timezone,
    this.androidSdk,
    this.pendingCount,
    this.nextFireAtUtc,
    this.lastError,
    this.flavor,
  });

  final bool permissionGranted;
  final bool exactAlarmsAllowed;
  final String timezone;
  final int? androidSdk;
  final int? pendingCount;
  final DateTime? nextFireAtUtc;
  final String? lastError;
  final String? flavor;
}

/// Builds the report text. It is for a developer, so the labels are fixed
/// English (like a log line) and never localized.
abstract final class TroubleshootReport {
  static String build(TroubleshootReportInput input) {
    final lines = <String>[
      'Family Hub notification report',
      if (input.flavor != null) 'Flavor: ${input.flavor}',
      'Android SDK: ${input.androidSdk ?? 'unknown'}',
      'Notification permission: ${input.permissionGranted ? 'granted' : 'denied'}',
      'Exact alarms: ${input.exactAlarmsAllowed ? 'allowed' : 'not allowed'}',
      'Battery optimization: unknown (Android does not report it)',
      'Pending reminders: ${input.pendingCount ?? 'unknown'}',
      'Next reminder (UTC): ${input.nextFireAtUtc?.toUtc().toIso8601String() ?? 'none'}',
      'Family timezone: ${input.timezone}',
      'Last error: ${input.lastError ?? 'none'}',
    ];
    return lines.join('\n');
  }
}
