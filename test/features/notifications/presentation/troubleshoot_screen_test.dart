import 'package:family_hub/app/flavor.dart';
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
import 'package:family_hub/core/notifications/domain/reminder_scheduler.dart';
import 'package:family_hub/core/notifications/domain/reminder_settings.dart';
import 'package:family_hub/core/notifications/presentation/push_providers.dart';
import 'package:family_hub/core/permissions/permissions.dart';
import 'package:family_hub/features/family/domain/member_role.dart';
import 'package:family_hub/features/family/presentation/family_providers.dart';
import 'package:family_hub/features/family/presentation/membership_providers.dart';
import 'package:family_hub/features/family/presentation/permission_providers.dart';
import 'package:family_hub/features/notifications/domain/troubleshoot.dart';
import 'package:family_hub/features/notifications/presentation/reminder_providers.dart';
import 'package:family_hub/features/notifications/presentation/troubleshoot_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/fake_reminder_scheduler.dart';
import '../../../support/in_memory_notification_backend.dart';

void main() {
  final en = AppLocalizationsEn();

  Future<void> pumpScreen(
    WidgetTester tester, {
    required FakeReminderScheduler scheduler,
    Flavor flavor = Flavor.dev,
    Role role = Role.admin,
    double width = 800,
    double scale = 1.0,
    ReminderSettings? reminders,
  }) async {
    tester.view
      ..physicalSize = Size(width, 3200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final memberRole = switch (role) {
      Role.admin => MemberRole.admin,
      Role.moderator => MemberRole.moderator,
      Role.member => MemberRole.member,
    };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          flavorProvider.overrideWithValue(flavor),
          appFormattersProvider.overrideWithValue(
            const AppFormatters(languageCode: 'en', useBanglaDigits: false),
          ),
          currentFamilyIdProvider.overrideWithValue('fam_1'),
          currentUidProvider.overrideWithValue('user_1'),
          // `ref.can(...)` resolves the role through the membership stream, so
          // the harness gives the signed-in member a real role and not only an
          // actor value.
          membershipRepositoryProvider.overrideWithValue(
            activeMembershipRepository(familyId: 'fam_1', role: memberRole),
          ),
          currentActorProvider.overrideWithValue(
            PermissionActor(uid: 'user_1', role: role, isActive: true),
          ),
          permissionSettingsProvider.overrideWithValue(
            PermissionSettings.defaults,
          ),
          reminderSchedulerProvider.overrideWithValue(scheduler),
          pushDiagnosticsProvider.overrideWith(
            (ref) => Stream.value(const PushDiagnostics()),
          ),
          ...notificationTestOverrides(
            // The page resolves the member's settings even when a test does not
            // care about them, so the quiet-hours check always has an answer.
            reminders: reminders ?? ReminderSettings(),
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const TroubleshootScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> run(WidgetTester tester, String key) async {
    final tile = find.byKey(ValueKey<String>(key));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  testWidgets('Show now displays one notification immediately', (tester) async {
    final scheduler = FakeReminderScheduler();
    await pumpScreen(tester, scheduler: scheduler);
    await run(tester, 'troubleshoot_show_now');
    expect(scheduler.shown, hasLength(1));
    expect(scheduler.scheduled, isEmpty);
  });

  testWidgets('In 1 minute schedules one reminder about 60 seconds ahead', (
    tester,
  ) async {
    final scheduler = FakeReminderScheduler();
    await pumpScreen(tester, scheduler: scheduler);
    final before = DateTime.now().toUtc();
    await run(tester, 'troubleshoot_one_minute');
    expect(scheduler.scheduled, hasLength(1));
    final at = scheduler.scheduled.single.scheduledAt;
    expect(at.difference(before).inSeconds, inInclusiveRange(55, 65));
    expect(find.text(en.troubleshootInOneMinuteScheduled), findsOneWidget);
  });

  testWidgets('the exact-alarm test reports exact or inexact', (tester) async {
    final scheduler = FakeReminderScheduler();
    await pumpScreen(tester, scheduler: scheduler);
    await run(tester, 'troubleshoot_exact_alarm');
    expect(find.text(en.troubleshootExactResultExact), findsOneWidget);

    scheduler.permissionState = const NotificationPermissionState(
      granted: true,
      exactAlarmsAllowed: false,
    );
    await run(tester, 'troubleshoot_exact_alarm');
    expect(find.text(en.troubleshootExactResultInexact), findsOneWidget);
  });

  testWidgets('one sample per channel uses all five channels', (tester) async {
    final scheduler = FakeReminderScheduler();
    await pumpScreen(tester, scheduler: scheduler);
    await run(tester, 'troubleshoot_samples');
    expect(scheduler.shown.map((n) => n.channelId).toSet(), {
      NotificationChannelId.choresDue,
      NotificationChannelId.choresOverdue,
      NotificationChannelId.dailySummary,
      NotificationChannelId.bazar,
      NotificationChannelId.family,
    });
    expect(scheduler.shown.map((n) => n.id).toSet(), hasLength(5));
  });

  testWidgets('tap routing sends one sample per allowed route', (tester) async {
    final scheduler = FakeReminderScheduler();
    await pumpScreen(tester, scheduler: scheduler);
    await run(tester, 'troubleshoot_tap_routing');
    expect(scheduler.shown.map((n) => n.payload).toList(), kTapRouteSamples);
  });

  testWidgets('the disabled-module check passes', (tester) async {
    await pumpScreen(tester, scheduler: FakeReminderScheduler());
    await run(tester, 'troubleshoot_disabled_module');
    expect(find.text(en.troubleshootDisabledModuleOk), findsOneWidget);
  });

  testWidgets('the quiet-hours check answers one way or the other', (
    tester,
  ) async {
    await pumpScreen(tester, scheduler: FakeReminderScheduler());
    await run(tester, 'troubleshoot_quiet_hours');
    final answer = find.byKey(
      const ValueKey<String>('troubleshoot_quiet_answer'),
    );
    expect(answer, findsOneWidget);
    expect(
      tester.widget<Text>(answer).data,
      anyOf(en.troubleshootQuietSilenced, en.troubleshootQuietDelivered),
    );
  });

  testWidgets('quiet hours ON says the reminder would be silenced', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      scheduler: FakeReminderScheduler(),
      reminders: ReminderSettings(
        quietEnabled: true,
        quietStartMinutes: 0,
        quietEndMinutes: 1439,
      ),
    );
    await run(tester, 'troubleshoot_quiet_hours');
    expect(find.text(en.troubleshootQuietSilenced), findsOneWidget);
  });

  testWidgets('quiet hours OFF says the reminder would be delivered', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      scheduler: FakeReminderScheduler(),
      reminders: ReminderSettings(quietEnabled: false),
    );
    await run(tester, 'troubleshoot_quiet_hours');
    expect(find.text(en.troubleshootQuietDelivered), findsOneWidget);
  });

  testWidgets('Copy report copies text and never a token', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpScreen(tester, scheduler: FakeReminderScheduler());
    await run(tester, 'troubleshoot_copy_report');

    expect(copied, isNotNull);
    expect(copied, contains('Notification permission: granted'));
    expect(copied!.toLowerCase(), isNot(contains('token')));
    expect(find.text(en.troubleshootReportCopied), findsOneWidget);
  });

  group('push tools', () {
    testWidgets('shown in the dev flavor to an admin', (tester) async {
      await pumpScreen(tester, scheduler: FakeReminderScheduler());
      expect(
        find.byKey(const ValueKey<String>('troubleshoot_push_tools')),
        findsOneWidget,
      );
      // Each step is rendered as "4. <text>", so match the sentence, not the
      // whole line. The list is long, so bring the last step into view first.
      final lastStep = find.textContaining(en.troubleshootConsoleStep4);
      await tester.ensureVisible(lastStep);
      await tester.pump();
      expect(lastStep, findsOneWidget);
    });

    testWidgets('hidden in the prod flavor', (tester) async {
      await pumpScreen(
        tester,
        scheduler: FakeReminderScheduler(),
        flavor: Flavor.prod,
      );
      expect(
        find.byKey(const ValueKey<String>('troubleshoot_push_tools')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('troubleshoot_copy_token')),
        findsNothing,
      );
    });

    testWidgets('hidden from a plain member even in dev', (tester) async {
      await pumpScreen(
        tester,
        scheduler: FakeReminderScheduler(),
        role: Role.member,
      );
      expect(
        find.byKey(const ValueKey<String>('troubleshoot_push_tools')),
        findsNothing,
      );
    });
  });

  group('layout', () {
    for (final scale in <double>[1.0, 2.0]) {
      testWidgets('does not overflow at text scale $scale', (tester) async {
        await pumpScreen(
          tester,
          scheduler: FakeReminderScheduler(),
          width: 360,
          scale: scale,
        );
        for (var i = 0; i < 4; i++) {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -700),
          );
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}
