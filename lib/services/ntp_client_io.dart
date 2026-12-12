import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:openlogtool/services/ntp_client_types.dart';

bool get isNtpSupported => true;

const int _ntpPort = 123;
const int _ntpPacketLength = 48;
const int _ntpEpochOffsetSeconds = 2208988800;

Future<NtpSyncResult> syncNtpTime(
  String server, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final target = _parseServer(server);
  final addresses = await InternetAddress.lookup(target.host).timeout(timeout);
  if (addresses.isEmpty) {
    throw NtpException('Cannot resolve NTP server "${target.host}".');
  }
  final address = addresses.firstWhere(
    (candidate) => candidate.type == InternetAddressType.IPv4,
    orElse: () => addresses.first,
  );

  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  final completer = Completer<Uint8List>();
  StreamSubscription<RawSocketEvent>? subscription;
  try {
    subscription = socket.listen((event) {
      if (event != RawSocketEvent.read || completer.isCompleted) return;
      final datagram = socket.receive();
      if (datagram == null || datagram.data.length < _ntpPacketLength) return;
      completer.complete(datagram.data);
    });

    final request = _buildRequest(DateTime.now().toUtc());
    final sentAt = DateTime.now().toUtc();
    socket.send(request, address, target.port);

    final response = await completer.future.timeout(
      timeout,
      onTimeout: () {
        subscription?.cancel();
        throw NtpException(
          'Timed out waiting for NTP server "${target.host}".',
        );
      },
    );
    final receivedAt = DateTime.now().toUtc();

    final serverTimeUtc = parseNtpTransmitTimestamp(response);
    if (serverTimeUtc == null) {
      throw const NtpException(
        'The NTP response did not contain a valid transmit timestamp.',
      );
    }

    // RFC 5905 offset estimate: the server transmit time compared with the
    // midpoint between the local send and receive times.
    final roundTrip = receivedAt.difference(sentAt);
    final localMidpoint = sentAt.add(roundTrip ~/ 2);
    return NtpSyncResult(
      offset: serverTimeUtc.difference(localMidpoint),
      roundTrip: roundTrip,
      serverTimeUtc: serverTimeUtc,
    );
  } on SocketException catch (error) {
    throw NtpException('NTP request failed: ${error.message}');
  } finally {
    await subscription?.cancel();
    socket.close();
  }
}

/// Reads the transmit timestamp (bytes 40–47) from a 48-byte NTP response.
///
/// Exposed for tests because performing a live UDP exchange is not suitable in
/// unit tests.
DateTime? parseNtpTransmitTimestamp(Uint8List data) {
  if (data.length < _ntpPacketLength) return null;
  final seconds = _readUint32(data, 40);
  final fraction = _readUint32(data, 44);
  if (seconds == 0) return null;
  final microseconds = (fraction * 1000000) ~/ 0x100000000;
  final epochMicroseconds =
      (seconds - _ntpEpochOffsetSeconds) * 1000000 + microseconds;
  return DateTime.fromMicrosecondsSinceEpoch(
    epochMicroseconds,
    isUtc: true,
  );
}

Uint8List _buildRequest(DateTime nowUtc) {
  final packet = Uint8List(_ntpPacketLength);
  // LI = 0, VN = 3, Mode = 3 (client).
  packet[0] = 0x1B;
  final epochMicroseconds = nowUtc.microsecondsSinceEpoch;
  final ntpSeconds = epochMicroseconds ~/ 1000000 + _ntpEpochOffsetSeconds;
  final ntpFraction = ((epochMicroseconds % 1000000) * 0x100000000) ~/ 1000000;
  _writeUint32(packet, 40, ntpSeconds);
  _writeUint32(packet, 44, ntpFraction);
  return packet;
}

int _readUint32(Uint8List data, int offset) =>
    (data[offset] << 24) |
    (data[offset + 1] << 16) |
    (data[offset + 2] << 8) |
    data[offset + 3];

void _writeUint32(Uint8List data, int offset, int value) {
  final unsigned = value & 0xFFFFFFFF;
  data[offset] = (unsigned >> 24) & 0xFF;
  data[offset + 1] = (unsigned >> 16) & 0xFF;
  data[offset + 2] = (unsigned >> 8) & 0xFF;
  data[offset + 3] = unsigned & 0xFF;
}

class _NtpTarget {
  const _NtpTarget(this.host, this.port);

  final String host;
  final int port;
}

_NtpTarget _parseServer(String server) {
  var value = server.trim();
  if (value.toLowerCase().startsWith('ntp://')) {
    value = value.substring('ntp://'.length);
  }
  value = value.replaceAll(RegExp(r'/+$'), '');
  if (value.isEmpty) {
    throw const NtpException('Enter an NTP server address.');
  }
  if (value.contains('/') || value.contains(RegExp(r'\s'))) {
    throw NtpException('Invalid NTP server address: "$server".');
  }

  if (value.startsWith('[')) {
    final closing = value.indexOf(']');
    if (closing <= 1) {
      throw NtpException('Invalid NTP server address: "$server".');
    }
    final host = value.substring(1, closing);
    final remainder = value.substring(closing + 1);
    final port = remainder.startsWith(':')
        ? _parsePort(remainder.substring(1), server)
        : _ntpPort;
    return _NtpTarget(host, port);
  }

  final colon = value.lastIndexOf(':');
  if (colon > 0 && colon < value.length - 1) {
    final possiblePort = value.substring(colon + 1);
    if (int.tryParse(possiblePort) != null) {
      return _NtpTarget(
        value.substring(0, colon),
        _parsePort(possiblePort, server),
      );
    }
  }
  return _NtpTarget(value, _ntpPort);
}

int _parsePort(String value, String server) {
  final port = int.tryParse(value);
  if (port == null || port < 1 || port > 65535) {
    throw NtpException('Invalid NTP server port in "$server".');
  }
  return port;
}
