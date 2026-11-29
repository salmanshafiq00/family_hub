import 'package:family_hub/app/theme/app_tokens.dart';
import 'package:family_hub/core/localization/app_formatters.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/features/notifications/domain/reminder_preset.dart';
import 'package:flutter/material.dart';

/// Light / Standard / Strong / Custom, as one row of choice chips (NS-04).
///
/// The picker owns no state. [offsets] is the saved list: the chip of the
/// preset that equals it is selected, otherwise (or when [customOpen]) the
/// Custom chip is. A line under the chips spells out what the choice means in
/// minutes, so the preset names are never the only explanation.
class ReminderPresetPicker extends StatelessWidget {
  const ReminderPresetPicker({
    required this.offsets,
    required this.customOpen,
    required this.formatters,
    required this.onPreset,
    required this.onCustom,
    super.key,
  });

  final List<int> offsets;

  /// True while the custom offset chips are open.
  final bool customOpen;
  final AppFormatters formatters;
  final ValueChanged<ReminderPreset> onPreset;
  final VoidCallback onCustom;

  static String presetName(AppLocalizations l10n, ReminderPreset preset) =>
      switch (preset) {
        ReminderPreset.light => l10n.reminderPresetLight,
        ReminderPreset.standard => l10n.reminderPresetStandard,
        ReminderPreset.strong => l10n.reminderPresetStrong,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final matching = ReminderPreset.matching(offsets);
    final showingCustom = customOpen || matching == null;
    final sorted = [...offsets]..sort();
    final description = sorted.isEmpty
        ? l10n.reminderPresetAtDueOnly
        : l10n.reminderPresetSummary(sorted.map(formatters.number).join(', '));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.notificationDefaultOffsets,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final preset in ReminderPreset.values)
              ChoiceChip(
                key: ValueKey<String>('reminder_preset_${preset.name}'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                showCheckmark: true,
                selected: !showingCustom && matching == preset,
                label: Text(presetName(l10n, preset)),
                onSelected: (_) => onPreset(preset),
              ),
            ChoiceChip(
              key: const ValueKey<String>('reminder_preset_custom'),
              materialTapTargetSize: MaterialTapTargetSize.padded,
              showCheckmark: true,
              selected: showingCustom,
              label: Text(l10n.reminderPresetCustom),
              onSelected: (_) => onCustom(),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          description,
          key: const ValueKey<String>('reminder_preset_description'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textSecondary),
        ),
      ],
    );
  }
}
