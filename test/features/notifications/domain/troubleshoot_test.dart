import 'package:family_hub/core/notifications/domain/notification_tap_router.dart';
import 'package:family_hub/core/notifications/domain/reminder_settings.dart';
import 'package:family_hub/features/notifications/domain/troubleshoot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isInQuietHours', () {
    const night = QuietHours(
      enabled: true,
      startMinutes: 1380,
      endMinutes: 360,
    );
    const day = QuietHours(enabled: true, startMinutes: 600, endMinutes: 840);

    test('a window that crosses midnight wraps', () {
      expect(isInQuietHours(night, 1380), isTrue); // start is inclusive
      expect(isInQuietHours(night, 0), isTrue);
      expect(isInQuietHours(night, 359), isTrue);
      expect(isInQuietHours(night, 360), isFalse); // end is exclusive
      expect(isInQuietHours(night, 720), isFalse);
      expect(isInQuietHours(night, 1379), isFalse);
    });

    test('a same-day window does not wrap', () {
      expect(isInQuietHours(day, 599), isFalse);
      expect(isInQuietHours(day, 600), isTrue);
      expect(isInQuietHours(day, 839), isTrue);
      expect(isInQuietHours(day, 840), isFalse);
    });

    test('disabled or invalid quiet hours never silence', () {
      expect(isInQuietHours(night.copyWith(enabled: false), 0), isFalse);
      expect(
        isInQuietHours(
          const QuietHours(enabled: true, startMinutes: 60, endMinutes: 60),
          60,
        ),
        isFalse,
      );
    });
  });

  group('tap routing samples', () {
    test('every sample is an allowed route', () {
      for (final route in kTapRouteSamples) {
        expect(
          NotificationTapRouter.resolve(
            route,
            choresEnabled: true,
            bazarEnabled: true,
          ),
          route,
          reason: route,
        );
      }
    });

    test('a link into a switched-off module opens Home', () {
      expect(disabledModuleOpensHome(), isTrue);
    });
  });

  group('TroubleshootReport', () {
    const input = TroubleshootReportInput(
      permissionGranted: true,
      exactAlarmsAllowed: false,
      timezone: 'Asia/Dhaka',
      androidSdk: 34,
      pendingCount: 7,
      lastError: 'boom',
      flavor: 'dev',
    );

    test('lists the facts the plan asks for', () {
      final text = TroubleshootReport.build(input);
      expect(text, contains('Android SDK: 34'));
      expect(text, contains('Notification permission: granted'));
      expect(text, contains('Exact alarms: not allowed'));
      expect(text, contains('Battery optimization: unknown'));
      expect(text, contains('Pending reminders: 7'));
      expect(text, contains('Family timezone: Asia/Dhaka'));
      expect(text, contains('Last error: boom'));
    });

    test('says "none" and "unknown" instead of leaving gaps', () {
      final text = TroubleshootReport.build(
        const TroubleshootReportInput(
          permissionGranted: false,
          exactAlarmsAllowed: true,
          timezone: 'Asia/Dhaka',
        ),
      );
      expect(text, contains('Android SDK: unknown'));
      expect(text, contains('Pending reminders: unknown'));
      expect(text, contains('Next reminder (UTC): none'));
      expect(text, contains('Last error: none'));
    });

    test('has no way to carry a push token', () {
      // The input has no token field at all; the text never says "token".
      expect(
        TroubleshootReport.build(input).toLowerCase(),
        isNot(contains('token')),
      );
    });

    test('prints the next reminder as UTC', () {
      final text = TroubleshootReport.build(
        TroubleshootReportInput(
          permissionGranted: true,
          exactAlarmsAllowed: true,
          timezone: 'Asia/Dhaka',
          nextFireAtUtc: DateTime.utc(2026, 11, 30, 3, 30),
        ),
      );
      expect(text, contains('2026-11-30T03:30:00.000Z'));
    });
  });
}
