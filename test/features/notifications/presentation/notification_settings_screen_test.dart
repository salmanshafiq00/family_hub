import 'package:family_hub/app/routing/app_routes.dart';
import 'package:family_hub/app/theme/theme_builder.dart';
import 'package:family_hub/app/theme/theme_controller.dart'
    show sharedPreferencesProvider;
import 'package:family_hub/app/theme/theme_registry.dart';
import 'package:family_hub/core/localization/app_formatters.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/generated/app_localizations_en.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/planned_notification.dart';
import 'package:family_hub/core/notifications/domain/push_diagnostics.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/core/permissions/permissions.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/family/presentation/permission_providers.dart';
import 'package:family_hub/features/notifications/domain/notification_defaults.dart';
import 'package:family_hub/features/notifications/domain/reminder_preset.dart';
import 'package:family_hub/features/notifications/presentation/notification_providers.dart';
import 'package:family_hub/features/notifications/presentation/notification_settings_screen.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/in_memory_notification_backend.dart';

void main() {
  final en = AppLocalizationsEn();

  Future<ProviderContainer> pumpScreen(
    WidgetTester tester, {
    required Role role,
    List<PlannedNotification> plan = const <PlannedNotification>[],
    NotificationDefaults? familyDefaults,
    FakeReminderScheduler? scheduler,
    double width = 800,
    double scale = 1.0,
    String language = 'en',
  }) async {
    tester.view
      ..physicalSize = Size(width, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final defaultsRepo = InMemoryNotificationDefaultsRepository();
    if (familyDefaults != null) defaultsRepo.defaults = familyDefaults;

    final router = GoRouter(
      initialLocation: AppRoutes.notificationSettings,
      routes: [
        GoRoute(
          path: AppRoutes.notificationSettings,
          builder: (_, _) => const NotificationSettingsScreen(),
        ),
        GoRoute(
          path: AppRoutes.notificationFamilyRules,
          builder: (_, _) => const Scaffold(body: Text('RULES')),
        ),
        GoRoute(
          path: AppRoutes.notificationTroubleshoot,
          builder: (_, _) => const Scaffold(body: Text('TROUBLESHOOT')),
        ),
        GoRoute(
          path: AppRoutes.remindersHelp,
          builder: (_, _) => const Scaffold(body: Text('HELP')),
        ),
      ],
    );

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
          currentFamilyIdProvider.overrideWithValue('fam_1'),
          currentUidProvider.overrideWithValue('user_1'),
          currentActorProvider.overrideWithValue(
            PermissionActor(uid: 'user_1', role: role, isActive: true),
          ),
          permissionSettingsProvider.overrideWithValue(
            PermissionSettings.defaults,
          ),
          reminderSchedulerProvider.overrideWithValue(
            scheduler ?? FakeReminderScheduler(),
          ),
          reminderPlanProvider.overrideWithValue(
            AsyncData<List<PlannedNotification>>(plan),
          ),
          pushDiagnosticsProvider.overrideWith(
            (ref) => Stream.value(const PushDiagnostics()),
          ),
          ...notificationTestOverrides(defaultsRepository: defaultsRepo),
        ],
        child: MaterialApp.router(
          routerConfig: router,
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
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(NotificationSettingsScreen)),
    );
  }

  PlannedNotification planned(int index, PlannedNotificationKind kind) =>
      PlannedNotification(
        id: index,
        kind: kind,
        scheduledAt: DateTime.utc(2030, 1, 1, 6 + index),
        title: 'Reminder $index',
        body: 'body',
        payload: '/chores/today',
        refId: 'r$index',
        channelId: NotificationChannelId.choresDue,
      );

  group('page structure', () {
    testWidgets('has the health card first, then the master switch', (
      tester,
    ) async {
      await pumpScreen(tester, role: Role.member);
      final card = tester.getTopLeft(
        find.byKey(const ValueKey<String>('notification_health_card')),
      );
      final master = tester.getTopLeft(
        find.byKey(const Key('notifications_master')),
      );
      expect(card.dy, lessThan(master.dy));
    });

    testWidgets('the old permission banner and push card are gone', (
      tester,
    ) async {
      await pumpScreen(tester, role: Role.admin);
      expect(
        find.byKey(const Key('family_notification_defaults')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_chores_settings_link')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('notification_delivery_admin_link')),
        findsNothing,
      );
      expect(find.byKey(const Key('notification_test')), findsNothing);
    });

    testWidgets('push on this phone is disabled with the Spark explanation', (
      tester,
    ) async {
      await pumpScreen(tester, role: Role.member);
      final tile = tester.widget<SwitchListTile>(
        find.byKey(const Key('notifications_push_member')),
      );
      expect(tile.onChanged, isNull);
      expect(find.text(en.notificationSenderSparkHint), findsWidgets);
    });
  });

  group('links', () {
    testWidgets('an admin sees the family rules link and opens it', (
      tester,
    ) async {
      await pumpScreen(tester, role: Role.admin);
      final link = find.byKey(const Key('notification_family_rules_link'));
      await tester.scrollUntilVisible(link, 300);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('RULES'), findsOneWidget);
    });

    testWidgets('a plain member does not see the family rules link', (
      tester,
    ) async {
      await pumpScreen(tester, role: Role.member);
      expect(
        find.byKey(const Key('notification_family_rules_link')),
        findsNothing,
      );
    });

    testWidgets('Troubleshoot and test opens its own page', (tester) async {
      await pumpScreen(tester, role: Role.member);
      final link = find.byKey(const Key('notification_troubleshoot_link'));
      await tester.scrollUntilVisible(link, 300);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('TROUBLESHOOT'), findsOneWidget);
    });
  });

  group('reminder presets', () {
    testWidgets('the family default (30 min) shows Standard selected', (
      tester,
    ) async {
      await pumpScreen(tester, role: Role.member);
      final standard = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey<String>('reminder_preset_standard')),
      );
      expect(standard.selected, isTrue);
      expect(
        find.byKey(const ValueKey<String>('reminder_preset_custom')),
        findsOneWidget,
      );
      // Custom chips are hidden while a preset is chosen.
      expect(find.byKey(const Key('notification_offset_5')), findsNothing);
      // The overdue switch stays on the page.
      expect(find.byKey(const Key('notifications_overdue')), findsOneWidget);
    });

    testWidgets('tapping a preset saves exactly its offsets', (tester) async {
      final container = await pumpScreen(tester, role: Role.member);
      await tester.tap(
        find.byKey(const ValueKey<String>('reminder_preset_strong')),
      );
      await tester.pumpAndSettle();

      final saved = container.read(memberPrefsProvider);
      expect(
        saved.reminderOverrides.defaultOffsetsMinutesOverride,
        ReminderPreset.strong.offsetsMinutes,
      );
      final strong = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey<String>('reminder_preset_strong')),
      );
      expect(strong.selected, isTrue);
    });

    testWidgets('Custom opens the existing offset chips', (tester) async {
      await pumpScreen(tester, role: Role.member);
      await tester.tap(
        find.byKey(const ValueKey<String>('reminder_preset_custom')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notification_offset_5')), findsOneWidget);
      final custom = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey<String>('reminder_preset_custom')),
      );
      expect(custom.selected, isTrue);
    });

    testWidgets('offsets that match no preset open on Custom', (tester) async {
      await pumpScreen(
        tester,
        role: Role.member,
        familyDefaults: NotificationDefaults.defaults.copyWith(
          defaultOffsetsMinutes: const <int>[5, 20],
        ),
      );
      final custom = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey<String>('reminder_preset_custom')),
      );
      expect(custom.selected, isTrue);
      expect(find.byKey(const Key('notification_offset_5')), findsOneWidget);
    });

    testWidgets('the description spells out the minutes', (tester) async {
      await pumpScreen(tester, role: Role.member);
      expect(find.text(en.reminderPresetSummary('30')), findsOneWidget);
    });
  });

  group('upcoming reminders', () {
    testWidgets('an empty plan says so', (tester) async {
      await pumpScreen(tester, role: Role.member);
      expect(
        find.byKey(const ValueKey<String>('upcoming_reminders_empty')),
        findsOneWidget,
      );
    });

    testWidgets('shows only the next five, each with a reason', (tester) async {
      await pumpScreen(
        tester,
        role: Role.member,
        plan: [
          for (var i = 0; i < 8; i++)
            planned(i, PlannedNotificationKind.before),
        ],
      );
      for (var i = 0; i < 5; i++) {
        final tile = find.byKey(ValueKey<String>('upcoming_reminder_$i'));
        await tester.scrollUntilVisible(tile, 200);
        expect(tile, findsOneWidget);
      }
      expect(
        find.byKey(const ValueKey<String>('upcoming_reminder_5')),
        findsNothing,
      );
      expect(find.text('Reminder 5'), findsNothing);
      expect(find.textContaining(en.upcomingWhyBefore), findsWidgets);
    });
  });

  group('layout', () {
    for (final language in <String>['en', 'bn']) {
      for (final scale in <double>[1.0, 2.0]) {
        testWidgets('$language at text scale $scale does not overflow', (
          tester,
        ) async {
          await pumpScreen(
            tester,
            role: Role.admin,
            language: language,
            scale: scale,
            width: 360,
            plan: [planned(0, PlannedNotificationKind.due)],
          );
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -600),
          );
          await tester.pump();
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -900),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
