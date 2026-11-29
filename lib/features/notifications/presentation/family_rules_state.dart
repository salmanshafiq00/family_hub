import 'package:family_hub/core/errors/app_failure.dart';
import 'package:family_hub/core/notifications/domain/notification_type.dart';
import 'package:family_hub/features/notifications/domain/notification_defaults.dart';
import 'package:family_hub/features/notifications/domain/notification_delivery_settings.dart';

/// What the family notification rules page holds while it is open (NS-02).
///
/// The two family-level documents (`notificationDefaults` and the delivery
/// policy) are edited together and saved with ONE button; the `saved*` fields
/// are what the server has, so "unsaved changes" is one value comparison per
/// document.
final class FamilyRulesFormState {
  const FamilyRulesFormState({
    required this.defaults,
    required this.savedDefaults,
    required this.delivery,
    required this.savedDelivery,
    this.saving = false,
    this.failure,
    this.justSaved = false,
  });

  final NotificationDefaults defaults;
  final NotificationDefaults savedDefaults;
  final NotificationDeliverySettings delivery;
  final NotificationDeliverySettings savedDelivery;
  final bool saving;

  /// The last save failure; shown inline, never rolled into a silent retry.
  final AppFailure? failure;

  /// True right after a successful save (a snackbar shows once).
  final bool justSaved;

  bool get defaultsDirty => defaults != savedDefaults;

  bool get deliveryDirty => delivery != savedDelivery;

  bool get isDirty => defaultsDirty || deliveryDirty;

  /// True when [category] has unsaved edits (the chip shows a dot).
  ///
  /// The master switch and quiet hours apply to every category, so they light
  /// all three chips.
  bool isCategoryDirty(NotificationCategory category) {
    final a = defaults;
    final b = savedDefaults;
    if (a.enabled != b.enabled ||
        a.quietEnabled != b.quietEnabled ||
        a.quietStartMinutes != b.quietStartMinutes ||
        a.quietEndMinutes != b.quietEndMinutes) {
      return true;
    }
    for (final type in NotificationTypes.all) {
      if (type.category != category) continue;
      final current = delivery.modes[type.id] ?? type.recommendedMode;
      final stored = savedDelivery.modes[type.id] ?? type.recommendedMode;
      if (current != stored) return true;
    }
    if (delivery.pushEnabled != savedDelivery.pushEnabled) return true;
    return switch (category) {
      NotificationCategory.chores =>
        a.chores != b.chores ||
            !_sameInts(a.defaultOffsetsMinutes, b.defaultOffsetsMinutes) ||
            a.overdueEnabled != b.overdueEnabled ||
            a.overdueAfterMinutes != b.overdueAfterMinutes ||
            a.morningSummaryEnabled != b.morningSummaryEnabled ||
            a.morningSummaryMinutes != b.morningSummaryMinutes,
      NotificationCategory.bazar => a.bazar != b.bazar,
      NotificationCategory.family => a.family != b.family,
    };
  }

  /// True when the failure is "no connection": the page shows the dedicated
  /// "needs internet" text because these writes need the server.
  bool get needsInternet => failure is Network;

  FamilyRulesFormState copyWith({
    NotificationDefaults? defaults,
    NotificationDefaults? savedDefaults,
    NotificationDeliverySettings? delivery,
    NotificationDeliverySettings? savedDelivery,
    bool? saving,
    AppFailure? failure,
    bool? justSaved,
    bool clearFailure = false,
  }) => FamilyRulesFormState(
    defaults: defaults ?? this.defaults,
    savedDefaults: savedDefaults ?? this.savedDefaults,
    delivery: delivery ?? this.delivery,
    savedDelivery: savedDelivery ?? this.savedDelivery,
    saving: saving ?? this.saving,
    failure: clearFailure ? null : (failure ?? this.failure),
    justSaved: justSaved ?? this.justSaved,
  );
}

bool _sameInts(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
