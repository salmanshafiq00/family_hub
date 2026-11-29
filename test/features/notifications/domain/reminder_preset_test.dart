import 'package:family_hub/core/notifications/domain/reminder_settings.dart';
import 'package:family_hub/features/notifications/domain/notification_settings_validator.dart';
import 'package:family_hub/features/notifications/domain/reminder_preset.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReminderPreset', () {
    test('each preset maps to its offsets', () {
      expect(ReminderPreset.light.offsetsMinutes, <int>[10]);
      expect(ReminderPreset.standard.offsetsMinutes, <int>[30]);
      expect(ReminderPreset.strong.offsetsMinutes, <int>[10, 30, 60]);
    });

    test('the standard preset is the recommended default', () {
      expect(
        ReminderPreset.standard.offsetsMinutes,
        ReminderSettings.recommendedOffsetsMinutes,
      );
      expect(
        ReminderPreset.matching(
          ReminderSettings.defaults().defaultOffsetsMinutes,
        ),
        ReminderPreset.standard,
      );
    });

    test('matching offsets show their preset', () {
      for (final preset in ReminderPreset.values) {
        expect(ReminderPreset.matching(preset.offsetsMinutes), preset);
      }
    });

    test('matching ignores the order of the offsets', () {
      expect(ReminderPreset.matching(<int>[60, 10, 30]), ReminderPreset.strong);
    });

    test('any other list is custom (null)', () {
      expect(ReminderPreset.matching(<int>[]), isNull);
      expect(ReminderPreset.matching(<int>[15]), isNull);
      expect(ReminderPreset.matching(<int>[10, 30]), isNull);
      expect(ReminderPreset.matching(<int>[10, 30, 60, 120]), isNull);
    });

    test('presets are ascending, unique and valid for the validator', () {
      for (final preset in ReminderPreset.values) {
        final offsets = preset.offsetsMinutes;
        expect(offsets, [...offsets]..sort());
        expect(offsets.toSet().length, offsets.length);
        expect(
          offsets.length,
          lessThanOrEqualTo(NotificationSettingsValidator.maxOffsets),
        );
        expect(offsets.every((m) => m >= 1 && m <= 1440), isTrue);
      }
    });

    test('presets are distinct from each other', () {
      final lists = ReminderPreset.values.map(
        (p) => p.offsetsMinutes.join(','),
      );
      expect(lists.toSet().length, ReminderPreset.values.length);
    });
  });
}
