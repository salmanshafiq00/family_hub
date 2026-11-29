import 'package:family_hub/app/feature_flags.dart';
import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/notification_type.dart';
import 'package:family_hub/features/notifications/domain/notification_defaults.dart';
import 'package:family_hub/features/notifications/domain/notification_delivery_settings.dart';
import 'package:family_hub/features/notifications/presentation/widgets/delivery_type_list.dart';
import 'package:family_hub/features/notifications/presentation/widgets/quiet_hours_section.dart';
import 'package:family_hub/features/notifications/presentation/widgets/summary_section.dart';
import 'package:family_hub/features/notifications/presentation/widgets/timings_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The localized name of one notification category.
String notificationCategoryName(
  AppLocalizations l10n,
  NotificationCategory category,
) => switch (category) {
  NotificationCategory.chores => l10n.notificationCategoryChores,
  NotificationCategory.bazar => l10n.notificationCategoryBazar,
  NotificationCategory.family => l10n.notificationCategoryFamily,
};

/// A rounded card the sections of the rules page sit in.
class RulesCard extends StatelessWidget {
  const RulesCard({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(t.radiusMd),
          boxShadow: t.elevation1,
        ),
        // The transparent Material lets the switches inside paint their ink
        // on this card.
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The on/off switch of the selected category, and for chores the family
/// default timings (offsets, overdue, morning summary).
class CategoryDefaultsCard extends ConsumerWidget {
  const CategoryDefaultsCard({
    required this.category,
    required this.defaults,
    required this.onChanged,
    super.key,
  });

  final NotificationCategory category;
  final NotificationDefaults defaults;
  final ValueChanged<NotificationDefaults> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final name = notificationCategoryName(l10n, category);
    final enabled = switch (category) {
      NotificationCategory.chores => defaults.chores,
      NotificationCategory.bazar => defaults.bazar,
      NotificationCategory.family => defaults.family,
    };
    final reminder = defaults.toReminderSettings();
    return RulesCard(
      title: name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const ValueKey<String>('rules_category_enabled'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.notificationRulesCategorySwitch(name)),
            value: enabled,
            onChanged: (value) => onChanged(switch (category) {
              NotificationCategory.chores => defaults.copyWith(chores: value),
              NotificationCategory.bazar => defaults.copyWith(bazar: value),
              NotificationCategory.family => defaults.copyWith(family: value),
            }),
          ),
          if (category == NotificationCategory.chores && enabled) ...[
            const Divider(),
            TimingsSection(
              settings: reminder,
              formatters: ref.watch(appFormattersProvider),
              onChanged: (next) => onChanged(
                defaults.copyWith(
                  defaultOffsetsMinutes: next.defaultOffsetsMinutes,
                  overdueEnabled: next.overdueEnabled,
                  overdueAfterMinutes: next.overdueAfterMinutes,
                ),
              ),
            ),
            SummarySection(
              summary: reminder.morningSummary,
              onChanged: (next) => onChanged(
                defaults.copyWith(
                  morningSummaryEnabled: next.enabled,
                  morningSummaryMinutes: next.minutes,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Quiet hours: one family default for every category.
class QuietDefaultsCard extends StatelessWidget {
  const QuietDefaultsCard({
    required this.defaults,
    required this.onChanged,
    super.key,
  });

  final NotificationDefaults defaults;
  final ValueChanged<NotificationDefaults> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RulesCard(
      title: l10n.notificationRulesQuietTitle,
      child: QuietHoursSection(
        quiet: defaults.toReminderSettings().quiet,
        onChanged: (next) => onChanged(
          defaults.copyWith(
            quietEnabled: next.enabled,
            quietStartMinutes: next.startMinutes,
            quietEndMinutes: next.endMinutes,
          ),
        ),
      ),
    );
  }
}

/// Normal or Push per notification type of the selected category.
///
/// Only administrators may change delivery; a manager sees it read-only with
/// the reason. Scheduled and derived types stay locked to Normal (the list
/// shows the existing explanation).
class DeliveryRulesCard extends StatelessWidget {
  const DeliveryRulesCard({
    required this.category,
    required this.delivery,
    required this.canEdit,
    required this.onChanged,
    super.key,
  });

  final NotificationCategory category;
  final NotificationDeliverySettings delivery;
  final bool canEdit;
  final ValueChanged<NotificationDeliverySettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final pushMaster = FeatureFlags.pushBackend && delivery.pushEnabled;
    return RulesCard(
      title: l10n.notificationDeliveryTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!FeatureFlags.pushBackend)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _InfoBox(text: l10n.notificationSenderSparkHint),
            ),
          if (!canEdit)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                l10n.choresSettingsDeliveryAdminOnly,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textSecondary),
              ),
            ),
          SwitchListTile(
            key: const ValueKey<String>('rules_push_master'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.notificationAllowPush),
            subtitle: Text(
              FeatureFlags.pushBackend
                  ? l10n.notificationMasterExplanation
                  : l10n.notificationSenderUnavailable,
            ),
            value: pushMaster,
            onChanged: FeatureFlags.pushBackend && canEdit
                ? (value) => onChanged(delivery.copyWith(pushEnabled: value))
                : null,
          ),
          const SizedBox(height: 8),
          DeliveryTypeList(
            settings: delivery,
            category: category,
            pushMasterEnabled: pushMaster,
            enabled: canEdit,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surfaceSunken,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: t.info, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
