import 'package:family_hub/app/feature_flags.dart';
import 'package:family_hub/app/routing/app_routes.dart';
import 'package:family_hub/core/errors/app_failure.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/delivery_policy.dart';
import 'package:family_hub/core/notifications/domain/reminder_settings.dart';
import 'package:family_hub/core/permissions/permission.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/family/presentation/permission_providers.dart';
import 'package:family_hub/features/notifications/domain/member_notification_prefs.dart';
import 'package:family_hub/features/notifications/domain/reminder_preset.dart';
import 'package:family_hub/features/notifications/domain/notification_defaults.dart';
import 'package:family_hub/features/notifications/presentation/notification_providers.dart';
import 'package:family_hub/features/notifications/presentation/notification_health_card.dart';
import 'package:family_hub/features/notifications/presentation/widgets/category_section.dart';
import 'package:family_hub/features/notifications/presentation/widgets/quiet_hours_section.dart';
import 'package:family_hub/features/notifications/presentation/widgets/summary_section.dart';
import 'package:family_hub/features/notifications/presentation/widgets/reminder_preset_picker.dart';
import 'package:family_hub/features/notifications/presentation/widgets/timings_section.dart';
import 'package:family_hub/features/notifications/presentation/widgets/upcoming_reminders_list.dart';
import 'package:family_hub/shared/widgets/error_view.dart';
import 'package:family_hub/shared/widgets/loading_view.dart';
import 'package:family_hub/shared/widgets/home_fallback_back.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

part 'notification_settings_screen_parts.dart';

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  bool _saving = false;
  bool _customOpen = false;

  Future<void> _savePrefs(MemberNotificationPrefs prefs) async {
    final familyId = ref.read(currentFamilyIdProvider);
    final defaultsAsync = familyId == null
        ? null
        : ref.read(familyDefaultsProvider(familyId));
    if (familyId != null && defaultsAsync?.hasValue != true) return;
    final defaults =
        defaultsAsync?.requireValue ?? NotificationDefaults.defaults;
    setState(() => _saving = true);
    final result = await ref
        .read(memberPrefsProvider.notifier)
        .save(prefs: prefs, familyDefaults: defaults);
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.failureOrNull != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.notificationSaveFailed)),
      );
    }
  }

  /// A preset is a shortcut over the offsets list: it fills them in, nothing
  /// else is stored.
  Future<void> _applyPreset(
    ReminderPreset preset,
    ReminderSettings settings,
    MemberNotificationPrefs member,
  ) async {
    setState(() => _customOpen = false);
    if (_sameInts(preset.offsetsMinutes, settings.defaultOffsetsMinutes)) {
      return;
    }
    await _savePrefs(
      member.copyWith(
        reminderOverrides: member.reminderOverrides.copyWith(
          defaultOffsetsMinutes: preset.offsetsMinutes,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final familyId = ref.watch(currentFamilyIdProvider);
    final member = ref.watch(memberPrefsProvider);
    final settingsAsync = ref.watch(reminderSettingsProvider);
    final canManageRules = ref.can(Permission.manageNotificationDefaults);

    return HomeFallbackBack(
      child: Scaffold(
        appBar: AppBar(
          leading: homeFallbackLeading(context),
          title: Text(l10n.notificationSettingsTitle),
          actions: [
            IconButton(
              tooltip: l10n.notificationHelpTitle,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => context.push(AppRoutes.remindersHelp),
              icon: const Icon(Icons.help_outline),
            ),
          ],
        ),
        body: settingsAsync.when(
          loading: () => const LoadingView(),
          error: (failure, _) => Center(
            child: ErrorView(
              message: failure is Network
                  ? l10n.errorNetwork
                  : l10n.errorUnknown,
              onRetry: familyId == null
                  ? null
                  : () => ref.invalidate(familyDefaultsProvider(familyId)),
            ),
          ),
          // Switches and explanations stay readable on a wide screen instead
          // of stretching their whole width (P4-24).
          data: (settings) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const NotificationHealthCard(),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    key: const Key('notifications_master'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.notificationAllEnabled),
                    subtitle: Text(l10n.notificationMasterExplanation),
                    value: settings.globalEnabled,
                    onChanged: _saving
                        ? null
                        : (value) => _savePrefs(
                            member.copyWith(
                              reminderOverrides: member.reminderOverrides
                                  .copyWith(globalEnabled: value),
                            ),
                          ),
                  ),
                  CategorySection(
                    settings: settings,
                    onChanged: (next) => _savePrefs(
                      member.copyWith(
                        reminderOverrides: member.reminderOverrides.copyWith(
                          choresEnabled:
                              next.choresEnabled != settings.choresEnabled
                              ? next.choresEnabled
                              : null,
                          bazarEnabled:
                              next.bazarEnabled != settings.bazarEnabled
                              ? next.bazarEnabled
                              : null,
                          familyEnabled:
                              next.familyEnabled != settings.familyEnabled
                              ? next.familyEnabled
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const Divider(),
                  ReminderPresetPicker(
                    offsets: settings.defaultOffsetsMinutes,
                    customOpen: _customOpen,
                    formatters: ref.watch(appFormattersProvider),
                    onPreset: (preset) =>
                        _applyPreset(preset, settings, member),
                    onCustom: () => setState(() => _customOpen = true),
                  ),
                  _TimingsBlock(
                    settings: settings,
                    showOffsets:
                        _customOpen ||
                        ReminderPreset.matching(
                              settings.defaultOffsetsMinutes,
                            ) ==
                            null,
                    onChanged: (next) => _savePrefs(
                      member.copyWith(
                        reminderOverrides: member.reminderOverrides.copyWith(
                          defaultOffsetsMinutes:
                              _sameInts(
                                next.defaultOffsetsMinutes,
                                settings.defaultOffsetsMinutes,
                              )
                              ? null
                              : next.defaultOffsetsMinutes,
                          overdueEnabled:
                              next.overdueEnabled != settings.overdueEnabled
                              ? next.overdueEnabled
                              : null,
                        ),
                      ),
                    ),
                  ),
                  SummarySection(
                    summary: settings.morningSummary,
                    onChanged: (next) {
                      final current = settings.morningSummary;
                      _savePrefs(
                        member.copyWith(
                          reminderOverrides: member.reminderOverrides.copyWith(
                            morningSummaryEnabled:
                                next.enabled != current.enabled
                                ? next.enabled
                                : null,
                            morningSummaryMinutes:
                                next.minutes != current.minutes
                                ? next.minutes
                                : null,
                          ),
                        ),
                      );
                    },
                  ),
                  QuietHoursSection(
                    quiet: settings.quiet,
                    onChanged: (next) {
                      final current = settings.quiet;
                      _savePrefs(
                        member.copyWith(
                          reminderOverrides: member.reminderOverrides.copyWith(
                            quietEnabled: next.enabled != current.enabled
                                ? next.enabled
                                : null,
                            quietStartMinutes:
                                next.startMinutes != current.startMinutes
                                ? next.startMinutes
                                : null,
                            quietEndMinutes:
                                next.endMinutes != current.endMinutes
                                ? next.endMinutes
                                : null,
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(),
                  const UpcomingRemindersList(),
                  const Divider(),
                  SwitchListTile(
                    key: const Key('notifications_push_member'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.notificationPushOnPhone),
                    subtitle: Text(
                      FeatureFlags.pushBackend
                          ? _effectivePushReason(context, ref, member)
                          : l10n.notificationSenderSparkHint,
                    ),
                    value: member.pushEnabled,
                    onChanged: FeatureFlags.pushBackend && !_saving
                        ? (value) =>
                              _savePrefs(member.copyWith(pushEnabled: value))
                        : null,
                  ),
                  if (canManageRules)
                    ListTile(
                      key: const Key('notification_family_rules_link'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.rule_rounded),
                      title: Text(l10n.notificationFamilyRulesTitle),
                      subtitle: Text(l10n.notificationFamilyRulesLinkSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          context.push(AppRoutes.notificationFamilyRules),
                    ),
                  ListTile(
                    key: const Key('notification_troubleshoot_link'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.build_circle_outlined),
                    title: Text(l10n.notificationTroubleshootOpen),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        context.push(AppRoutes.notificationTroubleshoot),
                  ),
                  TextButton(
                    key: const Key('notification_use_family_defaults'),
                    onPressed: _saving
                        ? null
                        : () => _savePrefs(
                            MemberNotificationPrefs.defaults.copyWith(
                              pushEnabled: member.pushEnabled,
                            ),
                          ),
                    child: Text(l10n.notificationUseFamilyDefaults),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
