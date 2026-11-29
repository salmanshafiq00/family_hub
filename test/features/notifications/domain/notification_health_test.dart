import 'package:family_hub/features/notifications/domain/notification_health.dart';
import 'package:flutter_test/flutter_test.dart';

NotificationHealthInput _input({
  bool permission = true,
  bool exact = true,
  bool backend = false,
  bool syncError = false,
  bool token = false,
  bool pushError = false,
}) => NotificationHealthInput(
  permissionGranted: permission,
  exactAlarmsAllowed: exact,
  pushBackendAvailable: backend,
  syncError: syncError,
  pushTokenRegistered: token,
  pushError: pushError,
);

void main() {
  group('NotificationHealth.evaluate', () {
    test('everything fine (and no push sender) is all good', () {
      final health = NotificationHealth.evaluate(_input());
      expect(health.isHealthy, isTrue);
      expect(health.attentionCount, 0);
    });

    test('no push token is NOT a problem while push is not set up', () {
      final health = NotificationHealth.evaluate(_input(token: false));
      expect(health.isHealthy, isTrue);
    });

    test('denied permission is one issue', () {
      final health = NotificationHealth.evaluate(_input(permission: false));
      expect(health.issues, [NotificationHealthIssue.permissionDenied]);
    });

    test('exact alarms off is one issue', () {
      final health = NotificationHealth.evaluate(_input(exact: false));
      expect(health.issues, [NotificationHealthIssue.exactAlarmMissing]);
    });

    test('with permission denied the exact-alarm issue is not added', () {
      final health = NotificationHealth.evaluate(
        _input(permission: false, exact: false),
      );
      expect(health.issues, [NotificationHealthIssue.permissionDenied]);
    });

    test('a scheduling error is an issue', () {
      final health = NotificationHealth.evaluate(_input(syncError: true));
      expect(health.issues, [NotificationHealthIssue.syncFailed]);
    });

    test('with push set up, a missing token and a failed push are issues', () {
      final health = NotificationHealth.evaluate(
        _input(backend: true, token: false, pushError: true),
      );
      expect(health.issues, [
        NotificationHealthIssue.pushTokenMissing,
        NotificationHealthIssue.pushFailed,
      ]);
    });

    test('with push set up and a token, there is no push issue', () {
      final health = NotificationHealth.evaluate(
        _input(backend: true, token: true),
      );
      expect(health.isHealthy, isTrue);
    });

    test('issues come in a stable order and are counted', () {
      final health = NotificationHealth.evaluate(
        _input(exact: false, syncError: true, backend: true),
      );
      expect(health.issues, [
        NotificationHealthIssue.exactAlarmMissing,
        NotificationHealthIssue.syncFailed,
        NotificationHealthIssue.pushTokenMissing,
      ]);
      expect(health.attentionCount, 3);
    });

    test('the issue list cannot be changed by the caller', () {
      final health = NotificationHealth.evaluate(_input(syncError: true));
      expect(
        () => health.issues.add(NotificationHealthIssue.pushFailed),
        throwsUnsupportedError,
      );
    });
  });
}
