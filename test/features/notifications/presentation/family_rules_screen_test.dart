import 'package:family_hub/app/theme/theme_builder.dart';
import 'package:family_hub/app/theme/theme_controller.dart'
    show sharedPreferencesProvider;
import 'package:family_hub/app/theme/theme_registry.dart';
import 'package:family_hub/core/localization/app_formatters.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/generated/app_localizations_en.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/notification_type.dart';
import 'package:family_hub/core/permissions/permissions.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/family/presentation/permission_providers.dart';
import 'package:family_hub/features/notifications/presentation/family_rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/in_memory_notification_backend.dart';
import '../../chores/chores_test_helpers.dart';

void main() {
  final en = AppLocalizationsEn();

  Future<
    (
      InMemoryNotificationDefaultsRepository,
      InMemoryNotificationDeliveryRepository,
    )
  >
  pumpScreen(
    WidgetTester tester, {
    Role role = Role.admin,
    NotificationCategory? category,
    double width = 800,
    double scale = 1.0,
    String language = 'en',
    Widget? home,
  }) async {
    tester.view
      ..physicalSize = Size(width, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final defaults = InMemoryNotificationDefaultsRepository();
    final delivery = InMemoryNotificationDeliveryRepository();
    // The use cases ask this family port for the caller's role: alice is the
    // admin, bob a moderator, cara a plain member.
    final fixture = ChoresFixture();
    final uid = switch (role) {
      Role.admin => 'alice',
      Role.moderator => 'bob',
      _ => 'cara',
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appFormattersProvider.overrideWithValue(
            AppFormatters(
              languageCode: language,
              useBanglaDigits: language == 'bn',
            ),
          ),
          familyRepositoryProvider.overrideWithValue(fixture.families),
          currentFamilyIdProvider.overrideWithValue(ChoresFixture.familyId),
          currentUidProvider.overrideWithValue(uid),
          currentActorProvider.overrideWithValue(
            PermissionActor(uid: uid, role: role, isActive: true),
          ),
          permissionSettingsProvider.overrideWithValue(
            PermissionSettings.defaults,
          ),
          ...notificationTestOverrides(
            defaultsRepository: defaults,
            deliveryRepository: delivery,
          ),
        ],
        child: MaterialApp(
          theme: buildThemeData(modernLightSpec),
          locale: Locale(language),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: home ?? FamilyRulesScreen(initialCategory: category),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (defaults, delivery);
  }

  Finder saveButton() => find.descendant(
    of: find.byKey(const ValueKey<String>('rules_save')),
    matching: find.byType(FilledButton),
  );

  Finder segmentOf(String typeName, String label) => find.descendant(
    of: find.ancestor(of: find.text(typeName), matching: find.byType(Card)),
    matching: find.text(label),
  );

  testWidgets('a plain member sees an explanation, not the controls', (
    tester,
  ) async {
    await pumpScreen(tester, role: Role.member);
    expect(find.text(en.notificationRulesNotAllowed), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('rules_save')), findsNothing);
  });

  testWidgets('Chores is chosen by default and lists only chore types', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(find.text(en.notificationTypeSwapRequest), findsOneWidget);
    expect(find.text(en.notificationTypeContributionDue), findsNothing);
  });

  testWidgets('the category chips switch what the cards show', (tester) async {
    await pumpScreen(tester, category: NotificationCategory.bazar);
    expect(find.text(en.notificationTypeContributionDue), findsOneWidget);
    expect(find.text(en.notificationTypeSwapRequest), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('rules_category_chores')),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.notificationTypeSwapRequest), findsOneWidget);
    expect(find.text(en.notificationTypeContributionDue), findsNothing);
  });

  testWidgets('scheduled types stay locked to Normal with the explanation', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(find.text(en.notificationTypeLocked), findsWidgets);
  });

  testWidgets('Save is off until something changes', (tester) async {
    await pumpScreen(tester);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
  });

  testWidgets('an admin changes a delivery mode and Save writes only that', (
    tester,
  ) async {
    final (defaults, delivery) = await pumpScreen(tester);

    await tester.tap(
      segmentOf(en.notificationTypeSwapRequest, en.notificationNormal),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey<String>('rules_save')));
    await tester.pumpAndSettle();

    expect(delivery.saved?.modes['swap_request'], DeliveryMode.normal);
    expect(defaults.saved, isNull);
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
  });

  testWidgets('the master switch is saved to the defaults document', (
    tester,
  ) async {
    final (defaults, delivery) = await pumpScreen(tester);
    await tester.tap(find.byKey(const ValueKey<String>('rules_master')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('rules_save')));
    await tester.pumpAndSettle();

    expect(defaults.saved?.enabled, isFalse);
    expect(delivery.saved, isNull);
  });

  testWidgets('a manager edits defaults but sees delivery read-only', (
    tester,
  ) async {
    final (defaults, delivery) = await pumpScreen(tester, role: Role.moderator);
    expect(find.text(en.choresSettingsDeliveryAdminOnly), findsOneWidget);
    final buttons = tester.widgetList<SegmentedButton<DeliveryMode>>(
      find.byWidgetPredicate((w) => w is SegmentedButton<DeliveryMode>),
    );
    expect(buttons, isNotEmpty);
    for (final button in buttons) {
      expect(button.onSelectionChanged, isNull);
    }

    await tester.tap(find.byKey(const ValueKey<String>('rules_master')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('rules_save')));
    await tester.pumpAndSettle();
    expect(defaults.saved?.enabled, isFalse);
    expect(delivery.saved, isNull);
  });

  testWidgets('Reset to recommended puts the category back, unsaved', (
    tester,
  ) async {
    await pumpScreen(tester);

    // Switch the type away from its recommended mode first.
    final typeCard = find.ancestor(
      of: find.text(en.notificationTypeSwapRequest),
      matching: find.byType(Card),
    );
    await tester.ensureVisible(typeCard);
    await tester.pumpAndSettle();
    await tester.tap(
      segmentOf(en.notificationTypeSwapRequest, en.notificationNormal),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('rules_reset_category')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('rules_reset_category')),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);
  });

  testWidgets('leaving with unsaved changes asks first', (tester) async {
    await pumpScreen(
      tester,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const FamilyRulesScreen(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('rules_master')));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(en.notificationDiscardTitle), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('rules_discard_confirm')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FamilyRulesScreen), findsNothing);
  });

  group('layout', () {
    for (final language in <String>['en', 'bn']) {
      for (final scale in <double>[1.0, 2.0]) {
        testWidgets('$language at text scale $scale does not overflow', (
          tester,
        ) async {
          await pumpScreen(
            tester,
            width: 360,
            scale: scale,
            language: language,
          );
          for (final category in NotificationCategory.values) {
            // The chip row is pinned above the scroll view, so at a large text
            // scale it may sit beyond the window's edge: bring it into view
            // the way a person would before tapping it.
            final chip = find.byKey(
              ValueKey<String>('rules_category_${category.name}'),
            );
            await tester.ensureVisible(chip);
            await tester.tap(chip);
            await tester.pumpAndSettle();
            final list = find.byType(Scrollable).first;
            await tester.drag(list, const Offset(0, -400));
            await tester.pump();
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
