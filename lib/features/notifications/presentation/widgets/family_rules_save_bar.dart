import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/features/notifications/presentation/family_rules_state.dart';
import 'package:family_hub/shared/widgets/busy_button.dart';
import 'package:flutter/material.dart';

/// The sticky bar: the failure (or "needs internet") and the one Save button.
class FamilyRulesSaveBar extends StatelessWidget {
  const FamilyRulesSaveBar({
    required this.form,
    required this.onSave,
    super.key,
  });

  final FamilyRulesFormState form;
  final Future<bool> Function() onSave;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final message = form.failure == null
        ? null
        : (form.needsInternet
              ? l10n.errorNetwork
              : l10n.notificationSaveFailed);
    return Material(
      color: t.surfaceRaised,
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        form.needsInternet
                            ? Icons.cloud_off_rounded
                            : Icons.error_outline_rounded,
                        size: 18,
                        color: t.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          message,
                          key: const ValueKey<String>('rules_failure'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: t.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              BusyButton(
                key: const ValueKey<String>('rules_save'),
                label: l10n.actionSave,
                busy: form.saving,
                busyLabel: l10n.loadingSemantics,
                onPressed: form.isDirty ? () => onSave() : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
