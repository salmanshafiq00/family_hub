import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/localization/app_formatters.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/planned_notification.dart';
import 'package:family_hub/core/utils/time_zones.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

/// How many upcoming reminders the page lists.
const int kUpcomingRemindersShown = 5;

/// The next few reminders that WILL fire on this phone, each with the reason
/// it exists (NS-04).
///
/// It reads the same plan the scheduler uses ([reminderPlanProvider]), so what
/// is listed is what is scheduled: quiet hours, switches and the 7-day window
/// have already been applied. The reason is one line per kind of reminder.
class UpcomingRemindersList extends ConsumerWidget {
  const UpcomingRemindersList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final plan = ref.watch(reminderPlanProvider);
    final formatters = ref.watch(appFormattersProvider);
    final familyTz = ref.watch(familyTimezoneProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.upcomingRemindersTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        plan.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          ),
          error: (_, _) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l10n.upcomingRemindersError),
          ),
          data: (items) {
            final next = items.take(kUpcomingRemindersShown).toList();
            if (next.isEmpty) {
              return Padding(
                key: const ValueKey<String>('upcoming_reminders_empty'),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  l10n.upcomingRemindersEmpty,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: t.textSecondary),
                ),
              );
            }
            return Column(
              children: [
                for (final (index, item) in next.indexed)
                  ListTile(
                    key: ValueKey<String>('upcoming_reminder_$index'),
                    contentPadding: EdgeInsets.zero,
                    isThreeLine: true,
                    leading: Icon(_icon(item.kind)),
                    title: Text(item.title),
                    subtitle: Text(
                      '${_when(item.scheduledAt, familyTz, formatters)}\n'
                      '${_why(l10n, item.kind)}',
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  static IconData _icon(PlannedNotificationKind kind) => switch (kind) {
    PlannedNotificationKind.due => Icons.alarm_rounded,
    PlannedNotificationKind.before => Icons.notifications_active_outlined,
    PlannedNotificationKind.overdue => Icons.warning_amber_rounded,
    PlannedNotificationKind.nudge => Icons.nightlight_outlined,
    PlannedNotificationKind.summary => Icons.wb_sunny_outlined,
    PlannedNotificationKind.contributionDue => Icons.payments_outlined,
    PlannedNotificationKind.monthEnd => Icons.event_available_outlined,
  };

  static String _why(AppLocalizations l10n, PlannedNotificationKind kind) =>
      switch (kind) {
        PlannedNotificationKind.due => l10n.upcomingWhyDue,
        PlannedNotificationKind.before => l10n.upcomingWhyBefore,
        PlannedNotificationKind.overdue => l10n.upcomingWhyOverdue,
        PlannedNotificationKind.nudge => l10n.upcomingWhyNudge,
        PlannedNotificationKind.summary => l10n.upcomingWhySummary,
        PlannedNotificationKind.contributionDue => l10n.upcomingWhyContribution,
        PlannedNotificationKind.monthEnd => l10n.upcomingWhyMonthEnd,
      };

  /// The date and clock time in the FAMILY timezone (the one reminders are
  /// planned in), not the phone's.
  static String _when(
    DateTime instant,
    String familyTz,
    AppFormatters formatters,
  ) {
    ensureTimeZonesInitialized();
    final local = tz.TZDateTime.from(instant.toUtc(), tz.getLocation(familyTz));
    return '${formatters.fullDate(local)} · '
        '${formatters.timeOfDay(local.hour * 60 + local.minute)}';
  }
}
