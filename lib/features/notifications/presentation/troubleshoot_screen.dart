import 'package:family_hub/app/flavor.dart';
import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/core/permissions/permission.dart';
import 'package:family_hub/features/family/presentation/permission_providers.dart';
import 'package:family_hub/features/notifications/presentation/notification_health_card.dart';
import 'package:family_hub/features/notifications/presentation/troubleshoot_actions.dart';
import 'package:family_hub/features/notifications/presentation/widgets/troubleshoot_test_tile.dart';
import 'package:family_hub/shared/widgets/home_fallback_back.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Troubleshoot and test (NS-05): the in-app version of the reminders and push
/// manual-test documents. Every local test uses the phone's own scheduler, so
/// all of them work on the free plan. Push tools show only in the dev flavor,
/// and only to an administrator.
class TroubleshootScreen extends ConsumerWidget {
  const TroubleshootScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final t = context.tokens;
    final actions = TroubleshootActions(ref, l10n);
    final showPushTools =
        ref.watch(flavorProvider) == Flavor.dev &&
        ref.can(Permission.editFamilySettings);

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );

    return HomeFallbackBack(
      child: Scaffold(
        appBar: AppBar(
          leading: homeFallbackLeading(context),
          title: Text(l10n.notificationTroubleshootOpen),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  l10n.troubleshootIntro,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: t.textSecondary),
                ),
                const SizedBox(height: 12),
                const NotificationHealthCard(),
                heading(l10n.troubleshootDeliveryHeading),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_show_now'),
                  icon: Icons.notifications_active_outlined,
                  title: l10n.troubleshootShowNow,
                  subtitle: l10n.troubleshootShowNowHint,
                  onRun: actions.showNow,
                ),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_one_minute'),
                  icon: Icons.timer_outlined,
                  title: l10n.troubleshootInOneMinute,
                  subtitle: l10n.troubleshootInOneMinuteHint,
                  onRun: actions.inOneMinute,
                ),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_exact_alarm'),
                  icon: Icons.alarm_outlined,
                  title: l10n.troubleshootExactAlarm,
                  subtitle: l10n.troubleshootExactAlarmHint,
                  onRun: actions.exactAlarm,
                ),
                // The answer stays on the page (not only in a snackbar): it is
                // a fact the person reads, compares and keeps while tapping.
                _QuietHoursCheck(actions: actions),
                heading(l10n.troubleshootAppearanceHeading),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_samples'),
                  icon: Icons.volume_up_outlined,
                  title: l10n.troubleshootSamples,
                  subtitle: l10n.troubleshootSamplesHint,
                  onRun: actions.channelSamples,
                ),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_tap_routing'),
                  icon: Icons.touch_app_outlined,
                  title: l10n.troubleshootTapRouting,
                  subtitle: l10n.troubleshootTapRoutingHint,
                  onRun: actions.tapRouting,
                ),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_disabled_module'),
                  icon: Icons.block_outlined,
                  title: l10n.troubleshootDisabledModule,
                  subtitle: l10n.troubleshootDisabledModuleHint,
                  onRun: actions.disabledModule,
                ),
                heading(l10n.troubleshootSupportHeading),
                TroubleshootTestTile(
                  key: const ValueKey<String>('troubleshoot_copy_report'),
                  icon: Icons.copy_all_outlined,
                  title: l10n.troubleshootCopyReport,
                  subtitle: l10n.troubleshootCopyReportHint,
                  onRun: actions.copyReport,
                ),
                if (showPushTools) _PushTools(actions: actions),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The quiet-hours check: its answer stays on the page under the row.
///
/// A snackbar alone would hide the answer while the person reads the next
/// tile, so the last answer is rendered here as well (silenced or delivered).
class _QuietHoursCheck extends StatefulWidget {
  const _QuietHoursCheck({required this.actions});

  final TroubleshootActions actions;

  @override
  State<_QuietHoursCheck> createState() => _QuietHoursCheckState();
}

class _QuietHoursCheckState extends State<_QuietHoursCheck> {
  String? _answer;

  Future<String?> _run() async {
    final answer = await widget.actions.quietHours();
    if (mounted) setState(() => _answer = answer);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final answer = _answer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TroubleshootTestTile(
          key: const ValueKey<String>('troubleshoot_quiet_hours'),
          icon: Icons.bedtime_outlined,
          title: l10n.troubleshootQuiet,
          subtitle: l10n.troubleshootQuietHint,
          onRun: _run,
        ),
        if (answer != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.bedtime_outlined, size: 18, color: t.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    answer,
                    key: const ValueKey<String>('troubleshoot_quiet_answer'),
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: t.textPrimary),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Developer flavor, administrator only: copy this phone's push token, see
/// the last push received, and the four steps to send one from the Firebase
/// Console. The token is copied on request and never shown or put in a report.
class _PushTools extends ConsumerWidget {
  const _PushTools({required this.actions});

  final TroubleshootActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final formatters = ref.watch(appFormattersProvider);
    final last = ref.watch(pushDiagnosticsProvider).asData?.value;
    final received = last?.lastReceivedMessage?.toLocal();
    // Steps are numbered plainly (1., 2., …): formatters.number() groups
    // thousands, which would read "1,234." from step 1000 on.
    final steps = [
      l10n.troubleshootConsoleStep1,
      l10n.troubleshootConsoleStep2,
      l10n.troubleshootConsoleStep3,
      l10n.troubleshootConsoleStep4,
    ];
    return Column(
      key: const ValueKey<String>('troubleshoot_push_tools'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 4),
          child: Text(
            l10n.troubleshootPushTools,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        TroubleshootTestTile(
          key: const ValueKey<String>('troubleshoot_copy_token'),
          icon: Icons.key_outlined,
          title: l10n.troubleshootCopyToken,
          subtitle: l10n.troubleshootCopyTokenHint,
          onRun: actions.copyPushToken,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.mark_email_read_outlined),
          title: Text(l10n.notificationLastPushReceived),
          subtitle: Text(
            received == null
                ? l10n.notificationNever
                : '${formatters.fullDate(received)} · '
                      '${formatters.timeOfDay(received.hour * 60 + received.minute)}',
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.troubleshootConsoleTitle,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                // One Text per step, so each step is found as its own line.
                for (final (index, step) in steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${index + 1}. $step'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
