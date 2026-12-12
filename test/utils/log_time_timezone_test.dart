import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/utils/app_clock.dart';
import 'package:openlogtool/utils/log_time.dart';

void main() {
  setUp(AppClock.instance.reset);
  tearDown(AppClock.instance.reset);

  test('fixed UTC offset formats and stores wall-clock input', () {
    AppClock.instance.followSystemTimeZone = false;
    AppClock.instance.fixedUtcOffsetMinutes = 8 * 60;

    final stored = normalizeLogTimeForStorage('2026-12-12 14:30');

    expect(stored, '2026-12-12T06:30:00.000Z');
    expect(formatLogTimeForDisplay(stored), '14:30');
    expect(formatLogTimeForInput(stored), '2026-12-12 14:30');
  });

  test('clock-only input uses the reference day in the selected zone', () {
    AppClock.instance.followSystemTimeZone = false;
    AppClock.instance.fixedUtcOffsetMinutes = 8 * 60;

    final stored = normalizeLogTimeForStorage(
      '23:15',
      reference: DateTime.utc(2026, 12, 12, 20),
    );

    // The reference is 2026-12-13 04:00 at UTC+08:00, so 23:15 local is
    // 15:15 UTC on the same calendar day.
    expect(stored, '2026-12-13T15:15:00.000Z');
    expect(formatLogTimeForInput(stored), '2026-12-13 23:15');
  });

  test('zoned timestamps ignore the display zone for storage', () {
    AppClock.instance.followSystemTimeZone = false;
    AppClock.instance.fixedUtcOffsetMinutes = -5 * 60;

    expect(
      normalizeLogTimeForStorage('2026-12-12T14:30:00+08:00'),
      '2026-12-12T06:30:00.000Z',
    );
    expect(
      formatLogTimeForDisplay('2026-12-12T14:30:00+08:00'),
      '01:30',
    );
  });

  test('full date and time input is validated', () {
    expect(isValidLogTimeInput('2026-12-12 14:30'), isTrue);
    expect(isValidLogTimeInput('2026-12-12T14:30:59Z'), isTrue);
    expect(isValidLogTimeInput('2026-02-30 10:00'), isFalse);
    expect(isValidLogTimeInput('14:60'), isFalse);
    expect(isValidLogTimeInput(''), isFalse);
    expect(isValidLogTimeInput('', allowEmpty: true), isTrue);
  });

  test('picker parses a typed time onto the fallback day', () {
    final picked = parseLogTimeForPicker(
      '08:15',
      fallback: DateTime(2026, 1, 2, 3, 4),
    );

    expect(picked, DateTime(2026, 1, 2, 8, 15));
    expect(
      parseLogTimeForPicker(
        '2026-05-06 07:08',
        fallback: DateTime(2026, 1, 2),
      ),
      DateTime(2026, 5, 6, 7, 8),
    );
  });

  test('NTP offset advances the captured automatic time', () {
    AppClock.instance.useNtpTime = true;
    AppClock.instance.ntpOffset = const Duration(seconds: 12);
    final expected = DateTime.now().toUtc().add(const Duration(seconds: 12));

    final captured = DateTime.parse(resolveLogTimeForSubmission(''))
        .toUtc()
        .difference(expected)
        .inSeconds
        .abs();

    expect(captured, lessThanOrEqualTo(1));
  });
}
