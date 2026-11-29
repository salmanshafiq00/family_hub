import 'package:family_hub/core/errors/app_failure.dart';
import 'package:family_hub/core/notifications/domain/notification_type.dart';
import 'package:family_hub/features/notifications/domain/notification_defaults.dart';
import 'package:family_hub/features/notifications/domain/notification_delivery_settings.dart';
import 'package:family_hub/features/notifications/presentation/family_rules_state.dart';
import 'package:flutter_test/flutter_test.dart';

FamilyRulesFormState _clean() {
  final defaults = NotificationDefaults.defaults;
  final delivery = NotificationDeliverySettings.defaults();
  return FamilyRulesFormState(
    defaults: defaults,
    savedDefaults: defaults,
    delivery: delivery,
    savedDelivery: delivery,
  );
}

void main() {
  test('a fresh state is clean in every category', () {
    final state = _clean();
    expect(state.isDirty, isFalse);
    for (final category in NotificationCategory.values) {
      expect(state.isCategoryDirty(category), isFalse);
    }
  });

  test('a chores timing edit dirties only Chores', () {
    final state = _clean().copyWith(
      defaults: NotificationDefaults.defaults.copyWith(
        defaultOffsetsMinutes: const <int>[10, 30],
      ),
    );
    expect(state.defaultsDirty, isTrue);
    expect(state.deliveryDirty, isFalse);
    expect(state.isCategoryDirty(NotificationCategory.chores), isTrue);
    expect(state.isCategoryDirty(NotificationCategory.bazar), isFalse);
    expect(state.isCategoryDirty(NotificationCategory.family), isFalse);
  });

  test('a Bazar category switch dirties only Bazar', () {
    final state = _clean().copyWith(
      defaults: NotificationDefaults.defaults.copyWith(bazar: false),
    );
    expect(state.isCategoryDirty(NotificationCategory.bazar), isTrue);
    expect(state.isCategoryDirty(NotificationCategory.chores), isFalse);
  });

  test('the master switch and quiet hours dirty every category', () {
    final master = _clean().copyWith(
      defaults: NotificationDefaults.defaults.copyWith(enabled: false),
    );
    final quiet = _clean().copyWith(
      defaults: NotificationDefaults.defaults.copyWith(quietEnabled: false),
    );
    for (final state in [master, quiet]) {
      for (final category in NotificationCategory.values) {
        expect(state.isCategoryDirty(category), isTrue);
      }
    }
  });

  test('a delivery change dirties only the category of that type', () {
    final modes = Map<String, DeliveryMode>.from(
      NotificationDeliverySettings.defaults().modes,
    )..['swap_request'] = DeliveryMode.normal;
    final state = _clean().copyWith(
      delivery: NotificationDeliverySettings.defaults().copyWith(modes: modes),
    );
    expect(state.deliveryDirty, isTrue);
    expect(state.defaultsDirty, isFalse);
    expect(state.isCategoryDirty(NotificationCategory.chores), isTrue);
    expect(state.isCategoryDirty(NotificationCategory.bazar), isFalse);
  });

  test('a missing mode means the recommended one (not dirty)', () {
    final state = _clean().copyWith(
      delivery: NotificationDeliverySettings(),
      savedDelivery: NotificationDeliverySettings.defaults(),
    );
    // `{}` and the defaults spell the same modes for every type.
    for (final category in NotificationCategory.values) {
      expect(state.isCategoryDirty(category), isFalse);
    }
  });

  test('needsInternet is true only for a Network failure', () {
    expect(_clean().needsInternet, isFalse);
    expect(_clean().copyWith(failure: const Network()).needsInternet, isTrue);
    expect(
      _clean().copyWith(failure: const Unknown('x')).needsInternet,
      isFalse,
    );
  });

  test('clearFailure removes the failure', () {
    final failed = _clean().copyWith(failure: const Network());
    expect(failed.copyWith(clearFailure: true).failure, isNull);
  });
}
