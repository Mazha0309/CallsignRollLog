import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/providers/settings_provider.dart';
import 'package:openlogtool/services/ntp_client.dart';
import 'package:openlogtool/utils/app_clock.dart';
import 'package:openlogtool/utils/log_time.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(AppClock.instance.reset);
  tearDown(AppClock.instance.reset);

  test('time settings default to the system clock and system zone', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(systemFontsLoader: () async => []);
    await _waitForInitialLoad(settings);

    expect(settings.followSystemTimeZone, isTrue);
    expect(settings.timeSourceMode, TimeSourceMode.system);
    expect(settings.useNtpTime, isFalse);
    expect(settings.ntpServer, SettingsProvider.defaultNtpServer);
    expect(AppClock.instance.followSystemTimeZone, isTrue);
    expect(AppClock.instance.useNtpTime, isFalse);
    settings.dispose();
  });

  test('fixed offset is rounded, applied and restored', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(systemFontsLoader: () async => []);
    await _waitForInitialLoad(settings);

    await settings.setFixedUtcOffsetMinutes(337);

    expect(settings.fixedUtcOffsetMinutes, 330);
    expect(settings.effectiveTimeZoneLabel, 'UTC+05:30');
    expect(AppClock.instance.followSystemTimeZone, isFalse);
    expect(
      normalizeLogTimeForStorage('2026-01-01 12:00'),
      '2026-01-01T06:30:00.000Z',
    );
    settings.dispose();

    final restored = SettingsProvider(systemFontsLoader: () async => []);
    await _waitForInitialLoad(restored);
    expect(restored.fixedUtcOffsetMinutes, 330);
    expect(restored.followSystemTimeZone, isFalse);
    expect(AppClock.instance.fixedUtcOffsetMinutes, 330);
    restored.dispose();
  });

  test('UTC offsets are clamped to the supported range', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(systemFontsLoader: () async => []);
    await _waitForInitialLoad(settings);

    await settings.setFixedUtcOffsetMinutes(9999);
    expect(settings.fixedUtcOffsetMinutes, 840);

    await settings.setFixedUtcOffsetMinutes(-9999);
    expect(settings.fixedUtcOffsetMinutes, -720);
    settings.dispose();
  });

  test('NTP sync applies the measured offset', () async {
    SharedPreferences.setMockInitialValues({});
    String? requestedServer;
    final settings = SettingsProvider(
      systemFontsLoader: () async => [],
      ntpSyncLoader: (server) async {
        requestedServer = server;
        return NtpSyncResult(
          offset: const Duration(seconds: 4),
          roundTrip: const Duration(milliseconds: 40),
          serverTimeUtc: DateTime.utc(2026, 1, 1),
        );
      },
    );
    await _waitForInitialLoad(settings);

    await settings.setNtpServer('ntp.example.test');
    await settings.setUseNtpTime(true);
    await _waitForNtp(settings);

    expect(requestedServer, 'ntp.example.test');
    expect(settings.ntpError, isNull);
    expect(settings.ntpLastSyncAt, isNotNull);
    expect(settings.ntpOffset, const Duration(seconds: 4));
    expect(AppClock.instance.useNtpTime, isTrue);
    expect(AppClock.instance.ntpOffset, const Duration(seconds: 4));
    settings.dispose();
  });

  test('NTP failure keeps the system clock and reports the error', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(
      systemFontsLoader: () async => [],
      ntpSyncLoader: (_) async =>
          throw const NtpException('server unreachable'),
    );
    await _waitForInitialLoad(settings);

    await settings.setUseNtpTime(true);
    await _waitForNtp(settings);

    expect(settings.useNtpTime, isTrue);
    expect(settings.ntpError, contains('server unreachable'));
    expect(settings.ntpOffset, Duration.zero);
    expect(AppClock.instance.ntpOffset, Duration.zero);
    settings.dispose();
  });

  test('reset restores time defaults and removes stored keys', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider(systemFontsLoader: () async => []);
    await _waitForInitialLoad(settings);

    await settings.setFixedUtcOffsetMinutes(120);
    await settings.setNtpServer('time.example.test');
    await settings.resetToDefaults();

    expect(settings.followSystemTimeZone, isTrue);
    expect(settings.fixedUtcOffsetMinutes, 0);
    expect(settings.useNtpTime, isFalse);
    expect(settings.ntpServer, SettingsProvider.defaultNtpServer);
    expect(AppClock.instance.followSystemTimeZone, isTrue);
    expect(AppClock.instance.fixedUtcOffsetMinutes, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('timeZoneMode'), isFalse);
    expect(prefs.containsKey('fixedUtcOffsetMinutes'), isFalse);
    expect(prefs.containsKey('timeSourceMode'), isFalse);
    expect(prefs.containsKey('ntpServer'), isFalse);
    settings.dispose();
  });
}

Future<void> _waitForInitialLoad(SettingsProvider settings) {
  final completer = Completer<void>();
  void listener() {
    if (!completer.isCompleted) completer.complete();
  }

  settings.addListener(listener);
  return completer.future.timeout(const Duration(seconds: 10)).whenComplete(
        () => settings.removeListener(listener),
      );
}

Future<void> _waitForNtp(SettingsProvider settings) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (settings.ntpSyncing && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  if (settings.ntpSyncing) {
    throw TimeoutException('NTP sync did not finish');
  }
}
