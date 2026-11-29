import 'package:family_hub/app/flavor.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/notifications/domain/notification_id_factory.dart';
import 'package:family_hub/core/notifications/domain/planned_notification.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/core/utils/clock_provider.dart';
import 'package:family_hub/core/utils/time_zones.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/notifications/domain/troubleshoot.dart';
import 'package:family_hub/features/notifications/presentation/notification_providers.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

/// What each button of the Troubleshoot page does (NS-05). Every action only
/// uses the local scheduler, so all of them work on the free plan.
///
/// An action returns the message to show, so the page stays a list of tiles.
final class TroubleshootActions {
  const TroubleshootActions(this.ref, this.l10n);

  final WidgetRef ref;
  final AppLocalizations l10n;

  PlannedNotification _sample({
    required String key,
    required NotificationChannelId channel,
    required PlannedNotificationKind kind,
    required String name,
    required DateTime at,
    String payload = '',
  }) => PlannedNotification(
    id: NotificationIdFactory.of('troubleshoot', key, at.toString()),
    kind: kind,
    scheduledAt: at,
    title: l10n.troubleshootSampleTitle(name),
    body: l10n.notificationTestBody,
    payload: payload,
    refId: 'troubleshoot_$key',
    channelId: channel,
  );

  DateTime get _now => ref.read(clockProvider).nowUtc();

  void _refresh() => ref.invalidate(reminderPlatformDiagnosticsProvider);

  /// Shows one notification right now: proves permission and the channel.
  Future<String?> showNow() async {
    await ref
        .read(reminderSchedulerProvider)
        .showNow(
          _sample(
            key: 'now',
            channel: NotificationChannelId.family,
            kind: PlannedNotificationKind.due,
            name: l10n.notificationTestTitle,
            at: _now,
          ),
        );
    _refresh();
    return null;
  }

  /// Schedules one notification a minute from now: close the app and wait.
  Future<String?> inOneMinute() async {
    await ref
        .read(reminderSchedulerProvider)
        .schedule(
          _sample(
            key: 'minute',
            channel: NotificationChannelId.choresDue,
            kind: PlannedNotificationKind.due,
            name: l10n.notificationTestTitle,
            at: _now.add(const Duration(minutes: 1)),
          ),
        );
    _refresh();
    return l10n.troubleshootInOneMinuteScheduled;
  }

  /// Reports whether this phone allows exact alarm times.
  Future<String?> exactAlarm() async {
    final permissions = await ref.read(reminderSchedulerProvider).permissions();
    return permissions.exactAlarmsAllowed
        ? l10n.troubleshootExactResultExact
        : l10n.troubleshootExactResultInexact;
  }

  /// One sample per Android channel, to hear and see each one.
  Future<String?> channelSamples() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final at = _now;
    final samples =
        <(String, NotificationChannelId, PlannedNotificationKind, String)>[
          (
            'due',
            NotificationChannelId.choresDue,
            PlannedNotificationKind.due,
            l10n.notificationTypeChoreDue,
          ),
          (
            'overdue',
            NotificationChannelId.choresOverdue,
            PlannedNotificationKind.overdue,
            l10n.notificationTypeChoreOverdue,
          ),
          (
            'summary',
            NotificationChannelId.dailySummary,
            PlannedNotificationKind.summary,
            l10n.notificationTypeMorningSummary,
          ),
          (
            'bazar',
            NotificationChannelId.bazar,
            PlannedNotificationKind.contributionDue,
            l10n.notificationCategoryBazar,
          ),
          (
            'family',
            NotificationChannelId.family,
            PlannedNotificationKind.due,
            l10n.notificationCategoryFamily,
          ),
        ];
    for (final (key, channel, kind, name) in samples) {
      await scheduler.showNow(
        _sample(
          key: 'channel_$key',
          channel: channel,
          kind: kind,
          name: name,
          at: at,
        ),
      );
    }
    _refresh();
    return l10n.troubleshootSamplesSent;
  }

  /// One sample per screen a notification may open. The person taps each one
  /// and checks where it lands.
  Future<String?> tapRouting() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final at = _now;
    for (final route in kTapRouteSamples) {
      await scheduler.showNow(
        _sample(
          key: 'route_$route',
          channel: NotificationChannelId.family,
          kind: PlannedNotificationKind.due,
          name: route,
          at: at,
          payload: route,
        ),
      );
    }
    _refresh();
    return l10n.troubleshootTapRoutingSent;
  }

  /// A link into a switched-off module must open Home (checked in code).
  Future<String?> disabledModule() async => disabledModuleOpensHome()
      ? l10n.troubleshootDisabledModuleOk
      : l10n.troubleshootDisabledModuleBad;

  /// Would a reminder right now be held back by quiet hours?
  Future<String?> quietHours() async {
    final settings = ref.read(reminderSettingsProvider).asData?.value;
    if (settings == null) return l10n.notificationPermissionUnavailable;
    ensureTimeZonesInitialized();
    final local = tz.TZDateTime.from(
      _now,
      tz.getLocation(ref.read(familyTimezoneProvider)),
    );
    return isInQuietHours(settings.quiet, local.hour * 60 + local.minute)
        ? l10n.troubleshootQuietSilenced
        : l10n.troubleshootQuietDelivered;
  }

  /// Copies the report. It never contains the push token.
  Future<String?> copyReport() async {
    final diagnostics = await ref.read(reminderSchedulerProvider).diagnostics();
    final reminders = ref.read(reminderDiagnosticsProvider);
    final report = TroubleshootReport.build(
      TroubleshootReportInput(
        permissionGranted: diagnostics.permissions.granted,
        exactAlarmsAllowed: diagnostics.permissions.exactAlarmsAllowed,
        timezone: ref.read(familyTimezoneProvider),
        androidSdk: diagnostics.androidSdkVersion,
        pendingCount: diagnostics.pendingCount ?? reminders.pendingCount,
        nextFireAtUtc: diagnostics.nextFireAt,
        lastError: reminders.lastError ?? diagnostics.lastError,
        flavor: ref.read(flavorProvider).name,
      ),
    );
    await Clipboard.setData(ClipboardData(text: report));
    return l10n.troubleshootReportCopied;
  }

  /// Developer flavor only: copies this phone's push token for the Firebase
  /// Console. The page hides this tool in the prod flavor.
  Future<String?> copyPushToken() async {
    final token = await ref.read(pushMessagingServiceProvider).getToken();
    if (token == null || token.isEmpty) return l10n.troubleshootTokenMissing;
    await Clipboard.setData(ClipboardData(text: token));
    return l10n.troubleshootTokenCopied;
  }
}
