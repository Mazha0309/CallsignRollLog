import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/utils/session_name_template.dart';

void main() {
  final now = DateTime(2026, 3, 7, 4, 5, 6);

  test('renders date and time variables in the session name template', () {
    expect(
      renderSessionNameTemplate('晚间点名 {yyyy}-{MM}-{dd} {HH}:{mm}:{ss}',
          now: now),
      '晚间点名 2026-03-07 04:05:06',
    );
  });

  test('empty template falls back to the default template', () {
    expect(renderSessionNameTemplate('   ', now: now), '2026-03-07 04:05');
    expect(renderSessionNameTemplate(defaultSessionNameTemplate, now: now),
        '2026-03-07 04:05');
  });

  test('renders placeholders left to right without eating literal braces', () {
    expect(
      renderSessionNameTemplate('{yyyy}/{MM}/{dd} {session}', now: now),
      '2026/03/07 {session}',
    );
  });

  test('truncates names to the session title limit', () {
    expect(renderSessionNameTemplate('a' * 250, now: now), hasLength(200));
  });
}
