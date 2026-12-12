import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/l10n/l10n.dart';
import 'package:openlogtool/providers/settings_provider.dart';
import 'package:openlogtool/services/ntp_client.dart';
import 'package:openlogtool/utils/app_clock.dart';
import 'package:openlogtool/widgets/settings/time_settings.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppClock.instance.reset();
  });

  tearDown(AppClock.instance.reset);

  testWidgets('shows the UTC offset picker when leaving the system zone',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final settings = SettingsProvider(
      systemFontsLoader: () async => [],
      ntpSyncLoader: (_) async => NtpSyncResult(
        offset: const Duration(seconds: 1),
        roundTrip: const Duration(milliseconds: 20),
        serverTimeUtc: DateTime.utc(2026, 1, 1),
      ),
    );
    addTearDown(settings.dispose);

    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('timezone-offset-select')), findsNothing);

    await tester.tap(
      find.byKey(const Key('timezone-follow-system-switch')),
    );
    await tester.pumpAndSettle();

    expect(settings.followSystemTimeZone, isFalse);
    expect(find.byKey(const Key('timezone-offset-select')), findsOneWidget);
  });

  testWidgets('NTP switch syncs through the injected loader', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final settings = SettingsProvider(
      systemFontsLoader: () async => [],
      ntpSyncLoader: (_) async => NtpSyncResult(
        offset: const Duration(seconds: 3),
        roundTrip: const Duration(milliseconds: 20),
        serverTimeUtc: DateTime.utc(2026, 1, 1),
      ),
    );
    addTearDown(settings.dispose);

    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('time-source-ntp-switch')));
    await tester.pumpAndSettle();

    expect(settings.useNtpTime, isTrue);
    expect(settings.ntpOffset, const Duration(seconds: 3));
    expect(find.textContaining('上次同步'), findsOneWidget);

    await settings.setUseNtpTime(false);
    await tester.pump();
  });
}

Widget _app(SettingsProvider settings) => ChangeNotifierProvider.value(
      value: settings,
      child: const MaterialApp(
        locale: Locale('zh', 'CN'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: TimeSettings(cardPadding: 16),
          ),
        ),
      ),
    );
