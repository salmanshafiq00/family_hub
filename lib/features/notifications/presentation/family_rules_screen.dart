import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/errors/app_failure.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/notification_type.dart';
import 'package:family_hub/core/permissions/permission.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/family/presentation/permission_providers.dart';
import 'package:family_hub/features/notifications/presentation/family_rules_controller.dart';
import 'package:family_hub/features/notifications/presentation/family_rules_state.dart';
import 'package:family_hub/features/notifications/presentation/notification_providers.dart';
import 'package:family_hub/features/notifications/presentation/widgets/family_rules_save_bar.dart';
import 'package:family_hub/features/notifications/presentation/widgets/family_rules_sections.dart';
import 'package:family_hub/shared/widgets/empty_state.dart';
import 'package:family_hub/shared/widgets/error_view.dart';
import 'package:family_hub/shared/widgets/home_fallback_back.dart';
import 'package:family_hub/shared/widgets/loading_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Family notification rules (NS-02), for administrators and managers.
///
/// One page replaces the old chore-settings Reminders and Delivery tabs, the
/// delivery admin screen and the "Family defaults" block of the personal page.
/// A category chip row (Chores / Bazar / Family) picks what the cards below
/// show, and ONE Save writes the two family documents that changed. Opening it
/// from chore settings preselects Chores.
class FamilyRulesScreen extends ConsumerStatefulWidget {
  const FamilyRulesScreen({this.initialCategory, super.key});

  final NotificationCategory? initialCategory;

  @override
  ConsumerState<FamilyRulesScreen> createState() => _FamilyRulesScreenState();
}

class _FamilyRulesScreenState extends ConsumerState<FamilyRulesScreen> {
  late NotificationCategory _category =
      widget.initialCategory ?? NotificationCategory.chores;
  bool _confirmingBack = false;

  Future<bool> _confirmDiscard() async {
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.notificationDiscardTitle),
        content: Text(l10n.notificationDiscardMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            key: const ValueKey<String>('rules_discard_confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.actionDiscard),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final canManage = ref.can(Permission.manageNotificationDefaults);
    final canManageDelivery = ref.can(Permission.editFamilySettings);
    final familyId = ref.watch(currentFamilyIdProvider);

    // A plain member who reaches this route (a stale link) sees an explanation
    // instead of the controls; the router and the rules refuse them as well.
    if (!canManage || familyId == null) {
      return HomeFallbackBack(
        child: Scaffold(
          appBar: AppBar(
            leading: homeFallbackLeading(context),
            title: Text(l10n.notificationFamilyRulesTitle),
          ),
          body: EmptyState(
            icon: Icons.lock_outline_rounded,
            title: l10n.notificationRulesNotAllowed,
          ),
        ),
      );
    }

    final defaultsAsync = ref.watch(familyDefaultsProvider(familyId));
    final deliveryAsync = ref.watch(deliveryPolicyProvider(familyId));
    if (!defaultsAsync.hasValue || !deliveryAsync.hasValue) {
      final hasError = defaultsAsync.hasError || deliveryAsync.hasError;
      final failure = defaultsAsync.error ?? deliveryAsync.error;
      return HomeFallbackBack(
        child: Scaffold(
          appBar: AppBar(
            leading: homeFallbackLeading(context),
            title: Text(l10n.notificationFamilyRulesTitle),
          ),
          body: hasError
              ? Center(
                  child: ErrorView(
                    message: failure is Network
                        ? l10n.errorNetwork
                        : l10n.errorUnknown,
                    onRetry: () {
                      ref
                        ..invalidate(familyDefaultsProvider(familyId))
                        ..invalidate(deliveryPolicyProvider(familyId));
                    },
                  ),
                )
              : const LoadingView(),
        ),
      );
    }

    final form = ref.watch(familyRulesEditorProvider);
    final controller = ref.read(familyRulesEditorProvider.notifier);
    ref.listen<bool>(familyRulesEditorProvider.select((s) => s.justSaved), (
      _,
      saved,
    ) {
      if (saved) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.notificationRulesSaved)));
      }
    });

    return PopScope(
      canPop: !form.isDirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _confirmingBack) return;
        _confirmingBack = true;
        final leave = await _confirmDiscard();
        _confirmingBack = false;
        if (leave && context.mounted) {
          controller.discard();
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.notificationFamilyRulesTitle)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The chips stay pinned above the scroll view: they choose what
                // the cards below show, so they must stay reachable however far
                // the person has scrolled.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _CategoryChips(
                    selected: _category,
                    form: form,
                    onSelected: (category) =>
                        setState(() => _category = category),
                  ),
                ),
                // A plain Column inside the scroll view (not a lazy list), so
                // every section is built and can be revealed with ensureVisible.
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l10n.notificationFamilyRulesIntro,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: context.tokens.textSecondary),
                        ),
                        SwitchListTile(
                          key: const ValueKey<String>('rules_master'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.notificationAllEnabled),
                          subtitle: Text(l10n.notificationMasterExplanation),
                          value: form.defaults.enabled,
                          onChanged: (value) => controller.setDefaults(
                            form.defaults.copyWith(enabled: value),
                          ),
                        ),
                        CategoryDefaultsCard(
                          category: _category,
                          defaults: form.defaults,
                          onChanged: controller.setDefaults,
                        ),
                        DeliveryRulesCard(
                          category: _category,
                          delivery: form.delivery,
                          canEdit: canManageDelivery,
                          onChanged: controller.setDelivery,
                        ),
                        QuietDefaultsCard(
                          defaults: form.defaults,
                          onChanged: controller.setDefaults,
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            key: const ValueKey<String>('rules_reset_category'),
                            onPressed: () =>
                                controller.resetCategory(_category),
                            child: Text(l10n.notificationResetRecommended),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: FamilyRulesSaveBar(
          form: form,
          onSave: controller.save,
        ),
      ),
    );
  }
}

/// Chores / Bazar / Family. A dot marks a category with unsaved edits (the
/// Save button also turns on, so the dot is never the only signal).
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.selected,
    required this.form,
    required this.onSelected,
  });

  final NotificationCategory selected;
  final FamilyRulesFormState form;
  final ValueChanged<NotificationCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final category in NotificationCategory.values)
          ChoiceChip(
            key: ValueKey<String>('rules_category_${category.name}'),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            selected: category == selected,
            showCheckmark: true,
            label: Badge(
              isLabelVisible: form.isCategoryDirty(category),
              backgroundColor: t.accent,
              child: Text(notificationCategoryName(l10n, category)),
            ),
            onSelected: (_) => onSelected(category),
          ),
      ],
    );
  }
}
