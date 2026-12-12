/// Enumerates how the application decides which wall-clock zone to show.
enum TimeZoneMode {
  /// Follow the operating system's current time zone.
  system,

  /// Always use [AppClock.fixedUtcOffsetMinutes].
  fixed,
}

/// Enumerates where the current instant comes from.
enum TimeSourceMode {
  /// Use the device clock.
  system,

  /// Use an offset measured against an NTP server.
  ntp,
}

/// Process-wide clock used by log time formatting and submission.
///
/// Settings are owned by `SettingsProvider`, but log timestamps are formatted
/// from pure helpers and widgets that do not have a `BuildContext`. Mirroring
/// the few relevant values here keeps those helpers synchronous. The values
/// always describe a single instant; only the presentation zone changes.
class AppClock {
  AppClock._();

  static final AppClock instance = AppClock._();

  bool followSystemTimeZone = true;
  int fixedUtcOffsetMinutes = 0;
  bool useNtpTime = false;

  /// Measured `server - device` offset. Positive means the device is behind.
  Duration ntpOffset = Duration.zero;

  int get effectiveUtcOffsetMinutes => followSystemTimeZone
      ? DateTime.now().timeZoneOffset.inMinutes
      : fixedUtcOffsetMinutes;

  String get displayZoneLabel => formatUtcOffset(effectiveUtcOffsetMinutes);
  String get systemZoneLabel =>
      formatUtcOffset(DateTime.now().timeZoneOffset.inMinutes);

  /// Current instant honouring the NTP offset when enabled.
  ///
  /// The returned [DateTime] keeps the device's local representation so that
  /// existing callers using `.toUtc()` continue to produce a correct instant.
  DateTime now() {
    final deviceNow = DateTime.now();
    return useNtpTime ? deviceNow.add(ntpOffset) : deviceNow;
  }

  /// Converts an instant to the wall-clock zone selected for display.
  DateTime toDisplayZone(DateTime instant) {
    final utc = instant.isUtc ? instant : instant.toUtc();
    if (followSystemTimeZone) return utc.toLocal();
    return utc.add(Duration(minutes: fixedUtcOffsetMinutes));
  }

  /// Converts a wall-clock value in the selected display zone to a UTC instant.
  DateTime wallClockToUtc(DateTime wallClock) {
    if (followSystemTimeZone) {
      return DateTime(
        wallClock.year,
        wallClock.month,
        wallClock.day,
        wallClock.hour,
        wallClock.minute,
        wallClock.second,
        wallClock.millisecond,
        wallClock.microsecond,
      ).toUtc();
    }
    return DateTime.utc(
      wallClock.year,
      wallClock.month,
      wallClock.day,
      wallClock.hour,
      wallClock.minute,
      wallClock.second,
      wallClock.millisecond,
      wallClock.microsecond,
    ).subtract(Duration(minutes: fixedUtcOffsetMinutes));
  }

  /// Restores the defaults. Used by settings reset and tests.
  void reset() {
    followSystemTimeZone = true;
    fixedUtcOffsetMinutes = 0;
    useNtpTime = false;
    ntpOffset = Duration.zero;
  }
}

/// Formats a UTC offset in minutes as `UTC+08:00` / `UTC-03:30`.
String formatUtcOffset(int minutes) {
  final sign = minutes < 0 ? '-' : '+';
  final absolute = minutes.abs();
  final hours = (absolute ~/ 60).toString().padLeft(2, '0');
  final remainder = (absolute % 60).toString().padLeft(2, '0');
  return 'UTC$sign$hours:$remainder';
}
