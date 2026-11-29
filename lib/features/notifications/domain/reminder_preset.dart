/// One-tap reminder styles (NS-04).
///
/// A preset is only a shortcut over the existing "remind me N minutes before"
/// list: nothing new is stored. The member's saved value stays a list of
/// offsets, and [ReminderPreset.matching] turns that list back into a preset
/// name (or `null`, which the page shows as "Custom").
///
/// The offsets below are PLACEHOLDERS for the owner to tune. The order is
/// always ascending, the same order the settings validator and the chips keep.
enum ReminderPreset {
  /// One quiet reminder shortly before the chore is due.
  light(<int>[10]),

  /// The recommended default: one reminder half an hour before.
  standard(<int>[30]),

  /// Three reminders, for the chores that must not be missed.
  strong(<int>[10, 30, 60]);

  const ReminderPreset(this.offsetsMinutes);

  /// "Minutes before due" this preset fills in. Ascending, no duplicates.
  final List<int> offsetsMinutes;

  /// The preset whose offsets equal [offsets] (same values, any order), or
  /// `null` when the list is a custom one.
  static ReminderPreset? matching(List<int> offsets) {
    final sorted = [...offsets]..sort();
    for (final preset in values) {
      if (_same(preset.offsetsMinutes, sorted)) return preset;
    }
    return null;
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
