import 'package:openlogtool/utils/app_clock.dart';

/// Resolves the value captured by one save operation.
///
/// A manual clock value remains editable as `HH:mm`. An empty field is
/// represented by one canonical UTC timestamp so local, online collaboration,
/// and offline-queue paths all retain the same second-precision instant.
String resolveLogTimeForSubmission(
  String value, {
  DateTime? capturedAt,
}) {
  final normalized = value.trim();
  if (normalized.isNotEmpty) return normalized;
  return (capturedAt ?? AppClock.instance.now()).toUtc().toIso8601String();
}

/// Converts a user-entered time into the canonical UTC timestamp stored by the
/// database.
///
/// Accepted inputs are:
/// * `HH:mm[:ss]` — a wall-clock time on the reference day;
/// * `yyyy-MM-dd HH:mm[:ss]` — a wall-clock date and time in the selected
///   display zone;
/// * an ISO 8601 timestamp with `Z` or a numeric offset.
String normalizeLogTimeForStorage(
  String value, {
  DateTime? reference,
}) {
  final normalized = value.trim();

  final zonedTimestamp = _tryParseZonedTimestamp(normalized);
  if (zonedTimestamp != null) {
    return zonedTimestamp.toUtc().toIso8601String();
  }

  final wallClockDateTime = _tryParseWallClockDateTime(normalized);
  if (wallClockDateTime != null) {
    return AppClock.instance
        .wallClockToUtc(wallClockDateTime)
        .toUtc()
        .toIso8601String();
  }

  final clockTime = _tryParseClockTime(normalized);
  if (clockTime != null) {
    final displayReference =
        AppClock.instance.toDisplayZone(reference ?? AppClock.instance.now());
    final wallClock = DateTime(
      displayReference.year,
      displayReference.month,
      displayReference.day,
      clockTime.hour,
      clockTime.minute,
      clockTime.second,
    );
    return AppClock.instance
        .wallClockToUtc(wallClock)
        .toUtc()
        .toIso8601String();
  }

  if (normalized.isEmpty) {
    return (reference ?? AppClock.instance.now()).toUtc().toIso8601String();
  }
  return normalized;
}

/// Formats a stored instant for presentation.
///
/// Timestamps are rendered in the time zone selected in settings. Wall-clock
/// values typed by the user are already in that zone and are shown unchanged.
String formatLogTimeForDisplay(
  String value, {
  bool includeDate = false,
}) {
  final normalized = value.trim();

  final zonedTimestamp = _tryParseZonedTimestamp(normalized);
  if (zonedTimestamp != null) {
    return _formatDisplay(
      AppClock.instance.toDisplayZone(zonedTimestamp),
      includeDate: includeDate,
    );
  }

  final wallClockDateTime = _tryParseWallClockDateTime(normalized);
  if (wallClockDateTime != null) {
    return _formatDisplay(wallClockDateTime, includeDate: includeDate);
  }

  final clockTime = _tryParseClockTime(normalized);
  if (clockTime != null) {
    return '${_twoDigits(clockTime.hour)}:${_twoDigits(clockTime.minute)}';
  }
  return normalized;
}

/// Formats the editor value: a complete date and time in the display zone.
String formatLogTimeForInput(String value) =>
    formatLogTimeForDisplay(value, includeDate: true);

bool isValidLogTimeInput(String value, {bool allowEmpty = false}) {
  final normalized = value.trim();
  if (normalized.isEmpty) return allowEmpty;
  return _tryParseZonedTimestamp(normalized) != null ||
      _tryParseWallClockDateTime(normalized) != null ||
      _tryParseClockTime(normalized) != null;
}

/// Resolves the wall-clock fields a picker should start from.
///
/// Returns `null` when the field contains text that is not a recognized time.
DateTime? parseLogTimeForPicker(
  String value, {
  DateTime? fallback,
}) {
  final normalized = value.trim();
  final displayFallback =
      AppClock.instance.toDisplayZone(fallback ?? AppClock.instance.now());

  if (normalized.isEmpty) return displayFallback;

  final zonedTimestamp = _tryParseZonedTimestamp(normalized);
  if (zonedTimestamp != null) {
    return AppClock.instance.toDisplayZone(zonedTimestamp);
  }

  final wallClockDateTime = _tryParseWallClockDateTime(normalized);
  if (wallClockDateTime != null) return wallClockDateTime;

  final clockTime = _tryParseClockTime(normalized);
  if (clockTime != null) {
    return DateTime(
      displayFallback.year,
      displayFallback.month,
      displayFallback.day,
      clockTime.hour,
      clockTime.minute,
      clockTime.second,
    );
  }
  return null;
}

/// Formats a wall-clock value for the editable time field.
String formatLogTimeInputValue(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${_twoDigits(value.month)}-${_twoDigits(value.day)} '
    '${_twoDigits(value.hour)}:${_twoDigits(value.minute)}';

String _formatDisplay(DateTime value, {required bool includeDate}) {
  final time = '${_twoDigits(value.hour)}:${_twoDigits(value.minute)}';
  if (!includeDate) return time;
  return '${value.year.toString().padLeft(4, '0')}-'
      '${_twoDigits(value.month)}-${_twoDigits(value.day)} $time';
}

final RegExp _clockTimePattern = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$');
final RegExp _wallClockDateTimePattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{1,2}):(\d{2})(?::(\d{2}))?$',
);
final RegExp _zonedTimestampPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}[Tt ]\d{2}:\d{2}'
  r'(?::\d{2}(?:\.\d+)?)?'
  r'(?:[Zz]|[+-]\d{2}:?\d{2})$',
);

class _ClockTime {
  const _ClockTime(this.hour, this.minute, this.second);

  final int hour;
  final int minute;
  final int second;
}

_ClockTime? _tryParseClockTime(String value) {
  final match = _clockTimePattern.firstMatch(value);
  if (match == null) return null;
  final hour = int.tryParse(match.group(1)!);
  final minute = int.tryParse(match.group(2)!);
  final second = int.tryParse(match.group(3) ?? '0');
  if (hour == null ||
      minute == null ||
      second == null ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  return _ClockTime(hour, minute, second);
}

DateTime? _tryParseWallClockDateTime(String value) {
  final match = _wallClockDateTimePattern.firstMatch(value);
  if (match == null) return null;
  return _buildWallClock(
    year: int.tryParse(match.group(1)!),
    month: int.tryParse(match.group(2)!),
    day: int.tryParse(match.group(3)!),
    hour: int.tryParse(match.group(4)!),
    minute: int.tryParse(match.group(5)!),
    second: int.tryParse(match.group(6) ?? '0'),
  );
}

DateTime? _tryParseZonedTimestamp(String value) {
  if (!_zonedTimestampPattern.hasMatch(value)) return null;
  final parseable = value.length > 10 && value[10] == 't'
      ? value.replaceRange(10, 11, 'T')
      : value;
  return DateTime.tryParse(parseable);
}

DateTime? _buildWallClock({
  required int? year,
  required int? month,
  required int? day,
  required int? hour,
  required int? minute,
  required int? second,
}) {
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null ||
      second == null) {
    return null;
  }
  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  final value = DateTime(year, month, day, hour, minute, second);
  // Reject dates that overflow into the next month (for example 2026-02-30).
  if (value.year != year || value.month != month || value.day != day) {
    return null;
  }
  return value;
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
