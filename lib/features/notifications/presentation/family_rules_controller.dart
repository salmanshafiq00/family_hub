import 'package:family_hub/core/errors/app_failure.dart';
import 'package:family_hub/core/notifications/domain/notification_type.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/notifications/domain/notification_defaults.dart';
import 'package:family_hub/features/notifications/domain/notification_delivery_settings.dart';
import 'package:family_hub/features/notifications/presentation/family_rules_state.dart';
import 'package:family_hub/features/notifications/presentation/notification_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The page's editor state; auto-disposed with the screen so an abandoned
/// draft never survives a navigation.
final familyRulesEditorProvider =
    NotifierProvider.autoDispose<FamilyRulesController, FamilyRulesFormState>(
      FamilyRulesController.new,
    );

/// Holds an immutable draft of the two family notification documents and saves
/// them (NS-02).
///
/// They are separate documents, so [save] writes only the ones that changed,
/// one after the other, and stops at the first failure: what was already
/// written stays written and the page keeps the rest as unsaved. Permission is
/// checked by each use case (`manageNotificationDefaults` for the defaults,
/// `editFamilySettings` for delivery); the rules enforce both again.
class FamilyRulesController extends Notifier<FamilyRulesFormState> {
  @override
  FamilyRulesFormState build() {
    final familyId = ref.read(currentFamilyIdProvider);
    final defaults = familyId == null
        ? NotificationDefaults.defaults
        : ref.read(familyDefaultsProvider(familyId)).asData?.value ??
              NotificationDefaults.defaults;
    final delivery = familyId == null
        ? NotificationDeliverySettings.defaults()
        : ref.read(deliveryPolicyProvider(familyId)).asData?.value ??
              NotificationDeliverySettings.defaults();

    // While nothing is edited the page follows the server; once the user has
    // edits, only the "saved" side moves so the dirty comparison stays honest.
    if (familyId != null) {
      ref
        ..listen<AsyncValue<NotificationDefaults>>(
          familyDefaultsProvider(familyId),
          (_, next) {
            final value = next.asData?.value;
            if (value == null) return;
            state = state.copyWith(
              savedDefaults: value,
              defaults: state.defaultsDirty ? state.defaults : value,
            );
          },
        )
        ..listen<AsyncValue<NotificationDeliverySettings>>(
          deliveryPolicyProvider(familyId),
          (_, next) {
            final value = next.asData?.value;
            if (value == null) return;
            state = state.copyWith(
              savedDelivery: value,
              delivery: state.deliveryDirty ? state.delivery : value,
            );
          },
        );
    }

    return FamilyRulesFormState(
      defaults: defaults,
      savedDefaults: defaults,
      delivery: delivery,
      savedDelivery: delivery,
    );
  }

  // ── Edits ──────────────────────────────────────────────────────────────────

  void setDefaults(NotificationDefaults value) => state = state.copyWith(
    defaults: value,
    clearFailure: true,
    justSaved: false,
  );

  void setDelivery(NotificationDeliverySettings value) => state = state
      .copyWith(delivery: value, clearFailure: true, justSaved: false);

  /// Puts ONE category back to the recommended values. Nothing is written
  /// until Save. For chores this also resets the family reminder timings.
  ///
  /// Only the push-capable types get a mode: the scheduled and derived types
  /// are always Normal and are deliberately absent from the stored map, so
  /// writing them here would make the document look changed forever.
  void resetCategory(NotificationCategory category) {
    final recommended = NotificationDefaults.defaults;
    final modes = Map<String, DeliveryMode>.from(state.delivery.modes);
    for (final type in NotificationTypes.all) {
      if (type.category != category || !type.pushCapable) continue;
      modes[type.id] = type.recommendedMode;
    }
    final defaults = switch (category) {
      NotificationCategory.chores => state.defaults.copyWith(
        chores: recommended.chores,
        defaultOffsetsMinutes: recommended.defaultOffsetsMinutes,
        overdueEnabled: recommended.overdueEnabled,
        overdueAfterMinutes: recommended.overdueAfterMinutes,
        morningSummaryEnabled: recommended.morningSummaryEnabled,
        morningSummaryMinutes: recommended.morningSummaryMinutes,
      ),
      NotificationCategory.bazar => state.defaults.copyWith(
        bazar: recommended.bazar,
      ),
      NotificationCategory.family => state.defaults.copyWith(
        family: recommended.family,
      ),
    };
    state = state.copyWith(
      defaults: defaults,
      delivery: state.delivery.copyWith(modes: modes),
      clearFailure: true,
      justSaved: false,
    );
  }

  /// Throws the edits away and goes back to what the server has.
  void discard() => state = state.copyWith(
    defaults: state.savedDefaults,
    delivery: state.savedDelivery,
    clearFailure: true,
  );

  // ── Save ───────────────────────────────────────────────────────────────────

  /// Writes every changed document. Returns true when all of them succeeded.
  Future<bool> save() async {
    if (state.saving || !state.isDirty) return false;
    final uid = ref.read(currentUidProvider);
    final familyId = ref.read(currentFamilyIdProvider);
    if (uid == null || familyId == null) {
      state = state.copyWith(failure: const Unknown('no_session'));
      return false;
    }

    state = state.copyWith(saving: true, clearFailure: true, justSaved: false);
    try {
      if (state.defaultsDirty) {
        final result = await ref.read(updateNotificationDefaultsProvider)(
          actorUid: uid,
          familyId: familyId,
          settings: state.defaults,
        );
        final failure = result.failureOrNull;
        if (failure != null) return _fail(failure);
        state = state.copyWith(savedDefaults: state.defaults);
      }
      if (state.deliveryDirty) {
        final result = await ref.read(updateNotificationDeliveryProvider)(
          actorUid: uid,
          familyId: familyId,
          settings: state.delivery,
        );
        final failure = result.failureOrNull;
        if (failure != null) return _fail(failure);
        state = state.copyWith(savedDelivery: state.delivery);
      }
      state = state.copyWith(saving: false, justSaved: true);
      return true;
    } on Object catch (error) {
      return _fail(Unknown(error));
    }
  }

  bool _fail(AppFailure failure) {
    state = state.copyWith(saving: false, failure: failure);
    return false;
  }
}
