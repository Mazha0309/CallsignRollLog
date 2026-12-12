import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openlogtool/services/ntp_client_io.dart';

void main() {
  test('parses the NTP transmit timestamp with sub-second precision', () {
    final packet = Uint8List(48);
    // 2026-01-02 03:04:05 UTC.
    final seconds =
        DateTime.utc(2026, 1, 2, 3, 4, 5).millisecondsSinceEpoch ~/ 1000 +
            2208988800;
    packet[40] = (seconds >> 24) & 0xFF;
    packet[41] = (seconds >> 16) & 0xFF;
    packet[42] = (seconds >> 8) & 0xFF;
    packet[43] = seconds & 0xFF;
    // Half a second.
    packet[44] = 0x80;

    final parsed = parseNtpTransmitTimestamp(packet);

    expect(parsed, isNotNull);
    expect(parsed!.toUtc(), DateTime.utc(2026, 1, 2, 3, 4, 5, 500));
  });

  test('rejects short or empty transmit timestamps', () {
    expect(parseNtpTransmitTimestamp(Uint8List(10)), isNull);
    expect(parseNtpTransmitTimestamp(Uint8List(48)), isNull);
  });
}
