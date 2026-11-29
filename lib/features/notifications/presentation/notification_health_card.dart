import 'package:family_hub/app/feature_flags.dart';
import 'package:family_hub/app/routing/app_routes.dart';
import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/notifications/domain/notification_health.dart';
import 'package:family_hub/features/notifications/presentation/notification_health_providers.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// ONE card that answers "can reminders reach me?" (NS-03).
///
/// It replaces the permission banner, the push status card and the loose
/// diagnostic rows. The header says "All good" or how many things need
/// attention; each problem has its own fix button. Battery, timezone and push
/// are facts the card shows under "More details" (Android cannot report battery
/// restrictions, so that row is a tip with a button, never a status).
class NotificationHealthCard extends ConsumerWidget {
  const NotificationHealthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final health = ref.watch(notificationHealthProvider);
    return Card(
      key: const ValueKey<String>('notification_health_card'),
      margin: EdgeInsets.zero,
      child: health.when(
        loading: () => ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: Text(l10n.notificationPermissionChecking),
        ),
        error: (_, _) => ListTile(
          leading: const Icon(Icons.error_outline),
          title: Text(l10n.notificationPermissionUnavailable),
          trailing: IconButton(
            tooltip: l10n.actionRetry,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () =>
                ref.invalidate(reminderPlatformDiagnosticsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ),
        data: (value) => _HealthBody(health: value),
      ),
    );
  }
}

class _HealthBody extends ConsumerWidget {
  const _HealthBody({required this.health});

  final NotificationHealth health;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final formatters = ref.watch(appFormattersProvider);
    final title = health.isHealthy
        ? l10n.notificationHealthAllGood
        : l10n.notificationHealthNeedsAttention(
            formatters.number(health.attentionCount),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          key: const ValueKey<String>('notification_health_header'),
          leading: Icon(
            health.isHealthy
                ? Icons.check_circle_outline_rounded
                : Icons.warning_amber_rounded,
            color: health.isHealthy ? t.success : t.warning,
          ),
          title: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: t.textPrimary),
          ),
        ),
        for (final issue in health.issues)
          _IssueTile(
            key: ValueKey<String>('health_issue_${issue.name}'),
            issue: issue,
          ),
        ExpansionTile(
          key: const ValueKey<String>('notification_health_details'),
          title: Text(l10n.notificationHealthDetails),
          shape: const Border(),
          collapsedShape: const Border(),
          children: const [_DetailRows()],
        ),
      ],
    );
  }
}

/// One problem with its message and its fix button.
class _IssueTile extends ConsumerWidget {
  const _IssueTile({required this.issue, super.key});

  final NotificationHealthIssue issue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final scheduler = ref.read(reminderSchedulerProvider);

    Future<void> requestNotifications() async {
      await scheduler.requestNotifications();
      ref.invalidate(reminderPlatformDiagnosticsProvider);
    }

    Future<void> requestExactAlarms() async {
      await scheduler.requestExactAlarms();
      ref.invalidate(reminderPlatformDiagnosticsProvider);
    }

    Future<void> retrySync() async {
      await ref.read(reminderSyncNowProvider)();
      ref.invalidate(reminderPlatformDiagnosticsProvider);
    }

    void openTroubleshoot() => context.push(AppRoutes.notificationTroubleshoot);

    final (
      IconData icon,
      String message,
      String action,
      VoidCallback onFix,
    ) = switch (issue) {
      NotificationHealthIssue.permissionDenied => (
        Icons.notifications_off_outlined,
        l10n.notificationPermissionDenied,
        l10n.notificationAllow,
        () => requestNotifications(),
      ),
      NotificationHealthIssue.exactAlarmMissing => (
        Icons.alarm_off_outlined,
        l10n.notificationExactAlarmMissing,
        l10n.notificationAllowExactAlarms,
        () => requestExactAlarms(),
      ),
      NotificationHealthIssue.syncFailed => (
        Icons.sync_problem_outlined,
        l10n.notificationHealthSyncFailed,
        l10n.actionRetry,
        () => retrySync(),
      ),
      NotificationHealthIssue.pushTokenMissing => (
        Icons.cloud_off_outlined,
        l10n.notificationPushTokenMissing,
        l10n.notificationTroubleshootOpen,
        openTroubleshoot,
      ),
      NotificationHealthIssue.pushFailed => (
        Icons.error_outline,
        l10n.notificationSenderLastFailed,
        l10n.notificationTroubleshootOpen,
        openTroubleshoot,
      ),
    };

    return ListTile(
      leading: Icon(icon),
      title: Text(message),
      subtitle: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: onFix,
          child: Text(action),
        ),
      ),
    );
  }
}

/// Facts that are not problems: battery tip, family timezone, push state.
class _DetailRows extends ConsumerWidget {
  const _DetailRows();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final timezone = ref.watch(familyTimezoneProvider);
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.battery_saver_outlined),
          title: Text(l10n.notificationBatteryLabel),
          subtitle: Text(l10n.notificationHealthBatteryTip),
          trailing: IconButton(
            tooltip: l10n.notificationOpenSettings,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () =>
                ref.read(reminderSchedulerProvider).openBatterySettings(),
            icon: const Icon(Icons.open_in_new),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.schedule_outlined),
          title: Text(l10n.notificationTimezone),
          subtitle: Text(timezone),
        ),
        _PushRow(l10n: l10n),
      ],
    );
  }
}

class _PushRow extends ConsumerWidget {
  const _PushRow({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!FeatureFlags.pushBackend) {
      return ListTile(
        leading: const Icon(Icons.cloud_off_outlined),
        title: Text(l10n.notificationSenderUnavailable),
        subtitle: Text(l10n.notificationSenderSparkHint),
      );
    }
    final push = ref.watch(pushDiagnosticsProvider);
    return push.when(
      loading: () => ListTile(
        leading: const Icon(Icons.cloud_outlined),
        title: Text(l10n.notificationSenderChecking),
      ),
      error: (_, _) => ListTile(
        leading: const Icon(Icons.error_outline),
        title: Text(l10n.notificationSenderError),
      ),
      data: (value) => ListTile(
        leading: Icon(
          value.lastError == null ? Icons.cloud_done_outlined : Icons.error,
        ),
        title: Text(
          value.lastError == null
              ? l10n.notificationSenderReady
              : l10n.notificationSenderLastFailed,
        ),
      ),
    );
  }
}
