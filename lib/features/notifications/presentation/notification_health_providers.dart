import 'package:family_hub/app/feature_flags.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/features/notifications/domain/notification_health.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The phone's notification health for the health card (NS-03).
///
/// It joins the three sources that used to be three cards: the platform
/// diagnostics (permission and exact alarm), the last reminder-scheduling
/// error and, only when push sending exists, the push token state.
final notificationHealthProvider = Provider<AsyncValue<NotificationHealth>>((
  ref,
) {
  final platform = ref.watch(reminderPlatformDiagnosticsProvider);
  final reminders = ref.watch(reminderDiagnosticsProvider);
  final push = ref.watch(pushDiagnosticsProvider).asData?.value;
  return platform.whenData(
    (diagnostics) => NotificationHealth.evaluate(
      NotificationHealthInput(
        permissionGranted: diagnostics.permissions.granted,
        exactAlarmsAllowed: diagnostics.permissions.exactAlarmsAllowed,
        pushBackendAvailable: FeatureFlags.pushBackend,
        syncError: reminders.lastError != null,
        pushTokenRegistered: push?.tokenRegistered ?? false,
        pushError: push?.lastError != null,
      ),
    ),
  );
});
