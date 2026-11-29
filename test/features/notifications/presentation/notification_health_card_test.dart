import 'package:family_hub/app/theme/theme_builder.dart';
import 'package:family_hub/app/theme/theme_controller.dart'
    show sharedPreferencesProvider;
import 'package:family_hub/app/theme/theme_registry.dart';
import 'package:family_hub/core/localization/app_formatters.dart';
import 'package:family_hub/core/localization/generated/app_localizations.dart';
import 'package:family_hub/core/localization/generated/app_localizations_en.dart';
import 'package:family_hub/core/localization/l10n_ext.dart';
import 'package:family_hub/core/notifications/domain/push_diagnostics.dart';
import 'package:family_hub/core/notifications/domain/reminder_scheduler.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/notifications/presentation/notification_health_card.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/fake_reminder_scheduler.dart';

void main() {
  final en = AppLocalizationsEn();

  Future<ProviderContainer> pumpCard(
    WidgetTester tester,
    FakeReminderScheduler scheduler,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appFormattersProvider.overrideWithValue(
            const AppFormatters(languageCode: 'en', useBanglaDigits: false),
          ),
          currentFamilyIdProvider.overrideWithValue('fam_1'),
          reminderSchedulerProvider.overrideWithValue(scheduler),
          pushDiagnosticsProvider.overrideWith(
            (ref) => Stream.value(const PushDiagnostics()),
          ),
        ],
        child: MaterialApp(
          theme: buildThemeData(modernLightSpec),
          locale: const Locale('en'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: NotificationHealthCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(NotificationHealthCard)),
    );
  }

  testWidgets('everything fine says "All good" and lists no issue', (
    tester,
  ) async {
    await pumpCard(tester, FakeReminderScheduler());
    expect(find.text(en.notificationHealthAllGood), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('health_issue_permissionDenied')),
      findsNothing,
    );
  });

  testWidgets('denied permission shows one issue and Allow asks the phone', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler()
      ..permissionState = const NotificationPermissionState(
        granted: false,
        exactAlarmsAllowed: true,
      );
    await pumpCard(tester, scheduler);

    expect(find.text(en.notificationHealthNeedsAttention('1')), findsOneWidget);
    expect(find.text(en.notificationPermissionDenied), findsOneWidget);

    await tester.tap(find.text(en.notificationAllow));
    await tester.pumpAndSettle();
    expect(scheduler.requestNotificationsCalls, 1);
    expect(scheduler.requestExactAlarmsCalls, 0);
  });

  testWidgets('exact alarms off shows its own fix button', (tester) async {
    final scheduler = FakeReminderScheduler()
      ..permissionState = const NotificationPermissionState(
        granted: true,
        exactAlarmsAllowed: false,
      );
    await pumpCard(tester, scheduler);

    expect(find.text(en.notificationExactAlarmMissing), findsOneWidget);
    await tester.tap(find.text(en.notificationAllowExactAlarms));
    await tester.pumpAndSettle();
    expect(scheduler.requestExactAlarmsCalls, 1);
    expect(scheduler.requestNotificationsCalls, 0);
  });

  testWidgets('the fix refreshes the card once the phone says yes', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler()
      ..permissionState = const NotificationPermissionState(
        granted: false,
        exactAlarmsAllowed: true,
      );
    await pumpCard(tester, scheduler);
    scheduler.permissionState = const NotificationPermissionState(
      granted: true,
      exactAlarmsAllowed: true,
    );
    await tester.tap(find.text(en.notificationAllow));
    await tester.pumpAndSettle();
    expect(find.text(en.notificationHealthAllGood), findsOneWidget);
  });

  testWidgets('a reminder scheduling error is an issue with Retry', (
    tester,
  ) async {
    final container = await pumpCard(tester, FakeReminderScheduler());
    container
        .read(reminderDiagnosticsProvider.notifier)
        .recordError(StateError('x'), StackTrace.empty);
    await tester.pumpAndSettle();
    expect(find.text(en.notificationHealthSyncFailed), findsOneWidget);
    expect(find.text(en.actionRetry), findsOneWidget);
  });

  testWidgets('details hold battery, timezone and the push fact', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler();
    await pumpCard(tester, scheduler);
    await tester.tap(
      find.byKey(const ValueKey<String>('notification_health_details')),
    );
    await tester.pumpAndSettle();

    expect(find.text(en.notificationBatteryLabel), findsOneWidget);
    expect(find.text(en.notificationTimezone), findsOneWidget);
    // Free plan: push is stated as not set up, not as a problem.
    expect(find.text(en.notificationSenderUnavailable), findsOneWidget);

    await tester.tap(find.byTooltip(en.notificationOpenSettings));
    await tester.pump();
    expect(scheduler.batterySettingsCalls, 1);
  });
}
