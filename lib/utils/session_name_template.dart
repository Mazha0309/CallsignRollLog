import 'package:openlogtool/utils/app_clock.dart';

const String defaultSessionNameTemplate = '{yyyy}-{MM}-{dd} {HH}:{mm}';
const int maxSessionNameLength = 200;

/// Renders the default name for a new session.
///
/// Supported variables match the export template variables:
/// {yyyy} {MM} {dd} {HH} {mm} {ss}.
String renderSessionNameTemplate(String template, {DateTime? now}) {
  final source =
      template.trim().isEmpty ? defaultSessionNameTemplate : template;
  final time = now ?? AppClock.instance.now();
  var value = source;
  value = value.replaceAll('{yyyy}', time.year.toString().padLeft(4, '0'));
  value = value.replaceAll('{MM}', time.month.toString().padLeft(2, '0'));
  value = value.replaceAll('{dd}', time.day.toString().padLeft(2, '0'));
  value = value.replaceAll('{HH}', time.hour.toString().padLeft(2, '0'));
  value = value.replaceAll('{mm}', time.minute.toString().padLeft(2, '0'));
  value = value.replaceAll('{ss}', time.second.toString().padLeft(2, '0'));
  value = value.trim();
  if (value.isEmpty) {
    return renderSessionNameTemplate(defaultSessionNameTemplate, now: time);
  }
  return value.length > maxSessionNameLength
      ? value.substring(0, maxSessionNameLength)
      : value;
}
